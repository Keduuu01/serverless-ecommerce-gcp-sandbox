# Optional edge layer: global external Application Load Balancer + Cloud CDN + Cloud Armor.
# Created only when enable_cdn_armor = true, and it needs enable_api_gateway = true.
#
#   Customer -> HTTPS LB -> Cloud Armor (WAF, rate limit) -> Cloud CDN -> serverless NEG -> API Gateway -> Cloud Run
#
# Cloud Run stays IAM-protected. API Gateway is what calls it (gateway.tf), because the load balancer
# cannot send IAM tokens and the sandbox does not allow IAM changes (no allUsers, no invoker_iam_disabled).
# Note: the API Gateway default hostname stays public, so it can still be reached without going through Armor.

locals {
  lb_count  = var.enable_cdn_armor ? 1 : 0
  lb_domain = var.enable_cdn_armor ? (var.lb_domain != "" ? var.lb_domain : "${replace(google_compute_global_address.lb[0].address, ".", "-")}.sslip.io") : ""

  # Preconfigured WAF rules (OWASP) -> evaluation priority
  waf_rules = {
    "sqli-v33-stable"            = 1100
    "xss-v33-stable"             = 1200
    "lfi-v33-stable"             = 1300
    "rce-v33-stable"             = 1400
    "scannerdetection-v33-stable" = 1500
    "protocolattack-v33-stable"  = 1600
  }
}

# ---------- Cloud Armor ----------
resource "google_compute_security_policy" "armor" {
  count       = local.lb_count
  name        = "${local.name}-armor"
  description = "WAF + rate limiting for MindForge Books"
  type        = "CLOUD_ARMOR"

  lifecycle {
    precondition {
      condition     = var.enable_api_gateway
      error_message = "enable_cdn_armor needs enable_api_gateway = true: API Gateway is the backend behind the load balancer."
    }
  }

  adaptive_protection_config {
    layer_7_ddos_defense_config { enable = true }
  }

  # Optional static deny list
  dynamic "rule" {
    for_each = length(var.blocked_ip_ranges) > 0 ? [1] : []
    content {
      action      = "deny(403)"
      priority    = 1000
      description = "Blocked IP ranges"
      preview     = false
      match {
        versioned_expr = "SRC_IPS_V1"
        config { src_ip_ranges = var.blocked_ip_ranges }
      }
    }
  }

  # OWASP preconfigured WAF rules
  dynamic "rule" {
    for_each = local.waf_rules
    content {
      action      = "deny(403)"
      priority    = rule.value
      description = "WAF ${rule.key}"
      preview     = var.armor_preview
      match {
        expr { expression = "evaluatePreconfiguredWaf('${rule.key}', {'sensitivity': 1})" }
      }
    }
  }

  # Tight limit on checkout (per client IP)
  rule {
    action      = "throttle"
    priority    = 1900
    description = "Rate limit checkout"
    preview     = var.armor_preview
    match {
      expr { expression = "request.path.matches('/api/cart/checkout')" }
    }
    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"
      rate_limit_threshold {
        count        = var.checkout_rate_limit_per_minute
        interval_sec = 60
      }
    }
  }

  # General limit for everything else (per client IP)
  rule {
    action      = "throttle"
    priority    = 2000
    description = "Rate limit all requests"
    preview     = var.armor_preview
    match {
      versioned_expr = "SRC_IPS_V1"
      config { src_ip_ranges = ["*"] }
    }
    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"
      rate_limit_threshold {
        count        = var.rate_limit_per_minute
        interval_sec = 60
      }
    }
  }

  # Mandatory default rule
  rule {
    action      = "allow"
    priority    = 2147483647
    description = "Default allow"
    match {
      versioned_expr = "SRC_IPS_V1"
      config { src_ip_ranges = ["*"] }
    }
  }
}

# ---------- Backend: API Gateway through a serverless NEG, with Cloud CDN ----------
resource "google_compute_region_network_endpoint_group" "app" {
  count                 = local.lb_count
  provider              = google-beta
  name                  = "${local.name}-neg"
  region                = var.region
  network_endpoint_type = "SERVERLESS"
  serverless_deployment {
    platform = "apigateway.googleapis.com"
    resource = google_api_gateway_gateway.store[0].gateway_id
  }
}

resource "google_compute_backend_service" "app" {
  count                 = local.lb_count
  name                  = "${local.name}-backend"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTPS"
  security_policy       = google_compute_security_policy.armor[0].id

  backend {
    group = google_compute_region_network_endpoint_group.app[0].id
  }

  # Cache only what the app marks as public (see app/main.py): product pages, config.js, index.html.
  # Cart and order responses are sent as private/no-store and never reach the cache.
  enable_cdn = true
  cdn_policy {
    cache_mode = "USE_ORIGIN_HEADERS"
    cache_key_policy {
      include_host         = true
      include_protocol     = true
      include_query_string = true
    }
  }

  log_config {
    enable      = true
    sample_rate = 1.0
  }
}

# ---------- Load balancer front end ----------
resource "google_compute_global_address" "lb" {
  count = local.lb_count
  name  = "${local.name}-lb-ip"
}

# Free wildcard DNS (<ip-with-dashes>.sslip.io) is used when lb_domain is empty, so HTTPS works without owning a domain.
resource "random_id" "cert" {
  count       = local.lb_count
  byte_length = 3
  keepers     = { domain = local.lb_domain }
}

resource "google_compute_managed_ssl_certificate" "lb" {
  count = local.lb_count
  name  = "${local.name}-cert-${random_id.cert[0].hex}"
  managed {
    domains = [local.lb_domain]
  }
  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_url_map" "https" {
  count           = local.lb_count
  name            = "${local.name}-urlmap"
  default_service = google_compute_backend_service.app[0].id
}

resource "google_compute_target_https_proxy" "lb" {
  count            = local.lb_count
  name             = "${local.name}-https-proxy"
  url_map          = google_compute_url_map.https[0].id
  ssl_certificates = [google_compute_managed_ssl_certificate.lb[0].id]
}

resource "google_compute_global_forwarding_rule" "https" {
  count                 = local.lb_count
  name                  = "${local.name}-https"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.lb[0].id
  port_range            = "443"
  target                = google_compute_target_https_proxy.lb[0].id
}

# Port 80 only redirects to HTTPS
resource "google_compute_url_map" "redirect" {
  count = local.lb_count
  name  = "${local.name}-redirect"
  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_target_http_proxy" "redirect" {
  count   = local.lb_count
  name    = "${local.name}-http-proxy"
  url_map = google_compute_url_map.redirect[0].id
}

resource "google_compute_global_forwarding_rule" "http" {
  count                 = local.lb_count
  name                  = "${local.name}-http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.lb[0].id
  port_range            = "80"
  target                = google_compute_target_http_proxy.redirect[0].id
}

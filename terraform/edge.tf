# Global load balancer + Cloud CDN + Cloud Armor replace CloudFront + WAF + API Gateway
resource "google_storage_bucket" "frontend" {
  name                        = "${var.project_id}-${local.name}-frontend"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = true
  website {
    main_page_suffix = "index.html"
  }
}

# Backend buckets need public read. Only static files live here.
resource "google_storage_bucket_iam_member" "public" {
  bucket = google_storage_bucket.frontend.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}

resource "google_compute_backend_bucket" "frontend" {
  name        = "${local.name}-frontend"
  bucket_name = google_storage_bucket.frontend.name
  enable_cdn  = true
}

resource "google_compute_security_policy" "waf" {
  name = "${local.name}-waf"

  dynamic "rule" {
    for_each = { 1000 = "sqli-v33-stable", 1001 = "xss-v33-stable" }
    content {
      priority = tonumber(rule.key)
      action   = "deny(403)"
      match {
        expr {
          expression = "evaluatePreconfiguredWaf('${rule.value}', {'sensitivity': 1})"
        }
      }
    }
  }

  rule {
    priority = 2000
    action   = "throttle"
    match {
      versioned_expr = "SRC_IPS_V1"
      config { src_ip_ranges = ["*"] }
    }
    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"
      rate_limit_threshold {
        count        = 1000
        interval_sec = 300
      }
    }
  }

  rule {
    priority = 2147483647
    action   = "allow"
    match {
      versioned_expr = "SRC_IPS_V1"
      config { src_ip_ranges = ["*"] }
    }
  }
}

resource "google_compute_region_network_endpoint_group" "run" {
  for_each              = local.public
  name                  = "${local.name}-${each.key}"
  region                = var.region
  network_endpoint_type = "SERVERLESS"
  cloud_run {
    service = google_cloud_run_v2_service.svc[each.key].name
  }
}

resource "google_compute_backend_service" "run" {
  for_each              = local.public
  name                  = "${local.name}-${each.key}"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  security_policy       = google_compute_security_policy.waf.id
  backend {
    group = google_compute_region_network_endpoint_group.run[each.key].id
  }
}

resource "google_compute_url_map" "main" {
  name            = "${local.name}-lb"
  default_service = google_compute_backend_bucket.frontend.id

  host_rule {
    hosts        = ["*"]
    path_matcher = "app"
  }

  path_matcher {
    name            = "app"
    default_service = google_compute_backend_bucket.frontend.id
    path_rule {
      paths   = ["/api/products", "/api/products/*"]
      service = google_compute_backend_service.run["catalog"].id
    }
    path_rule {
      paths   = ["/api/cart", "/api/cart/*"]
      service = google_compute_backend_service.run["cart"].id
    }
    path_rule {
      paths   = ["/api/orders"]
      service = google_compute_backend_service.run["orders"].id
    }
  }
}

resource "google_compute_global_address" "lb" {
  name = "${local.name}-ip"
}

locals {
  domain = var.domain != "" ? var.domain : "${replace(google_compute_global_address.lb.address, ".", "-")}.nip.io"
}

resource "google_compute_managed_ssl_certificate" "main" {
  name = "${local.name}-${substr(md5(local.domain), 0, 8)}"
  managed {
    domains = [local.domain]
  }
  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_target_https_proxy" "main" {
  name             = "${local.name}-https"
  url_map          = google_compute_url_map.main.id
  ssl_certificates = [google_compute_managed_ssl_certificate.main.id]
}

resource "google_compute_global_forwarding_rule" "https" {
  name                  = "${local.name}-https"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.lb.id
  port_range            = "443"
  target                = google_compute_target_https_proxy.main.id
}

resource "google_compute_url_map" "redirect" {
  name = "${local.name}-redirect"
  default_url_redirect {
    https_redirect = true
    strip_query    = false
  }
}

resource "google_compute_target_http_proxy" "redirect" {
  name    = "${local.name}-http"
  url_map = google_compute_url_map.redirect.id
}

resource "google_compute_global_forwarding_rule" "http" {
  name                  = "${local.name}-http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.lb.id
  port_range            = "80"
  target                = google_compute_target_http_proxy.redirect.id
}

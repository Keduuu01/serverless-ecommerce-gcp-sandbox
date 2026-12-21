# Optional public URL. Created when enable_api_gateway = true, or when enable_cdn_armor = true
# (the load balancer in cdn_armor.tf uses the gateway as its backend).
locals {
  gateway_enabled = var.enable_api_gateway || var.enable_cdn_armor
}

data "google_compute_default_service_account" "default" {
  count = local.gateway_enabled ? 1 : 0
}

resource "google_api_gateway_api" "store" {
  count    = local.gateway_enabled ? 1 : 0
  provider = google-beta
  api_id   = "${local.name}-store-api"
}

resource "google_api_gateway_api_config" "store" {
  count                = local.gateway_enabled ? 1 : 0
  provider             = google-beta
  api                  = google_api_gateway_api.store[0].api_id
  api_config_id_prefix = "${local.name}-"

  openapi_documents {
    document {
      path     = "openapi.yaml"
      contents = base64encode(templatefile("${path.module}/openapi.yaml.tftpl", { url = google_cloud_run_v2_service.app.uri }))
    }
  }
  gateway_config {
    backend_config {
      google_service_account = data.google_compute_default_service_account.default[0].email
    }
  }
  lifecycle {
    create_before_destroy = true
  }
}

resource "google_api_gateway_gateway" "store" {
  count      = local.gateway_enabled ? 1 : 0
  provider   = google-beta
  gateway_id = "${local.name}-gateway"
  region     = var.region
  api_config = google_api_gateway_api_config.store[0].id
}

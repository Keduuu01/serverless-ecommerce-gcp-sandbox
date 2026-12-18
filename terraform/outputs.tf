output "service_name" { value = google_cloud_run_v2_service.app.name }
output "firestore_db" { value = local.name }
output "public_url" {
  value = var.enable_cdn_armor ? "https://${local.lb_domain}" : (var.enable_api_gateway ? "https://${google_api_gateway_gateway.store[0].default_hostname}" : "")
}
output "lb_ip" { value = var.enable_cdn_armor ? google_compute_global_address.lb[0].address : "" }
output "armor_policy" { value = var.enable_cdn_armor ? google_compute_security_policy.armor[0].name : "" }
output "frontend_bucket" { value = google_storage_bucket.frontend.name }

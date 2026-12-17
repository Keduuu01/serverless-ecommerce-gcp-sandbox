output "service_name" { value = google_cloud_run_v2_service.app.name }
output "firestore_db" { value = google_firestore_database.main.name }
output "public_url" {
  value = var.enable_api_gateway ? "https://${google_api_gateway_gateway.store[0].default_hostname}" : ""
}
output "frontend_bucket" { value = google_storage_bucket.frontend.name }

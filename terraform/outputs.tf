output "site_url" { value = "https://${local.domain}" }
output "lb_ip" { value = google_compute_global_address.lb.address }
output "frontend_bucket" { value = google_storage_bucket.frontend.name }
output "url_map" { value = google_compute_url_map.main.name }
output "firestore_db" { value = google_firestore_database.main.name }
output "api_key" {
  value     = google_apikeys_key.web.key_string
  sensitive = true
}

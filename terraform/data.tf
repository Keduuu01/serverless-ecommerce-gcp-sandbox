locals {
  name = "mastermind"
}

# Firestore replaces DynamoDB
resource "google_firestore_database" "main" {
  name                    = local.name
  location_id             = var.region
  type                    = "FIRESTORE_NATIVE"
  delete_protection_state = "DELETE_PROTECTION_DISABLED"
  deletion_policy         = "DELETE"
}

resource "google_firestore_field" "cart_ttl" {
  database   = google_firestore_database.main.name
  collection = "carts"
  field      = "expire_at"
  ttl_config {}
}

# Suffix for names that cannot be reused straight after deletion
resource "random_id" "suffix" {
  byte_length = 3
}

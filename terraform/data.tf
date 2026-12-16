locals {
  name = "mastermind"
}

data "google_project" "this" {}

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

# Cloud SQL MySQL replaces RDS + RDS Proxy (Cloud Run has a built-in SQL connector)
resource "random_id" "db" {
  byte_length = 3
}

resource "random_password" "db" {
  length  = 24
  special = false
}

resource "google_sql_database_instance" "main" {
  name                = "${local.name}-${random_id.db.hex}"
  database_version    = "MYSQL_8_4"
  region              = var.region
  deletion_protection = false
  settings {
    tier      = "db-f1-micro"
    edition   = "ENTERPRISE"
    disk_size = 10
    ip_configuration {
      ipv4_enabled = true # no authorized networks: only the authenticated connector gets in
    }
  }
}

resource "google_sql_database" "shop" {
  name     = "shop"
  instance = google_sql_database_instance.main.name
}

resource "google_sql_user" "app" {
  name     = "shopapp"
  instance = google_sql_database_instance.main.name
  password = random_password.db.result
}

# Secret Manager replaces Secrets Manager + SSM Parameter Store
resource "google_secret_manager_secret" "s" {
  for_each  = toset(["db-password", "smtp-password"])
  secret_id = "${local.name}-${each.key}"
  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "db" {
  secret      = google_secret_manager_secret.s["db-password"].id
  secret_data = random_password.db.result
}

resource "google_secret_manager_secret_version" "smtp" {
  secret      = google_secret_manager_secret.s["smtp-password"].id
  secret_data = var.smtp_password
}

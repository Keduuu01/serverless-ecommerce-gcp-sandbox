# Cloud Run services replace the Lambda functions
locals {
  services = toset(["catalog", "cart", "orders", "notifier"])
  public   = toset(["catalog", "cart", "orders"]) # reachable through the load balancer

  env = {
    catalog = { FIRESTORE_DB = local.name }
    cart    = { FIRESTORE_DB = local.name, PROJECT_ID = var.project_id, CHECKOUT_TOPIC = google_pubsub_topic.checkout.id }
    orders = {
      PROJECT_ID               = var.project_id
      DB_NAME                  = google_sql_database.shop.name
      DB_USER                  = google_sql_user.app.name
      INSTANCE_CONNECTION_NAME = google_sql_database_instance.main.connection_name
      PUSH_SA                  = google_service_account.push.email
    }
    notifier = {
      SMTP_HOST     = var.smtp_host
      SMTP_PORT     = tostring(var.smtp_port)
      SMTP_USERNAME = var.smtp_username
      FROM_EMAIL    = var.smtp_from_email
    }
  }
  secrets = {
    catalog  = {}
    cart     = {}
    orders   = { DB_PASSWORD = "db-password" }
    notifier = { SMTP_PASSWORD = "smtp-password" }
  }
}

resource "google_service_account" "svc" {
  for_each   = local.services
  account_id = "${local.name}-${each.key}"
}

resource "google_project_iam_member" "svc" {
  for_each = {
    catalog = { sa = "catalog", role = "roles/datastore.viewer" }
    cart    = { sa = "cart", role = "roles/datastore.user" }
    orders  = { sa = "orders", role = "roles/cloudsql.client" }
  }
  project = var.project_id
  role    = each.value.role
  member  = "serviceAccount:${google_service_account.svc[each.value.sa].email}"
}

resource "google_pubsub_topic_iam_member" "cart" {
  topic  = google_pubsub_topic.checkout.name
  role   = "roles/pubsub.publisher"
  member = "serviceAccount:${google_service_account.svc["cart"].email}"
}

resource "google_secret_manager_secret_iam_member" "svc" {
  for_each  = { orders = "db-password", notifier = "smtp-password" }
  secret_id = google_secret_manager_secret.s[each.value].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.svc[each.key].email}"
}

resource "google_cloud_run_v2_service" "svc" {
  for_each             = local.services
  name                 = "${local.name}-${each.key}"
  location             = var.region
  ingress              = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
  invoker_iam_disabled = contains(local.public, each.key)
  deletion_protection  = false

  template {
    service_account = google_service_account.svc[each.key].email
    scaling {
      max_instance_count = 3
    }

    containers {
      image = var.image
      env {
        name  = "APP"
        value = each.key
      }
      dynamic "env" {
        for_each = local.env[each.key]
        content {
          name  = env.key
          value = env.value
        }
      }
      dynamic "env" {
        for_each = local.secrets[each.key]
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.s[env.value].secret_id
              version = "latest"
            }
          }
        }
      }
      dynamic "volume_mounts" {
        for_each = each.key == "orders" ? [1] : []
        content {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }
    }

    dynamic "volumes" {
      for_each = each.key == "orders" ? [1] : []
      content {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [google_sql_database_instance.main.connection_name]
        }
      }
    }
  }

  depends_on = [
    google_secret_manager_secret_iam_member.svc,
    google_secret_manager_secret_version.db,
    google_secret_manager_secret_version.smtp,
  ]
}

# One Cloud Run service (sandbox limit), running as the default service account.
# No IAM bindings are created: the sandbox does not allow assigning permissions.
resource "google_cloud_run_v2_service" "app" {
  name                = local.name
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL" # still private: callers need IAM auth
  deletion_protection = false

  # deploy.yml owns the image; Terraform must not roll it back
  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
      client,
      client_version,
    ]
  }

  template {
    execution_environment = "EXECUTION_ENVIRONMENT_GEN2" # needed for bucket mounts

    scaling {
      min_instance_count = 1 # keeps the Pub/Sub consumers running
      max_instance_count = 2
    }

    containers {
      image = var.image
      resources {
        limits   = { cpu = "1", memory = "512Mi" }
        cpu_idle = false
      }
      volume_mounts {
        name       = "frontend"
        mount_path = "/srv/static"
      }
      dynamic "env" {
        for_each = {
          FIRESTORE_DB             = google_firestore_database.main.name
          PROJECT_ID               = var.project_id
          CHECKOUT_TOPIC           = google_pubsub_topic.checkout.id
          ORDERS_SUB               = google_pubsub_subscription.orders.id
          API_KEY                  = google_apikeys_key.web.key_string
          SMTP_HOST                = var.smtp_host
          SMTP_PORT                = tostring(var.smtp_port)
          SMTP_USERNAME            = var.smtp_username
          SMTP_PASSWORD            = var.smtp_password
          FROM_EMAIL               = var.smtp_from_email
        }
        content {
          name  = env.key
          value = env.value
        }
      }
    }

    volumes {
      name = "frontend"
      gcs {
        bucket    = google_storage_bucket.frontend.name
        read_only = true
      }
    }
  }
}

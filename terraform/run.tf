# One Cloud Run service (sandbox limit), running as the default service account.
# No IAM bindings are created: the sandbox does not allow assigning permissions.
resource "google_cloud_run_v2_service" "app" {
  name                = local.name
  location            = var.region
  # Default: reachable from anywhere but private (callers need IAM auth).
  # With enable_cdn_armor: reachable only through the load balancer, where Cloud Armor and Cloud CDN sit.
  ingress             = var.enable_cdn_armor ? "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER" : "INGRESS_TRAFFIC_ALL"
  invoker_iam_disabled = var.enable_cdn_armor # the LB cannot send IAM tokens; the sandbox blocks allUsers bindings
  deletion_protection = false

  # deploy.yml owns the image; Terraform must not roll it back
  lifecycle {
    precondition {
      condition     = !(var.enable_cdn_armor && var.enable_api_gateway)
      error_message = "enable_cdn_armor and enable_api_gateway cannot both be true: API Gateway cannot reach a service that only accepts load balancer traffic."
    }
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
          FIRESTORE_DB             = local.name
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

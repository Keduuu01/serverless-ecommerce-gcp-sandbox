# Pub/Sub replaces EventBridge + SQS + DLQ
resource "google_pubsub_topic" "checkout" {
  name = "${local.name}-checkout"
}

resource "google_pubsub_topic" "dlq" {
  name = "${local.name}-orders-dlq"
}

resource "google_pubsub_subscription" "dlq" {
  name                       = "${local.name}-orders-dlq"
  topic                      = google_pubsub_topic.dlq.id
  message_retention_duration = "604800s"
  expiration_policy {
    ttl = ""
  }
}

resource "google_service_account" "push" {
  account_id = "${local.name}-push"
}

resource "google_cloud_run_v2_service_iam_member" "push_notifier" {
  name     = google_cloud_run_v2_service.svc["notifier"].name
  location = var.region
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.push.email}"
}

resource "google_pubsub_subscription" "orders" {
  name                 = "${local.name}-orders"
  topic                = google_pubsub_topic.checkout.id
  ack_deadline_seconds = 60
  push_config {
    push_endpoint = "${google_cloud_run_v2_service.svc["orders"].uri}/pubsub"
    oidc_token {
      service_account_email = google_service_account.push.email
      audience              = "orders-push"
    }
  }
  dead_letter_policy {
    dead_letter_topic     = google_pubsub_topic.dlq.id
    max_delivery_attempts = 5
  }
  retry_policy {
    minimum_backoff = "10s"
    maximum_backoff = "600s"
  }
  expiration_policy {
    ttl = ""
  }
}

resource "google_pubsub_subscription" "notifier" {
  name                 = "${local.name}-notifier"
  topic                = google_pubsub_topic.checkout.id
  ack_deadline_seconds = 30
  push_config {
    push_endpoint = "${google_cloud_run_v2_service.svc["notifier"].uri}/pubsub"
    oidc_token {
      service_account_email = google_service_account.push.email
    }
  }
  expiration_policy {
    ttl = ""
  }
}

locals {
  pubsub_agent = "serviceAccount:service-${data.google_project.this.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}

resource "google_pubsub_topic_iam_member" "dlq" {
  topic  = google_pubsub_topic.dlq.name
  role   = "roles/pubsub.publisher"
  member = local.pubsub_agent
}

resource "google_pubsub_subscription_iam_member" "dlq" {
  subscription = google_pubsub_subscription.orders.name
  role         = "roles/pubsub.subscriber"
  member       = local.pubsub_agent
}

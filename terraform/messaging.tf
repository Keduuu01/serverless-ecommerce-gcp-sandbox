# Pull subscriptions: push and dead-lettering would both need IAM bindings
resource "google_pubsub_topic" "checkout" {
  name = "${local.name}-checkout"
}

resource "google_pubsub_subscription" "orders" {
  name                 = "${local.name}-orders"
  topic                = google_pubsub_topic.checkout.id
  ack_deadline_seconds = 60
  retry_policy {
    minimum_backoff = "10s"
    maximum_backoff = "600s"
  }
  expiration_policy {
    ttl = ""
  }
}

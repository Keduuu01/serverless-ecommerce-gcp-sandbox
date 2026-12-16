# Cloud Monitoring replaces CloudWatch + SNS
resource "google_monitoring_notification_channel" "email" {
  display_name = "Mastermind Books alerts"
  type         = "email"
  labels       = { email_address = var.alarm_email }
}

locals {
  alerts = {
    "Cloud Run 5xx errors" = {
      filter    = "resource.type=\"cloud_run_revision\" AND metric.type=\"run.googleapis.com/request_count\" AND metric.labels.response_code_class=\"5xx\""
      aligner   = "ALIGN_DELTA"
      threshold = 4
    }
    "High traffic on load balancer" = {
      filter    = "resource.type=\"https_lb_rule\" AND metric.type=\"loadbalancing.googleapis.com/https/request_count\""
      aligner   = "ALIGN_DELTA"
      threshold = 1000
    }
    "Orders DLQ not empty" = {
      filter    = "resource.type=\"pubsub_subscription\" AND resource.labels.subscription_id=\"mastermind-orders-dlq\" AND metric.type=\"pubsub.googleapis.com/subscription/num_undelivered_messages\""
      aligner   = "ALIGN_MAX"
      threshold = 0
    }
    "Cloud SQL CPU high" = {
      filter    = "resource.type=\"cloudsql_database\" AND metric.type=\"cloudsql.googleapis.com/database/cpu/utilization\""
      aligner   = "ALIGN_MEAN"
      threshold = 0.8
    }
  }
}

resource "google_monitoring_alert_policy" "a" {
  for_each              = local.alerts
  display_name          = "Mastermind Books - ${each.key}"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.id]
  conditions {
    display_name = each.key
    condition_threshold {
      filter          = each.value.filter
      comparison      = "COMPARISON_GT"
      threshold_value = each.value.threshold
      duration        = "0s"
      aggregations {
        alignment_period   = "300s"
        per_series_aligner = each.value.aligner
      }
    }
  }
}

resource "google_monitoring_dashboard" "main" {
  dashboard_json = jsonencode({
    displayName = "Mastermind Books"
    gridLayout = {
      columns = "2"
      widgets = [for title, a in local.alerts : {
        title = title
        xyChart = {
          dataSets = [{
            timeSeriesQuery = {
              timeSeriesFilter = {
                filter      = a.filter
                aggregation = { alignmentPeriod = "300s", perSeriesAligner = a.aligner }
              }
            }
          }]
        }
      }]
    }
  })
}

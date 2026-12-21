variable "project_id" { type = string }
variable "region" {
  type    = string
  default = "us-central1"
  validation {
    condition     = contains(["us-east1", "us-west1", "us-central1", "europe-west1", "australia-southeast1"], var.region)
    error_message = "The Pluralsight GCP sandbox does not allow this region."
  }
}
variable "image" {
  type        = string
  description = "Only used when the service is first created. deploy.yml rolls out the real image afterwards."
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}
variable "enable_api_gateway" {
  type    = bool
  default = false
}
variable "alarm_email" { type = string }
variable "smtp_host" { type = string }
variable "smtp_port" {
  type    = number
  default = 587
}
variable "smtp_username" { type = string }
variable "smtp_password" {
  type      = string
  sensitive = true
}
variable "smtp_from_email" { type = string }

# ---------- Cloud CDN + Cloud Armor (cdn_armor.tf) ----------
variable "enable_cdn_armor" {
  type        = bool
  default     = false
  description = "Put a global HTTPS load balancer with Cloud CDN and Cloud Armor in front of API Gateway. Also creates the API Gateway, so enable_api_gateway is not needed."
}
variable "lb_domain" {
  type        = string
  default     = ""
  description = "Domain for the load balancer certificate. Leave empty to use <ip>.sslip.io. A custom domain must have an A record pointing at the lb_ip output."
}
variable "armor_preview" {
  type        = bool
  default     = false
  description = "true = Cloud Armor only logs what it would block (use first to check for false positives)."
}
variable "rate_limit_per_minute" {
  type    = number
  default = 300
}
variable "checkout_rate_limit_per_minute" {
  type    = number
  default = 10
}
variable "blocked_ip_ranges" {
  type    = list(string)
  default = []
}

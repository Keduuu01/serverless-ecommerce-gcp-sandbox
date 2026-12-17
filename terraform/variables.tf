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

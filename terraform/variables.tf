variable "project_id" { type = string }
variable "region" {
  type    = string
  default = "us-central1"
  validation {
    condition     = contains(["us-east1", "us-west1", "us-central1", "europe-west1", "australia-southeast1"], var.region)
    error_message = "The Pluralsight GCP sandbox does not allow this region."
  }
}
variable "image" { type = string } # built by the workflow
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

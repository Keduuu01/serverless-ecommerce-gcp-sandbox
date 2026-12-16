variable "project_id" { type = string }
variable "region" {
  type    = string
  default = "us-central1"
}
variable "image" { type = string } # built by the workflow
variable "domain" {
  type    = string
  default = "" # empty = <ip>.nip.io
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

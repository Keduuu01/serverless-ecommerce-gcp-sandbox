terraform {
  required_version = ">= 1.5.0"
  backend "gcs" {} # bucket name is passed by infra.yml (-backend-config)
  required_providers {
    google = { source = "hashicorp/google", version = "~> 6.20" }
    google-beta = { source = "hashicorp/google-beta", version = "~> 6.20" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
}

provider "google" {
  project               = var.project_id
  region                = var.region
  user_project_override = true
  billing_project       = var.project_id
  default_labels        = { project = "mastermind", managed_by = "terraform" }
}

provider "google-beta" {
  project               = var.project_id
  region                = var.region
  user_project_override = true
  billing_project       = var.project_id
}

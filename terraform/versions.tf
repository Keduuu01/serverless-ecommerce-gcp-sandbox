terraform {
  required_version = ">= 1.10.0"
  required_providers {
    google = { source = "hashicorp/google", version = "~> 6.20" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
  backend "gcs" {} # bucket and prefix are passed with -backend-config
}

provider "google" {
  project               = var.project_id
  region                = var.region
  user_project_override = true
  billing_project       = var.project_id
  default_labels        = { project = "mastermind", managed_by = "terraform" }
}

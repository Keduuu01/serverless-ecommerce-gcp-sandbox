# Private bucket, mounted read-only into Cloud Run, which serves the files
resource "google_storage_bucket" "frontend" {
  name                        = "${var.project_id}-${local.name}-frontend"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true
}

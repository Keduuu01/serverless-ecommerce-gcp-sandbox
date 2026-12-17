#!/usr/bin/env bash
# Removes what Terraform created. The state bucket and image repository stay.
set -euo pipefail
cd "$(dirname "$0")/.."
PROJECT_ID=${PROJECT_ID:-$(gcloud config get-value project)}
export TF_VAR_project_id="$PROJECT_ID" TF_VAR_region="${REGION:-us-central1}" TF_VAR_image=unused \
  TF_VAR_alarm_email=unused@example.com TF_VAR_smtp_host=unused TF_VAR_smtp_username=unused \
  TF_VAR_smtp_password=unused TF_VAR_smtp_from_email=unused@example.com
terraform -chdir=terraform init -reconfigure \
  -backend-config="bucket=$PROJECT_ID-tfstate" -backend-config="prefix=mastermind"
TF_VAR_enable_api_gateway="${ENABLE_API_GATEWAY:-false}" terraform -chdir=terraform destroy ${CI:+-auto-approve}

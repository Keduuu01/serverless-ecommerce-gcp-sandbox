#!/usr/bin/env bash
# Run from the project folder (Cloud Shell, laptop or GitHub runner):  bash scripts/deploy.sh
set -euo pipefail
cd "$(dirname "$0")/.."
PROJECT_ID=${PROJECT_ID:-$(gcloud config get-value project)}
REGION=${REGION:-us-central1}
: "${ALARM_EMAIL:?}" "${SMTP_HOST:?}" "${SMTP_USERNAME:?}" "${SMTP_PASSWORD:?}" "${SMTP_FROM_EMAIL:?}"

gcloud services enable run.googleapis.com compute.googleapis.com \
  firestore.googleapis.com pubsub.googleapis.com artifactregistry.googleapis.com \
  identitytoolkit.googleapis.com securetoken.googleapis.com apikeys.googleapis.com \
  monitoring.googleapis.com logging.googleapis.com serviceusage.googleapis.com \
  cloudresourcemanager.googleapis.com apigateway.googleapis.com servicemanagement.googleapis.com \
  servicecontrol.googleapis.com storage.googleapis.com --project "$PROJECT_ID"

gcloud artifacts repositories describe mastermind --location="$REGION" --project "$PROJECT_ID" >/dev/null 2>&1 ||
  gcloud artifacts repositories create mastermind --repository-format=docker --location="$REGION" --project "$PROJECT_ID"

IMAGE="$REGION-docker.pkg.dev/$PROJECT_ID/mastermind/app:$(date +%s)"
gcloud auth configure-docker "$REGION-docker.pkg.dev" --quiet
docker build -t "$IMAGE" app
docker push "$IMAGE"

export TF_VAR_project_id="$PROJECT_ID" TF_VAR_region="$REGION" TF_VAR_image="$IMAGE" \
  TF_VAR_alarm_email="$ALARM_EMAIL" TF_VAR_smtp_host="$SMTP_HOST" TF_VAR_smtp_port="${SMTP_PORT:-587}" \
  TF_VAR_smtp_username="$SMTP_USERNAME" TF_VAR_smtp_password="$SMTP_PASSWORD" \
  TF_VAR_smtp_from_email="$SMTP_FROM_EMAIL"
STATE_BUCKET="$PROJECT_ID-tfstate"
gcloud storage buckets describe "gs://$STATE_BUCKET" >/dev/null 2>&1 ||
  gcloud storage buckets create "gs://$STATE_BUCKET" --project "$PROJECT_ID" --location="$REGION" \
    --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets update "gs://$STATE_BUCKET" --versioning
terraform -chdir=terraform init -reconfigure \
  -backend-config="bucket=$STATE_BUCKET" -backend-config="prefix=mastermind"
terraform -chdir=terraform apply ${CI:+-auto-approve}
gcloud storage cp --recursive --cache-control=no-cache "frontend/*" \
  "gs://$(terraform -chdir=terraform output -raw frontend_bucket)/"

python3 -m venv .venv
.venv/bin/pip install --quiet google-cloud-firestore==2.19.0
PROJECT_ID="$PROJECT_ID" FIRESTORE_DB="$(terraform -chdir=terraform output -raw firestore_db)" .venv/bin/python scripts/seed_products.py

echo
echo "Base deployment finished. Private access:"
echo "  gcloud run services proxy mastermind --region $REGION --port 8080"

if [ "${ENABLE_API_GATEWAY:-false}" = "true" ]; then
  if TF_VAR_enable_api_gateway=true terraform -chdir=terraform apply ${CI:+-auto-approve}; then
    echo "Public URL: $(terraform -chdir=terraform output -raw public_url)"
  else
    echo "API Gateway step failed. The base app above still works."
  fi
fi

#!/usr/bin/env bash
# One-time bootstrap. Run it from the VS Code terminal (WSL, Linux or macOS):
#   bash scripts/bootstrap.sh <github-user/repo>
# This is step 1 of 3 and is mandatory: Infra and Deploy refuse to run until it has finished.
# Needs: git, gh and gcloud, with "gh auth login" and "gcloud auth login" already done.
#
# What it does (everything the GitHub Actions workflows must NOT do themselves):
#   1. creates the private GitHub repository
#   2. enables the Google Cloud APIs
#   3. creates the Terraform state bucket, the Artifact Registry repository and the Firestore database
#   4. creates the deployer service account + key
#   5. stores secrets/variables in GitHub
#   6. pushes the code, which starts Infra (infra.yml) and then Deploy (deploy.yml)
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=${1:-manojkumarsahoo-dev/serverless-ecommerce-gcp-sandbox}
REGION=${REGION:-us-central1}
SA_NAME=github-actions-deployer
AR_REPO=mindforge

for tool in git gh gcloud; do command -v "$tool" >/dev/null || { echo "Install $tool first"; exit 1; }; done
gh auth status >/dev/null
read -rp "Sandbox project ID: " PROJECT_ID
gcloud config set project "$PROJECT_ID"

# 1. Private repository
gh repo view "$REPO" >/dev/null 2>&1 || gh repo create "$REPO" --private

# 2. APIs (done here once, with your own credentials)
gcloud services enable \
  iam.googleapis.com cloudresourcemanager.googleapis.com serviceusage.googleapis.com \
  run.googleapis.com compute.googleapis.com firestore.googleapis.com pubsub.googleapis.com \
  artifactregistry.googleapis.com identitytoolkit.googleapis.com securetoken.googleapis.com \
  apikeys.googleapis.com monitoring.googleapis.com logging.googleapis.com \
  apigateway.googleapis.com servicemanagement.googleapis.com servicecontrol.googleapis.com \
  firebase.googleapis.com \
  storage.googleapis.com --project "$PROJECT_ID"

# 3. Terraform state bucket and image repository (they must outlive the Terraform stack)
STATE_BUCKET="$PROJECT_ID-tfstate"
gcloud storage buckets describe "gs://$STATE_BUCKET" >/dev/null 2>&1 ||
  gcloud storage buckets create "gs://$STATE_BUCKET" --project "$PROJECT_ID" --location="$REGION" \
    --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets update "gs://$STATE_BUCKET" --versioning

gcloud artifacts repositories describe "$AR_REPO" --location="$REGION" --project "$PROJECT_ID" >/dev/null 2>&1 ||
  gcloud artifacts repositories create "$AR_REPO" --repository-format=docker \
    --location="$REGION" --project "$PROJECT_ID"

# Firestore database (the Actions account cannot create it, so it is made here)
gcloud firestore databases describe --database=mindforge --project "$PROJECT_ID" >/dev/null 2>&1 ||
  gcloud firestore databases create --database=mindforge --location="$REGION" --project "$PROJECT_ID"

# 4. Service account for GitHub-hosted Actions
SA_EMAIL="$SA_NAME@$PROJECT_ID.iam.gserviceaccount.com"
gcloud iam service-accounts describe "$SA_EMAIL" --project "$PROJECT_ID" >/dev/null 2>&1 ||
  gcloud iam service-accounts create "$SA_NAME" --display-name="GitHub Actions Deployer" --project "$PROJECT_ID"

if gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:$SA_EMAIL" --role="roles/editor" --quiet >/dev/null 2>&1; then
  echo "Granted Editor to $SA_EMAIL"
else
  # Sandboxes block IAM changes. The default Compute Engine service account already has Editor.
  echo "This project does not allow IAM changes. Using the default Compute Engine service account instead."
  gcloud iam service-accounts delete "$SA_EMAIL" --project "$PROJECT_ID" --quiet >/dev/null 2>&1 || true
  PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')
  SA_EMAIL="$PROJECT_NUMBER-compute@developer.gserviceaccount.com"
  gcloud iam service-accounts describe "$SA_EMAIL" --project "$PROJECT_ID" >/dev/null ||
    { echo "Default Compute Engine service account not found."; exit 1; }
fi

KEY_FILE=$(mktemp)
trap 'rm -f "$KEY_FILE"' EXIT
gcloud iam service-accounts keys create "$KEY_FILE" --iam-account="$SA_EMAIL" --project "$PROJECT_ID"

# 5. Secrets & Variables
read -rp "Alert email: " ALARM_EMAIL
read -rp "Gmail address for sending mail: " SMTP_USER
read -rsp "Gmail App Password: " SMTP_PASSWORD; echo
read -rp "Put Cloud CDN + Cloud Armor in front of the store (public HTTPS load balancer)? (y/N): " EDGE
case "$(printf %s "$EDGE" | tr '[:upper:]' '[:lower:]')" in y|yes) ENABLE_EDGE=true; GATEWAY=y ;; *) ENABLE_EDGE=false ;; esac
if [ "$ENABLE_EDGE" = true ]; then
  echo "CDN + Armor sits in front of API Gateway, so API Gateway is enabled too."
else
  read -rp "Create a public URL with API Gateway? (y/N): " GATEWAY
fi

gh secret set GCP_PROJECT_ID -R "$REPO" --body "$PROJECT_ID"
gh secret set GCP_SA_KEY -R "$REPO" < "$KEY_FILE"
printf %s "$ALARM_EMAIL" | gh secret set ALARM_EMAIL -R "$REPO"
printf %s smtp.gmail.com | gh secret set SMTP_HOST -R "$REPO"
printf %s 587 | gh secret set SMTP_PORT -R "$REPO"
printf %s "$SMTP_USER" | gh secret set SMTP_USERNAME -R "$REPO"
printf %s "$SMTP_USER" | gh secret set SMTP_FROM_EMAIL -R "$REPO"
printf %s "$SMTP_PASSWORD" | gh secret set SMTP_PASSWORD -R "$REPO"
case "$(printf %s "$GATEWAY" | tr '[:upper:]' '[:lower:]')" in y|yes) ENABLE=true ;; *) ENABLE=false ;; esac
gh variable set ENABLE_API_GATEWAY -R "$REPO" --body "$ENABLE"
gh variable set ENABLE_CDN_ARMOR -R "$REPO" --body "$ENABLE_EDGE"
gh variable set GCP_REGION -R "$REPO" --body "$REGION"

# Marker that infra.yml checks: without it the pipeline refuses to start
gh variable set BOOTSTRAP_DONE -R "$REPO" --body "true"

# 6. Push the code. Infra runs first, Deploy follows when Infra succeeds.
[ -d .git ] || git init -b main
git add .
git diff --cached --quiet || git commit -m "Bootstrap store"
git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$REPO.git"
gh auth setup-git
BEFORE=$(git ls-remote origin refs/heads/main | cut -f1)
git push -u origin main
[ "$BEFORE" != "$(git rev-parse HEAD)" ] || gh workflow run infra.yml -R "$REPO" --ref main
echo "Bootstrap done. Watch Infra and Deploy here: https://github.com/$REPO/actions"

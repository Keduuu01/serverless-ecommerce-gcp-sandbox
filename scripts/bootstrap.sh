#!/usr/bin/env bash
# One-time setup, run in Cloud Shell:  bash scripts/bootstrap.sh <project-id> <github-user/repo>
set -euo pipefail
PROJECT_ID=${1:?project id}; REPO=${2:?github user/repo}; REGION=${REGION:-us-central1}
gcloud config set project "$PROJECT_ID"
NUM=$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')

gcloud services enable run.googleapis.com compute.googleapis.com sqladmin.googleapis.com \
  firestore.googleapis.com pubsub.googleapis.com secretmanager.googleapis.com \
  artifactregistry.googleapis.com identitytoolkit.googleapis.com securetoken.googleapis.com \
  apikeys.googleapis.com monitoring.googleapis.com logging.googleapis.com iam.googleapis.com \
  iamcredentials.googleapis.com sts.googleapis.com cloudresourcemanager.googleapis.com \
  serviceusage.googleapis.com

BUCKET="${PROJECT_ID}-tfstate"
gcloud storage buckets describe "gs://$BUCKET" >/dev/null 2>&1 || \
  gcloud storage buckets create "gs://$BUCKET" --location="$REGION" \
    --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets update "gs://$BUCKET" --versioning

gcloud artifacts repositories describe mastermind --location="$REGION" >/dev/null 2>&1 || \
  gcloud artifacts repositories create mastermind --repository-format=docker --location="$REGION"

SA="github-deployer@${PROJECT_ID}.iam.gserviceaccount.com"
gcloud iam service-accounts describe "$SA" >/dev/null 2>&1 || \
  gcloud iam service-accounts create github-deployer
sleep 15
# Owner is for a learning project only; narrow it for real use
gcloud projects add-iam-policy-binding "$PROJECT_ID" --member="serviceAccount:$SA" \
  --role=roles/owner --condition=None >/dev/null

gcloud iam workload-identity-pools describe github --location=global >/dev/null 2>&1 || \
  gcloud iam workload-identity-pools create github --location=global
gcloud iam workload-identity-pools providers describe github --location=global \
  --workload-identity-pool=github >/dev/null 2>&1 || \
  gcloud iam workload-identity-pools providers create-oidc github --location=global \
    --workload-identity-pool=github --issuer-uri=https://token.actions.githubusercontent.com \
    --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository" \
    --attribute-condition="assertion.repository=='${REPO}'"
gcloud iam service-accounts add-iam-policy-binding "$SA" --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/$NUM/locations/global/workloadIdentityPools/github/attribute.repository/$REPO" >/dev/null

echo
echo "Add these GitHub secrets:"
echo "GCP_PROJECT_ID  = $PROJECT_ID"
echo "GCP_DEPLOY_SA   = $SA"
echo "GCP_WIF_PROVIDER = projects/$NUM/locations/global/workloadIdentityPools/github/providers/github"
echo "TF_STATE_BUCKET = $BUCKET"

#!/usr/bin/env bash
# Run from the VS Code terminal (WSL, Linux or macOS):  bash setup.sh <github-user/repo>
# Needs: git, gh and gcloud, with "gh auth login" and "gcloud auth login" already done.
set -euo pipefail
cd "$(dirname "$0")"
REPO=${1:?usage: bash setup.sh <github-user/repo>}
ZONE=us-central1-a
VM=github-runner

for tool in git gh gcloud; do command -v "$tool" >/dev/null || { echo "Install $tool first"; exit 1; }; done
gh auth status >/dev/null
read -rp "Sandbox project ID: " PROJECT_ID
gcloud config set project "$PROJECT_ID"

# 1. Private repository
gh repo view "$REPO" >/dev/null 2>&1 || gh repo create "$REPO" --private
[ "$(gh repo view "$REPO" --json isPrivate -q .isPrivate)" = "true" ] ||
  { echo "Make $REPO private first: a self-hosted runner is unsafe on a public repo"; exit 1; }

# 2. Secrets
read -rp "Alert email: " ALARM_EMAIL
read -rp "Gmail address for sending mail: " SMTP_USER
read -rsp "Gmail App Password: " SMTP_PASSWORD; echo
read -rp "Create a public URL with API Gateway? (y/N): " GATEWAY
printf %s "$ALARM_EMAIL" | gh secret set ALARM_EMAIL -R "$REPO"
printf %s smtp.gmail.com | gh secret set SMTP_HOST -R "$REPO"
printf %s 587 | gh secret set SMTP_PORT -R "$REPO"
printf %s "$SMTP_USER" | gh secret set SMTP_USERNAME -R "$REPO"
printf %s "$SMTP_USER" | gh secret set SMTP_FROM_EMAIL -R "$REPO"
printf %s "$SMTP_PASSWORD" | gh secret set SMTP_PASSWORD -R "$REPO"
[ "${GATEWAY,,}" = "y" ] && ENABLE=true || ENABLE=false
gh variable set ENABLE_API_GATEWAY -R "$REPO" --body "$ENABLE"

# 3. Runner VM
gcloud services enable compute.googleapis.com
gcloud compute instances describe "$VM" --zone="$ZONE" >/dev/null 2>&1 ||
  gcloud compute instances create "$VM" --zone="$ZONE" --machine-type=e2-medium \
    --image-family=debian-12 --image-project=debian-cloud --scopes=cloud-platform
echo "Waiting for SSH..."
for i in $(seq 1 20); do
  gcloud compute ssh "$VM" --zone="$ZONE" --quiet --command=true >/dev/null 2>&1 && break
  [ "$i" = 20 ] && { echo "Could not SSH to the VM"; exit 1; }
  sleep 10
done

# 4. Tools and GitHub runner on the VM
VERSION=$(gh api repos/actions/runner/releases/latest -q .tag_name)
TOKEN=$(gh api -X POST "repos/$REPO/actions/runners/registration-token" -q .token)
gcloud compute scp scripts/setup-runner.sh scripts/register-runner.sh "$VM:." --zone="$ZONE" --quiet
gcloud compute ssh "$VM" --zone="$ZONE" --quiet --command="bash setup-runner.sh"
gcloud compute ssh "$VM" --zone="$ZONE" --quiet \
  --command="bash register-runner.sh $REPO $TOKEN ${VERSION#v}"
# 5. Push the code and start the deployment
[ -d .git ] || git init -b main
git add .
git diff --cached --quiet || git commit -m "Deploy store"
git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$REPO.git"
gh auth setup-git
BEFORE=$(git ls-remote origin refs/heads/main | cut -f1)
git push -u origin main
# A push with new commits starts Deploy by itself
[ "$BEFORE" != "$(git rev-parse HEAD)" ] || gh workflow run deploy.yml -R "$REPO" --ref main
echo "Watch it here: https://github.com/$REPO/actions"

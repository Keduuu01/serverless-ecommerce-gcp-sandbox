# Mastermind Books: serverless store on GCP (Pluralsight sandbox)

## Architecture
```mermaid
flowchart LR
  U[Customer] --> GW[API Gateway, optional] --> R[Cloud Run: mastermind]
  U -. login .-> IDP[Identity Platform]
  GCS[(Private frontend bucket)] --> R
  R --> FS[(Firestore: products, carts, orders)]
  R --> PS[Pub/Sub checkout] --> R
  R --> SMTP[SMTP email]
  R -.-> MON[Cloud Monitoring] --> ADMIN[Admin email]
```

## Run order (each step needs the one before it)
1. **Bootstrap (required, VS Code terminal)**: `bash scripts/bootstrap.sh <user/repo>` or the default build task (Ctrl+Shift+B). Creates the repo, enables APIs, creates the state bucket, image repository and service account, stores secrets/variables, then pushes.
2. **Infra (GitHub Actions, `infra.yml`)**: Terraform apply. Starts from the push, and fails with a clear error if bootstrap was not done.
3. **Deploy (GitHub Actions, `deploy.yml`)**: starts only after Infra succeeds. Builds the image, updates Cloud Run, uploads `frontend/`, seeds Firestore.

To redeploy later, push to `main` or re-run Infra; Deploy follows. `destroy.yml` is manual (type `destroy`).

Prerequisites for bootstrap: `git`, `gh` and `gcloud`, with `gh auth login` and `gcloud auth login` done.

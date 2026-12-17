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
The application adds no IAM role assignments. It runs as the default compute service account.

## Folders
| Path | Contents |
|---|---|
| `app/` | Python service (website, APIs, order consumer) |
| `frontend/` | Web page, copied to the frontend bucket |
| `terraform/` | All infrastructure; state is kept in `<project-id>-tfstate` |
| `setup.sh` | One-time setup from VS Code |
| `scripts/` | `deploy.sh`, `destroy.sh`, `setup-runner.sh`, product seeding |
| `data/` | Product list |
| `.github/workflows/` | Deploy and Destroy workflows |

## Deploy with GitHub Actions (from VS Code)
Open the folder in VS Code. On Windows, use a WSL terminal. Install `git`,
[GitHub CLI](https://cli.github.com) and the Google Cloud CLI, then sign in:
```bash
gh auth login -s workflow
gcloud auth login          # sandbox account
```
If Git has no identity yet, set `git config --global user.name` and `user.email`. Then:
```bash
bash setup.sh <github-user>/<repo>
```
It asks for the project ID, alert email and Gmail App Password, then creates the private
repository, secrets and runner VM, pushes the code and starts **Deploy**. Docker and Terraform
are installed on the VM, so you don't need them on your computer.

Later, `git push` to `main` redeploys. The public URL, if enabled, is at the end of the Deploy log.

Without API Gateway, run `gcloud run services proxy mastermind --region us-central1 --port 8080`
and open http://localhost:8080. Never make the repository public while the runner exists.

## Deploy without GitHub Actions
In Cloud Shell or on your laptop, export `ALARM_EMAIL`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD` and `SMTP_FROM_EMAIL` and run `bash scripts/deploy.sh`.

## Destroy
Actions > Destroy > Run workflow, type `destroy`. Then delete the VM:
`gcloud compute instances delete github-runner --zone=us-central1-a`.
The state bucket and image repository remain until the sandbox ends.

## New sandbox session
Run `gcloud auth login` with the new account, delete the old offline runner in GitHub
(Settings > Actions > Runners), then run `bash setup.sh <github-user>/<repo>` again.

## Troubleshooting
| Problem | Check |
|---|---|
| Permission denied | Stop and read which permission is named. The default service account needs Editor |
| Workflow stays queued | The runner is offline: `sudo ./svc.sh status` |
| Identity Platform already enabled | `terraform import google_identity_platform_config.main projects/<project-id>` |
| No email | Cloud Run logs of `mastermind`; use a Gmail App Password |
| Page shows Not Found | `frontend/index.html` must be in the frontend bucket |

## Sandbox limits
https://help.pluralsight.com/hc/en-us/articles/24393018682388-GCP-cloud-sandbox

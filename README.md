# MindForge Books: serverless store on GCP (Pluralsight sandbox)

## Architecture
```mermaid
flowchart LR
  U[Customer] --> GW[API Gateway, optional] --> R[Cloud Run: mindforge]
  U -. optional .-> LB[HTTPS LB + Cloud Armor + Cloud CDN] -.-> GW
  U -. login .-> IDP[Identity Platform]
  GCS[(Private frontend bucket)] --> R
  R --> FS[(Firestore: products, carts, orders)]
  R --> PS[Pub/Sub checkout] --> R
  R --> SMTP[SMTP email]
  R -.-> MON[Cloud Monitoring] --> ADMIN[Admin email]
```

## How it works
| Step | Where it runs | What it does |
|---|---|---|
| 1. Bootstrap | **VS Code terminal** (`scripts/bootstrap.sh`) | One-time setup of GCP and GitHub, then pushes the code |
| 2. Infra | **GitHub Actions** (`infra.yml`) | Terraform creates the cloud resources |
| 3. Deploy | **GitHub Actions** (`deploy.yml`) | Builds the app, releases it, uploads the frontend, loads the products |

The steps must be done in this order. Infra refuses to run if Step 1 was not done, and Deploy starts by itself only after Infra succeeds.

---

## Before you start (one time on your computer)

1. Open VS Code on Windows, Linux or macOS. On Windows use a **WSL** terminal: Terminal > New Terminal, then pick "Ubuntu (WSL)".
2. Install these tools: `git`, [GitHub CLI `gh`](https://cli.github.com/) and [Google Cloud CLI `gcloud`](https://cloud.google.com/sdk/docs/install).
3. Log in to both. Run each command in the VS Code terminal:
   ```bash
   gh auth login
   gcloud auth login
   ```
4. Have these ready, because Step 1 asks for them:
   - Your Pluralsight sandbox **project ID**
   - An **email** for alerts
   - A **Gmail address** and a Gmail **App Password** (Google Account > Security > 2-Step Verification > App passwords)
   - Your answer to "public URL with API Gateway?" (`y` or `n`)
5. Open this project folder in VS Code: File > Open Folder.

---

## Step 1: Bootstrap (VS Code terminal)

In the VS Code terminal, from the project folder, run:

```bash
bash scripts/bootstrap.sh <github-user>/<repo-name>
```

Example:

```bash
bash scripts/bootstrap.sh your-github-user/mindforge-books
```

You can also press **Ctrl+Shift+B** (the default build task) and type the repo name when asked.

What you will be asked, in order:

| Prompt | Enter |
|---|---|
| Sandbox project ID | your Pluralsight GCP project ID |
| Alert email | the email that receives monitoring alerts |
| Gmail address for sending mail | the Gmail that sends order emails |
| Gmail App Password | the app password (typing is hidden) |
| Create a public URL with API Gateway? (y/N) | `y` for a public URL, `n` for private access only |

What the script does for you:
1. Creates a private GitHub repository
2. Enables the Google Cloud APIs
3. Creates the Terraform state bucket (`<project>-tfstate`), the Artifact Registry repository (`mindforge`) and the Firestore database (`mindforge`)
4. Creates the `github-actions-deployer` service account and key
5. Saves everything as GitHub secrets and variables (and sets `BOOTSTRAP_DONE`)
6. Commits and pushes the code, which starts Step 2

When it prints `Bootstrap done`, go to Step 2. Do not run Step 1 again unless something in it failed.

---

## Step 2: Infra (GitHub Actions, automatic)

Nothing to run. The push from Step 1 starts the **Infra** workflow.

1. Open `https://github.com/<github-user>/<repo-name>/actions`
2. Click the **Infra** run and wait for the green check.
3. Open the run summary to see the Cloud Run service, the frontend bucket and, if you chose API Gateway, the public URL.

If it fails with "Bootstrap has not been run", go back to Step 1.

To run Infra again: Actions > Infra > **Run workflow**.

---

## Step 3: Deploy (GitHub Actions, automatic)

Nothing to run. When Infra succeeds, the **Deploy** workflow starts by itself and:
1. Builds the Docker image from `app/` and pushes it to Artifact Registry
2. Updates the Cloud Run service to the new image
3. Uploads `frontend/` to the bucket
4. Loads `data/products.json` into Firestore

Wait for the green check on the **Deploy** run. Its summary shows the image and the access command.

---

## Open the store

**With API Gateway:** use the Public URL from the Infra run summary.

**Private access (no gateway):** run this in the VS Code terminal and open http://localhost:8080:
```bash
gcloud run services proxy mindforge --region us-central1 --port 8080
```

---

## Optional: Cloud CDN + Cloud Armor

Answer `y` to "Put Cloud CDN + Cloud Armor in front of the store?" in Step 1, or on an existing repo set the GitHub variable `ENABLE_CDN_ARMOR=true` and re-run **Infra**. API Gateway is created automatically as the load balancer's backend.

What you get (`terraform/cdn_armor.tf`):
- A global HTTPS load balancer with a static IP. Port 80 redirects to HTTPS. The certificate uses `<ip>.sslip.io` unless you set the GitHub variable `LB_DOMAIN` (point an A record at the `lb_ip` output). Google-managed certificates take up to about an hour to become ACTIVE.
- **Cloud Armor** policy `mindforge-armor`: OWASP WAF rules (SQLi, XSS, LFI, RCE, scanners, protocol attacks), rate limit of 300 requests/min per IP (10/min on checkout), optional IP deny list, Adaptive Protection.
- **Cloud CDN** with `USE_ORIGIN_HEADERS`: `app/main.py` marks products, `config.js` and `index.html` as public (5 min, 1 hour, 1 min) and cart/orders as `private, no-store`, so user data is never cached.
- The load balancer sends traffic to **API Gateway**, which calls the IAM-protected Cloud Run service. The sandbox does not allow IAM changes, so the load balancer cannot call Cloud Run directly. The API Gateway hostname stays public, so it can still be reached without Armor.

Tips:
- Set `armor_preview = true` first to log what Armor would block, then turn it off.
- Cloud Armor backend rules apply to cache misses only; cache hits are served by the CDN without them.
- After a frontend change, cached pages can stay up to 60 seconds. To purge sooner: `gcloud compute url-maps invalidate-cdn-cache mindforge-urlmap --path "/*"`.
- Check the certificate: `gcloud compute ssl-certificates list`.

## Change something later

| You changed | What to do |
|---|---|
| App code, frontend or products (`app/`, `frontend/`, `data/`) | `git add .`, `git commit -m "message"`, `git push`. Infra runs (nothing to change), then Deploy releases it. |
| Terraform (`terraform/`) | Same: commit and push. |
| A secret such as the Gmail App Password | Update it in GitHub: Settings > Secrets and variables > Actions, then re-run **Infra**. |

## Remove everything

Actions > **Destroy** > Run workflow > type `destroy`. This removes what Terraform created. The state bucket, the image repository, the Firestore database and the service account from Step 1 stay.

## Troubleshooting

| Problem | Fix |
|---|---|
| `Install git/gh/gcloud first` | Install the missing tool, then run Step 1 again |
| `gh auth status` fails | Run `gh auth login` |
| Infra says "Bootstrap has not been run" | Run Step 1 |
| Infra says "State bucket missing" or "Artifact Registry repo missing" | Run Step 1 again |
| Deploy never starts | Infra did not succeed. Open the Infra run and fix the error. |
| Scripts fail with `\r` errors on Windows | Use a WSL terminal. `.gitattributes` already forces LF line endings. |
| Bootstrap says the project does not allow IAM changes | Expected in sandboxes. The script switches to the default Compute Engine service account by itself. |

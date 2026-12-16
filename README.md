# Mastermind Books on GCP

Serverless e-commerce with Terraform + GitHub Actions, ported from the AWS version.

```mermaid
flowchart LR
  U[Users] --> LB[HTTPS Load Balancer]
  LB -->|default, CDN| GCS[(Cloud Storage)]
  LB -->|/api/*, Cloud Armor| CAT[Run: catalog]
  LB --> CART[Run: cart]
  LB --> ORD[Run: orders]
  CAT --> FS[(Firestore)]
  CART --> FS
  CART --> PS[Pub/Sub checkout]
  PS --> ORD --> SQL[(Cloud SQL MySQL)]
  PS --> N[Run: notifier] --> SMTP[SMTP email]
  PS -. after 5 failures .-> DLQ[Dead-letter topic]
  U -. login .-> IDP[Identity Platform]
```

| AWS | GCP |
|---|---|
| CloudFront + S3 | External HTTPS LB + Cloud CDN + Cloud Storage |
| WAF | Cloud Armor (API backends: SQLi, XSS, 1000 req/5 min/IP) |
| API Gateway | LB path routing; each service verifies the login token |
| Lambda | Cloud Run (one image, 4 services) |
| DynamoDB | Firestore |
| Cognito | Identity Platform (email link verification, not a 6-digit code) |
| EventBridge + SQS + DLQ | Pub/Sub |
| RDS MySQL + Proxy | Cloud SQL MySQL with the Cloud Run connector |
| Secrets Manager / SSM | Secret Manager |
| CloudWatch + SNS | Cloud Monitoring |
| IAM keys | Workload Identity Federation (no keys) |

## Cost
Roughly US$35/month if left running (mostly the load balancer, Cloud Armor and Cloud SQL). Check the pricing calculator and run **Destroy** after use.

## Deploy
1. Create a GCP project with billing enabled and an empty GitHub repo.
2. In Cloud Shell, upload this folder and run:
   `bash scripts/bootstrap.sh <project-id> <github-user>/<repo>`
3. Add GitHub secrets: the four printed by the script, plus `ALARM_EMAIL`, `SMTP_HOST`, `SMTP_PORT` (587 or 465), `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_FROM_EMAIL`. For Gmail use an App Password.
4. Push to `main`. The site URL is in the workflow run summary.
5. Wait for the certificate to become ACTIVE (often 15-60 minutes):
   `gcloud compute ssl-certificates list`
6. Sign up, click the email link (check spam), log in, add to cart, check out.

To use your own domain, add `TF_VAR_domain` to the workflow env and point an A record at the `lb_ip` output.

To change region, edit `REGION` and `TF_VAR_region` in all three workflows and run bootstrap with `REGION=...`.

## Troubleshooting
| Symptom | Fix |
|---|---|
| Identity Platform "already enabled" | `terraform import google_identity_platform_config.main projects/<project-id>` |
| `allUsers` or `invoker_iam_disabled` rejected | An organisation policy blocks public access; use a personal project |
| SSL error right after deploy | Certificate still provisioning |
| No email | Cloud Run logs of `mastermind-notifier` |
| Orders missing | Logs of `mastermind-orders`, then the `mastermind-orders-dlq` subscription |

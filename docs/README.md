# lume-infra docs

What concerns only the infrastructure: how its code is laid out, how a change reaches the cluster and
the providers, and how secrets and configuration reach each app. What runs where is in `lume-backlog`'s
System overview (doc-5); how a version moves from a task to production is in its Development lifecycle
(doc-6).

| Doc | Holds |
|---|---|
| [Conventions](conventions.md) | The tools, the rules CI enforces, and how a task here is checked |

## Layout

| Path | Holds |
|---|---|
| `terraform/` | One root module: the DigitalOcean (cluster, database), Cloudflare (DNS, Pages, R2), Grafana Cloud and Sentry resources, and the Kubernetes Secrets Terraform writes. One file per provider's resources |
| `bootstrap/` | What is applied once, by hand, before Argo CD can take over: Argo CD itself, ksops, the age key's Secret, and the root application |
| `apps/` | Argo CD's applications: the root, which reads this folder, and one per chart, each pointing at its values in `environments/production/` |
| `charts/<app>/` | A Helm chart per app: `lume-api` first, later `lume-cellar` |
| `environments/production/<app>/values.yaml` | The app's version (its image tag), its configuration, and nothing secret |
| `environments/production/<app>/secrets.sops.yaml` | The app's hand-made secrets, encrypted with SOPS |
| `.sops.yaml` | The age public key every secret is encrypted to |

Platform pieces the cluster runs, each an application in `apps/` from its upstream chart, with its
values in `environments/production/`:

| Piece | Does |
|---|---|
| Argo CD, with ksops | Syncs the cluster from this repo, decrypting SOPS files |
| Traefik | The ingress controller, behind DigitalOcean's load balancer, serving Cloudflare's origin certificate |
| Grafana Alloy | From Grafana's Kubernetes monitoring chart: the cluster's, the API's and the database's logs, metrics and traces to Grafana Cloud |

## How a change reaches production

```mermaid
flowchart LR
  pr[Pull request] -->|CI: terraform plan, helm lint| review[Review]
  review -->|merge| branch[Integration branch, or main]
  branch -->|CI: terraform apply| providers[DigitalOcean, Cloudflare, Grafana, Sentry]
  branch -->|Argo CD syncs| cluster[Cluster]
```

- A pull request shows Terraform's plan as a comment, and lints the charts.
- Merging applies the plan, from CI. Outside a milestone that's a merge into `main`; during one, into
  the milestone's integration branch, since production stands in for staging (doc-6).
- Argo CD follows the branch doc-6 names: the running milestone's integration branch, or `main`.
- A version commit from another repo's CI changes only `environments/production/<app>/values.yaml`,
  as the GitHub Actions bot.
- Nobody runs `terraform apply` or `kubectl apply` by hand, except the one-time steps below.

## One-time steps, by hand

1. Turn R2 on in Cloudflare, create the state bucket `lume-terraform-state` and an R2 token for it.
2. Put the providers' tokens in the repo's GitHub Actions secrets (see Credentials).
3. Run the first `terraform apply` from your machine: it creates the cluster.
4. Generate the age key; keep its private half in your password manager; put its public half in
   `.sops.yaml`.
5. Apply `bootstrap/` with `kubectl`: Argo CD, ksops, the age key's Secret and the root application.
   From then on Argo CD and CI do the rest.

## Terraform's state

In the R2 bucket `lume-terraform-state`, through Terraform's S3 backend, with S3's lock file
(`use_lockfile`). The state holds the secrets Terraform generates, so the bucket is private and its
keys are only in CI and on your machine.

## Secrets

| Secret | Made by | Reaches the cluster |
|---|---|---|
| The database users' passwords (`lume_owner`, `lume_app`) | Terraform, through DigitalOcean's API | A Kubernetes Secret Terraform writes |
| The R2 keys for the files bucket | Terraform | A Kubernetes Secret Terraform writes |
| Cloudflare's origin certificate | Terraform | A Kubernetes TLS Secret Terraform writes, which Traefik serves |
| The Sentry DSN | Terraform, from the Sentry project | A Kubernetes Secret Terraform writes |
| Grafana Cloud's tokens for Alloy | Terraform | A Kubernetes Secret Terraform writes |
| The Resend API key | You, in Resend | `secrets.sops.yaml` |
| The admin API key's hash | You: the key goes in your shell's `LUME_API_KEY`, its hash here | `secrets.sops.yaml` |
| The pull secret for GitHub's container registry | You: a token with `read:packages` | `secrets.sops.yaml` |
| The age private key | You | Once, by hand, in `bootstrap/` |

A secret Terraform writes never appears in this repo; a hand-made one appears only encrypted.

## Credentials

The GitHub Actions secrets CI uses:

| Secret | For |
|---|---|
| `DIGITALOCEAN_TOKEN` | DigitalOcean's resources |
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | The state bucket |
| `CLOUDFLARE_API_TOKEN` | The zone, Pages and R2 |
| `GRAFANA_CLOUD_TOKEN` | Grafana's stack, alerts and contact points |
| `SENTRY_AUTH_TOKEN` | Sentry's projects |

Terraform reads the cluster's credentials from DigitalOcean, so CI holds no kubeconfig.

## The database

Terraform creates the `lume` database and its two users, `lume_owner` and `lume_app`, through
DigitalOcean's API. Flyway, running as `lume_owner` when the API starts, creates the schemas and
grants `lume_app` what `lume-api`'s `patterns/tenancy.md` says. The database accepts connections only
from the cluster.

## lume-api's configuration

| Key | Value in production | From |
|---|---|---|
| The database's address, and each user's name and password | The managed database | Terraform's Secret |
| `lume.email.resend-api-key` | | `secrets.sops.yaml` |
| `lume.email.from` | `no-reply@lumeserve.com` | `values.yaml` |
| `lume.web.sign-in-url` | `https://app.lumeserve.com/sign-in` | `values.yaml` |
| `lume.files.public-base-url` | `https://files.lumeserve.com` | `values.yaml` |
| The files bucket, R2's S3 address and keys | | Terraform's Secret, and `values.yaml` for the name and the address |
| The admin key's hash | | `secrets.sops.yaml` |
| The Sentry DSN | | Terraform's Secret |
| Where traces and metrics go | Alloy, in the cluster | `values.yaml` |

A new key in an app's configuration is added here, and its value in `environments/production/`, in the
task that adds the key, or in a `lume-infra` task the app's task depends on.

## Files

One R2 bucket, `lume-files`, in Terraform: public, read at `files.lumeserve.com`, its custom domain in
Cloudflare. Apps upload to it through presigned URLs at R2's S3 address, allowed from
`app.lumeserve.com` by its CORS rule. A lifecycle rule deletes what is under `pending/` after a day.

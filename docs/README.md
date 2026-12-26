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
| `terraform/` | One root module: the Hetzner Cloud (server, firewall, k3s's certificates), Cloudflare (DNS, redirect, cache and rate limiting rules, bot settings, Email Routing, the tunnel, Access, Pages, R2), Grafana Cloud and Sentry resources, and the Kubernetes Secrets Terraform writes. One file per provider's resources |
| `terraform/admin.auto.tfvars` | The public SSH key allowed into the Hetzner server; public, so committed |
| `terraform/resend.auto.tfvars` | Resend's DNS record values, copied from Resend's domain page; public, so committed |
| `bootstrap/` | What is run once, by hand, before Argo CD can take over: `apply.sh` installs Argo CD with ksops from the same chart and values as its application, makes the age key's Secret from your copy of the key, applies the repository credential and the root application; `make-repo-secret.sh` writes the repository credential, encrypted; `make-api-secrets.sh` writes `lume-api`'s hand-made secrets, encrypted. The age key itself is never committed |
| `apps/` | Argo CD's applications, as a Helm chart, following `main`: the root, `lume-root`, which manages itself and reads this folder, and one per chart. Each has two sources: the chart, with its values in `environments/production/<app>/`, and that folder: built by kustomize with ksops for an app with hand-made secrets (`lume-api`, Argo CD), otherwise only a reference to it (`ref: values`) |
| `charts/<app>/` | A Helm chart per app: `lume-api`, `lume-db` (the database's CloudNativePG `Cluster`), `lume-cellar` |
| `environments/production/<app>/values.yaml` | The app's version (its image tag), its configuration, and nothing secret |
| `environments/production/<app>/secrets.sops.yaml` | The app's hand-made secrets, as Kubernetes Secrets encrypted with SOPS |
| `environments/production/<app>/kustomization.yaml`, `secret-generator.yaml` | The ksops generator that decrypts `secrets.sops.yaml` when Argo CD syncs |
| `.sops.yaml` | The age public key every secret is encrypted to |

Platform pieces the cluster runs, each an application in `apps/` from its upstream chart, with its
values in `environments/production/`:

| Piece | Does |
|---|---|
| Argo CD, with ksops | Syncs the cluster from this repo, decrypting SOPS files, and shows `lume-api`'s and `lume-cellar`'s deploys in GitHub (see Deploys in GitHub); its UI is at `argocd.lumeserve.com` (see Argo CD's UI) |
| CloudNativePG | The operator that runs Postgres (see The database), in `cnpg-system` |
| The Barman Cloud plugin | CloudNativePG's plugin that backs the database up to R2 (see The database), in `cnpg-system`, next to the operator |
| cert-manager | Issues the certificates the plugin and the operator talk over, with the plugin chart's own self-signed issuer, in `cert-manager` |
| cloudflared | The Cloudflare tunnel's connector (see The tunnel), from `charts/cloudflared`, in `cloudflared` |
| Grafana Alloy | From Grafana's Kubernetes monitoring chart, in `monitoring`: the cluster's, the API's and the database's logs, metrics and traces, and lume-cellar's logs to Grafana Cloud (see Monitoring) |

## How a change reaches production

```mermaid
flowchart LR
  pr[Pull request] -->|CI: terraform plan, helm lint| review[Review]
  review -->|merge| int[Integration branch]
  int -->|you fast-forward| main[main]
  main -->|CI: terraform apply| providers[Hetzner Cloud, Cloudflare, Grafana, Sentry]
  main -->|Argo CD syncs| cluster[Hetzner cluster]
```

- A pull request shows Terraform's plan against production as a comment, and lints the charts.
- Production is `main` (doc-6, Until staging exists). A merge into the integration branch changes
  nothing in production; a push to `main` applies the plan, from CI, and Argo CD syncs from `main`.
- A version commit from another repo's CI changes only `environments/production/<app>/values.yaml`,
  as `lume-bot` (see The GitHub App).
- Nobody runs `terraform apply` or `kubectl apply` by hand, except the one-time steps below.

### Deploys in GitHub

`lume-api` and `lume-cellar` each show, in their own GitHub repo, which version runs in production and how
its deploy went: a GitHub deployment of the tag `v<version>`, in the environment `production`, linking to
that version's release. Argo CD's notifications controller writes it, as `lume-bot`, with the key in
`lume-infra-repo`; its trigger, `on-deploy`, and template are in `environments/production/argo-cd/values.yaml`.

| State | When |
|---|---|
| In progress | The version is on `main` and Argo CD is syncing it, or has synced it and its pod isn't ready yet |
| Success | It is synced and healthy |
| Failure | The sync failed after its retries, or the new pod wasn't ready within 10 minutes (Kubernetes' default progress deadline) |

- The version is the image's in the sync's own result. A sync that fails before it reaches the Deployment
  has none, and a chart that doesn't render never starts one: neither shows in GitHub, which goes on
  showing the version that runs. Argo CD says why.
- A sync that applies the Deployment again with the same version, such as for a configuration change,
  updates that version's deployment.
- Going back to an earlier version updates that version's old deployment, so the newer version's stays the
  latest one in GitHub, though it no longer runs.
- An application is included by the annotation `notifications.argoproj.io/subscribe.on-deploy.github` in
  `apps/`; its name must be its repo's.

## One-time steps, by hand

These are yours: an agent never runs them.

Accounts and keys, before any task:

- `lumeserve.com`'s nameservers pointed to Cloudflare.
- The Hetzner Cloud account, its project `lume`, and a read and write API token for it.
- Resend's domain and an API key; the Sentry organisation, EU region; the Grafana Cloud stack, EU
  region; Grafana IRM on your phone, with its default and important notification rules set to a mobile
  push (Terraform can't set them with a service account); the Renovate app on the organisation.
- `lume-bot` (see The GitHub App); `lume-backlog`'s Actions access set to "Accessible from
  repositories in the `cantilevr` organization", so its reusable workflow can be called.
- A `read:packages` token, in the organisation's secret `PACKAGES_READ_TOKEN` (see Credentials) and in
  your `.npmrc`.

Then, in order, as the tasks that need them come up:

1. Turn R2 on in Cloudflare, create the state bucket `lume-terraform-state` and an R2 token for it.
2. Put the providers' tokens in the repo's GitHub Actions secrets (see Credentials).
3. Generate the age key; keep its private half in your password manager; put its public half in
   `.sops.yaml`.
4. Encrypt the hand-made secrets into each app's `secrets.sops.yaml` (see Secrets). For `lume-api`,
   run `bootstrap/make-api-secrets.sh <your GitHub user>` with `RESEND_API_KEY`, `LUME_API_KEY` and
   `GHCR_TOKEN` (`read:packages`) set, and commit the file it writes.
5. Run `bootstrap/make-repo-secret.sh` with `lume-bot`'s App id, installation id and key file, and
   commit the `environments/production/argo-cd/secrets.sops.yaml` it writes. Once that is on `main`,
   run `bootstrap/apply.sh` with your copy of the age key, with `KUBECONFIG` pointing at the cluster
   (see Hetzner Cloud): Argo CD, ksops, the age key's Secret,
   `lume-infra-repo` and the root application. It needs `kubectl`, `helm`, `sops` and `yq`.
   From then on Argo CD and CI do the rest.
6. Before Console's Pages project is first applied, install Cloudflare Pages' GitHub app on the
   `cantilevr` organisation, with access to `lume-console`, from Cloudflare's dashboard (Workers &
   Pages, Connect to Git). Terraform can't make that connection; it only names the repository. The
   site's project needs `lume-site` added to the app's repositories the same way.
7. Before Email Routing is first applied, add Email Routing Rules (zone) and Email Routing Addresses
   (account), edit, to `CLOUDFLARE_API_TOKEN`. Once it is applied, click the link Cloudflare emails to
   `ALERT_EMAIL`: nothing is forwarded until the destination is verified.
8. Before the flood rule and the bot settings are first applied (see Floods and bots), add Zone WAF and
   Bot Management (zone), edit, to `CLOUDFLARE_API_TOKEN`.
9. Before Cloudflare Access is first applied (see Argo CD's UI):
   - Create the Zero Trust organisation in Cloudflare's dashboard (Zero Trust): a team name and the Free
     plan, which asks for payment details but charges nothing.
   - Add Access: Apps and Policies and Access: Identity Providers (account), edit, to
     `CLOUDFLARE_API_TOKEN`.
   - Set the GitHub Actions secret `ARGOCD_EMAIL`.

   Once it is applied, sign in as `admin` with the password Argo CD made at its first start, read with
   `KUBECONFIG` pointing at the cluster (see Hetzner Cloud):
   `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d`.
   Change it in the UI (User Info, Update Password), keep the new one in your password manager, and
   delete that Secret.
10. Before Argo CD's notifications are first deployed (see Deploys in GitHub), give `lume-bot` the
    Deployments permission, read and write, in its GitHub App settings, and accept it for the `cantilevr`
    organisation.

## Terraform's state

In the R2 bucket `lume-terraform-state`, in R2's EU jurisdiction (its S3 address has `.eu.`), through Terraform's S3 backend, with S3's lock file
(`use_lockfile`). The state holds the secrets Terraform generates, so the bucket is private and its
keys are only in CI and on your machine, in `.env` (`.env.example` lists them). Terraform doesn't read
that file: load it first, from the repo's root, with `set -a; . ./.env; set +a`.

In CI, only the apply takes the lock. A pull request's plan runs with `-lock=false`: it only reads the state,
and a push cancels it, which could leave the state locked for every plan and apply after it. A plan that
runs during an apply can show an out-of-date result; the apply makes its own plan.

## Secrets

| Secret | Made by | Reaches the cluster |
|---|---|---|
| The database users' passwords (`lume_owner`, `lume_app`) | Terraform (`random_password`) | Kubernetes Secrets Terraform writes: one per user for CloudNativePG, and both in `lume-api-terraform` |
| The R2 keys for the files bucket | Terraform | A Kubernetes Secret Terraform writes |
| The R2 keys for the database's backups | Terraform | `lume-db-backups`, a Kubernetes Secret Terraform writes |
| The Sentry DSNs (`lume-api`'s, `lume-cellar`'s) | Terraform, from each Sentry project | A Kubernetes Secret Terraform writes per app |
| Grafana Cloud's token for Alloy | Terraform | `grafana-cloud`, a Kubernetes Secret Terraform writes |
| The tunnel's token | Terraform, from Cloudflare | `cloudflared-token`, a Kubernetes Secret Terraform writes |
| The Resend API key | You, in Resend | `secrets.sops.yaml` |
| The admin API key's hash | You: the key goes in your shell's `LUME_API_KEY`; its SHA-256, in lowercase hex, here | `secrets.sops.yaml` |
| The pull secret for GitHub's container registry | You: a token with `read:packages` | `secrets.sops.yaml` |
| The age private key | You | Once, by hand, by `bootstrap/apply.sh` |
| `lume-bot`'s key, as the repository credential | You, through `bootstrap/make-repo-secret.sh` | `secrets.sops.yaml`, applied by hand once, then by Argo CD |

A secret Terraform writes never appears in this repo; a hand-made one appears only encrypted.

Terraform creates the `lume`, `monitoring` and `cloudflared` namespaces, before the Secrets it writes into
them; `bootstrap/` creates `argocd`.

| Namespace | Holds | Secrets |
|---|---|---|
| `lume` | `lume-api`, `lume-cellar`, and the database `lume-db` | `lume-api-terraform` (database users, R2 keys, Sentry DSN), `lume-api-sops` (Resend key, admin key's hash), `ghcr-pull` (made with `lume-api`'s secrets, and used by `lume-cellar` too), `lume-cellar-terraform` (Sentry DSN), `lume-db-owner` and `lume-db-lume-app` (each user's name and password, for CloudNativePG), `lume-db-backups` (the backups bucket's keys), and the certificates CloudNativePG makes |
| `cnpg-system` | CloudNativePG's operator and its Barman Cloud plugin, made by Argo CD | The plugin's certificates, from cert-manager |
| `cert-manager` | cert-manager, made by Argo CD | Its own |
| `cloudflared` | cloudflared | `cloudflared-token` |
| `monitoring` | Alloy, the Alloy Operator, kube-state-metrics and Node Exporter | `grafana-cloud` |
| `argocd` | Argo CD, with ksops | `sops-age`; `lume-infra-repo`, the repository credential: `lume-bot`'s App id, installation id and key, so Argo CD can read this private repo and write deploys to GitHub, in `environments/production/argo-cd/secrets.sops.yaml` |

## Credentials

The GitHub Actions secrets CI uses. The three that several repos use are saved once, in the `cantilevr`
organisation: `LUME_BOT_CLIENT_ID` and `LUME_BOT_PRIVATE_KEY` for every repo, new ones included, and
`PACKAGES_READ_TOKEN` for a chosen list, the repos whose workflows read it (`lume-api`, `lume-cellar`,
`lume-cli`, `lume-console`, `lume-infra` and `lume-site`). A repo never holds a copy of one, since its
copy would win over the organisation's. The rest are this repo's own. On GitHub's free plan the
organisation's secrets reach public repos only.

| Secret | For |
|---|---|
| `HCLOUD_TOKEN` | A read and write API token of the Hetzner Cloud project `lume` |
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | The state bucket |
| `CLOUDFLARE_API_TOKEN` | For `lumeserve.com`: Zone Settings, DNS, SSL and Certificates (which revoked the origin certificate), Single Redirect (the site's `www` redirect), Cache Rules (lume-cellar's resized photos), Zone WAF (the rate limiting rule), Bot Management (the bot protections, off) and Email Routing Rules, all edit; for the account: Cloudflare Pages, Workers R2 Storage and Account API Tokens (the files bucket's keys), Cloudflare Tunnel, Email Routing Addresses, and Access: Apps and Policies and Access: Identity Providers (Argo CD's UI), edit |
| `GRAFANA_CLOUD_TOKEN` | A Grafana Cloud access policy token that can read the stack, create access policies and their tokens (Alloy's, synthetic monitoring's), and create the stack's service account `lume-terraform`, which manages the alerts (see Alerts) |
| `SENTRY_AUTH_TOKEN` | A Sentry user auth token with `project:admin`, `org:read` and `alerts:write`, for the projects, their keys, and the alerts; an organisation token can't take `project:admin` |
| `PACKAGES_READ_TOKEN` | The `read:packages` token, handed to Console's and the site's Pages builds through the Terraform variable `packages_read_token` |
| `LUME_BOT_CLIENT_ID`, `LUME_BOT_PRIVATE_KEY` | `lume-bot`, for the pull request comments |
| `ALERT_EMAIL` | The address alerts that aren't urgent are emailed to, and `privacidade@lumeserve.com` is forwarded to |
| `ARGOCD_EMAIL` | The only address Cloudflare Access lets into Argo CD's UI, handed to Terraform as `argocd_email`, which is sensitive |

Terraform signs its own client certificate for the cluster (see Hetzner Cloud), so CI holds no kubeconfig. The address
alerts that aren't urgent are emailed to is the GitHub Actions secret `ALERT_EMAIL`, which you set;
Terraform reads it as `alert_email`, which is sensitive. It is a secret, not a variable, because this
repo is public: Actions masks a secret in its logs, but prints a variable.

## The GitHub App

`lume-bot`, a GitHub App of the `cantilevr` organisation, installed on every lume repo with contents,
pull requests, workflows and deployments write. GitHub refuses a push that changes `.github/workflows/`
without workflows, and landing fast-forwards branches that hold them; deployments is for Argo CD (see
Deploys in GitHub). No branch is protected while the organisation is on GitHub's free plan,
where private repositories can't have protection: CI runs on every pull request and you merge only
when it passes. `lume-bot` pushes its commits straight to their branch.
Every repo's CI has its client ID and key from the organisation's secrets `LUME_BOT_CLIENT_ID` and
`LUME_BOT_PRIVATE_KEY` (see Credentials), and makes a short-lived token from them. It authors:

| Commit | In |
|---|---|
| A deployable's version | `lume-infra`, `environments/production/<app>/values.yaml` |
| A task's status | `lume-backlog` |
| Landing's fast-forwards | Every repo's `main` |

## Hetzner Cloud

lume runs on one Hetzner Cloud server running k3s, in the project `lume`, which you made by hand
(One-time steps). There is no load balancer and no Ingress: the Cloudflare tunnel routes
`api.lumeserve.com` straight to `lume-api`'s Service, `cellar.lumeserve.com` to `lume-cellar`'s, and
`argocd.lumeserve.com` to Argo CD's (see The tunnel). DigitalOcean, where lume ran before, is gone.

| Piece | Is |
|---|---|
| `lume-server` | A `cax21`: 4 Arm vCPUs, 8 GB and an 80 GB disk, in `nbg1` (Nuremberg), since `fsn1` had no Arm capacity when it was created, on Ubuntu 24.04, with a public IPv4 and IPv6 address. Delete and rebuild protection are on, so neither Terraform nor the console removes it without turning them off first. No Hetzner backups: the cluster is rebuilt from this repo, and the database's data comes back from R2 |
| `lume-firewall` | Lets in only TCP 6443, the Kubernetes API, from anywhere, since CI reaches it from GitHub's runners; k3s accepts only a client certificate signed by its client CA. Everything going out is allowed. SSH is closed: opening 22 is a pull request |
| `lume-admin` | The SSH key in `admin.auto.tfvars`, root's only key |

cloud-init installs k3s once, at the server's first boot (retrying the download, and stopping at the first
failure), from its install script at the version
pinned in `hetzner.tf`, as `server --disable traefik --disable servicelb`: no ingress controller, no
load balancer, and k3s's local-path storage on the server's own disk. Terraform ignores later changes
to the server's user data, image and SSH keys, so none of them replaces it; changing the pinned version
does not upgrade k3s either.

Terraform makes k3s's certificate authorities before the server exists, and cloud-init writes them
into `/var/lib/rancher/k3s/server/tls/`, where k3s takes them instead of generating its own: the server,
client and request-header CAs, etcd's peer and server CAs (which k3s requires even without etcd), all
ECDSA and valid 10 years, and the RSA key that signs service account tokens. Terraform refuses to
destroy any of them (`prevent_destroy`): the server never sees a new one, since its user data is ignored,
so a replaced CA would lock Terraform out. Terraform also signs an admin client certificate
(`O=system:masters`) with the client CA, valid 5 years and renewed by the first apply on `main` in its
last year, and the sensitive output `kubeconfig` holds it.

The CAs' keys are in the server's user data, which whoever holds `HCLOUD_TOKEN` can read, as they can the
state, and which Hetzner's metadata service, `169.254.169.254`, serves to the server for its whole life.
So pods can't reach it: before k3s starts, cloud-init enables `lume-metadata-block`, a systemd unit
that loads an nftables table of its own, `lume_metadata`, dropping forwarded traffic to that address at
every boot. The server itself, and a pod on the host network, still reach it.

To use `kubectl` yourself, with the state bucket's keys in your shell:
`terraform -chdir=terraform output -raw kubeconfig > ~/.kube/lume-hetzner`.

## The database

`lume-db` is Postgres 18, one instance in the cluster, run by CloudNativePG: the operator is the
application `cloudnative-pg`, from its upstream chart, and the database is the application `lume-db`,
a CloudNativePG `Cluster` from `charts/lume-db`, with its image's tag in
`environments/production/lume-db/values.yaml`, where Renovate proposes upgrades. Its data is on k3s's
local-path storage, on the server's own disk: if the server is lost, so is the data, until it comes back
from backups. It asks for 250m of CPU and 1 Gi, with 1 Gi as its memory limit, and `shared_buffers` is
256 MB. With one instance there is no PodDisruptionBudget (`enablePDB: false`), which would keep the
node from being drained.

At its first start, CloudNativePG creates the `lume` database, owned by `lume_owner`, with the name and
password in `lume-db-owner`; it keeps the role `lume_app`, which can log in, with those in
`lume-db-lume-app`. Terraform generates both passwords, and a change to either Secret reaches Postgres
(`cnpg.io/reload`). No superuser can log in (`enableSuperuserAccess: false`), and no Secret holds one.
Flyway, running as `lume_owner` when the API starts, creates the schemas and grants `lume_app` what
`lume-api`'s `patterns/tenancy.md` says; as the database's owner, `lume_owner` can create schemas
without a grant. The API reaches it at `lume-db-rw:5432`, over TLS with CloudNativePG's own certificate,
which it doesn't verify (`sslmode=require`).

### Backups

The Barman Cloud plugin archives every WAL file as Postgres finishes it, and takes a base backup every
night at 03:00 UTC (the `ScheduledBackup` `lume-db-nightly`, which also took one as soon as it was
created), into the R2 bucket `lume-db-backups`, in R2's EU jurisdiction, through the `ObjectStore`
`lume-db-backups` in `charts/lume-db`. The plugin deletes what is older than 7 days
(`retentionPolicy: "7d"`), keeping whatever a restore to any moment in those 7 days needs. The bucket
being in R2 also keeps the backups when the server, or the Hetzner account, is lost.

WAL is compressed with gzip; base backups aren't, because Barman's compressed base backups fail on
R2's multipart uploads (EnterpriseDB/barman#954). The plugin's sidecar computes S3 checksums only when
required (`AWS_REQUEST_CHECKSUM_CALCULATION` and `AWS_RESPONSE_CHECKSUM_VALIDATION`), as its docs say
for S3-compatible stores. Its keys are an account API token, `lume-db-backups`, that Terraform makes,
allowed only that bucket's objects, the same way as the files bucket's (see Files), with the region
`auto`. The plugin talks to the operator over TLS, with certificates cert-manager issues.

To restore, create a new `Cluster` that bootstraps from the backups (`bootstrap.recovery`, with
`lume-db-backups` as an external cluster through the plugin, `serverName: lume-db`), and point the API
at it. The new cluster has no WAL archiver until one is configured, and then under another `serverName`,
so its history never mixes with `lume-db`'s in the bucket.

## lume-api's configuration

Every setting, with its production value, is in `lume-api`'s `docs/configuration.md`. The chart
passes them as environment variables, from the sources below. `values.yaml`'s `config` names each one
as configuration.md does, and the chart turns the name into Spring's environment variable: upper
case, `.` to `_`, `-` dropped, so `lume.web.sign-in-url` is `LUME_WEB_SIGNINURL`. The Secrets hold
the variables already named that way, such as `LUME_ADMIN_APIKEYHASH`.

| From | Settings |
|---|---|
| `values.yaml` | `lume.email.sender`, `lume.email.from`, `lume.web.sign-in-url`, `lume.web.allowed-origin`, `lume.web.cookie-domain`, `lume.oauth.issuer`, `lume.oauth.connect-url`, `lume.files.bucket`, `lume.files.endpoint`, `lume.files.public-base-url`, `sentry.environment`, `management.opentelemetry.tracing.export.otlp.endpoint`, `spring.datasource.url` |
| Terraform's Secret | `spring.datasource.username`, `spring.datasource.password`, `spring.flyway.user`, `spring.flyway.password`, `lume.files.access-key-id`, `lume.files.secret-access-key`, `sentry.dsn` |
| `secrets.sops.yaml` | `lume.email.resend-api-key`, `lume.admin.api-key-hash` |

The chart's probes are the API's `/actuator/health/liveness` and `/actuator/health/readiness`, on the
management port, 8081, which its Service doesn't expose; the Service exposes only port 8080, which the
tunnel and lume-cellar reach.

The API trusts `CF-Connecting-IP` for the client's address (`lume-api`'s `limits.md`), so the chart's
`NetworkPolicy`, `lume-api`, lets only callers whose header can be trusted reach the API: port 8080
from the `cloudflared` namespace, whose requests carry Cloudflare's header, and from lume-cellar's pods,
which call without it; port 8081 only from the `monitoring` namespace, for Alloy's scrape. Anything
else reaches neither port, except what runs on the node itself: k3s enforces network policies with
kube-router, which always allows traffic from the pod's own node, so the kubelet's probes need no rule,
and a pod on the host's network (only Node Exporter today, which never calls the API) isn't stopped
either. The policy limits only what comes in; the API's own calls, to the database, R2, Resend, Sentry
and Alloy, are unaffected. A new caller of the API is a new rule there.

The pod asks for 250m of CPU and 768Mi, with 768Mi as its memory limit and the JVM's heap at 75% of
it; one replica, replaced without dropping to none. A new setting goes into this table, and its value
into `environments/production/`, in a `lume-infra` task the app's task depends on.

## lume-cellar's configuration

Every setting is in `lume-cellar`'s `docs/conventions.md` (Running). The chart passes them as
environment variables under the names it gives, from `values.yaml`'s `env` and from Terraform's Secret
`lume-cellar-terraform`:

| From | Settings |
|---|---|
| `values.yaml` | `LUME_API_URL`, the API's Service, `http://lume-api.lume.svc.cluster.local:8080`, so its calls never leave the cluster; `SITE_URL`, `https://cellar.lumeserve.com`; `SENTRY_ENVIRONMENT`, `production` |
| Terraform's Secret | `SENTRY_DSN`, lume-cellar's Sentry project's public DSN |

lume-cellar has no hand-made secret, so its application's only other source is the repo itself, for
`$values`; its image is pulled with `ghcr-pull`, the same pull secret as the API's. One replica,
replaced without dropping to none, in `lume`. Its startup, liveness and readiness probes read
`/health` on port 3000, so a pod whose health check keeps failing is restarted; its Service,
`lume-cellar`, exposes port 3000. It has no service account token, since it never calls Kubernetes.
It runs as uid and gid 1000, the image's owner, with a read-only root filesystem, except Next.js's
image cache, `/app/.next/cache`, an `emptyDir` that a restart empties. It asks for 50m of CPU and
256Mi, with 256Mi as its memory limit. It has no metrics (lume-cellar's conventions, Running); its
JSON log lines reach Loki as every pod's do (see Monitoring). A new setting goes into this table,
and its value into `environments/production/lume-cellar/`, in a `lume-infra` task the app's task
depends on.

Cloudflare keeps lume-cellar's resized photos, `/_next/image` on `cellar.lumeserve.com`, for up to 30
days, as its `minimumCacheTTL` says: the zone's cache rules, the ruleset `lume-cache` in the
`http_request_cache_settings` phase, make that path cacheable, since Cloudflare doesn't cache a path with
no file extension by default, and set its edge TTL to 30 days whatever the origin's `Cache-Control` says;
a 4xx or 5xx is never kept. A photo seldom asked for can leave Cloudflare's cache sooner, since Cloudflare
evicts by use. The cache key is Cloudflare's default, so each `url`, `w` and `q` in the query string is
its own entry. The rule doesn't set the browser's TTL: it is the origin's `Cache-Control`, with the zone's
Browser Cache TTL as its minimum. A new cache rule is a new rule there.

## The zone

`lumeserve.com`'s zone was made by hand (One-time steps); Terraform reads it and holds its settings and
records.

| Setting | Value |
|---|---|
| SSL | Full (strict): Cloudflare reaches an origin over TLS and checks its certificate. It applies to `lumeserve.com` and `console` (Pages) and `files` (R2); `api`, `cellar` and `argocd` come through the tunnel (see The tunnel) |
| Always Use HTTPS | On |
| Minimum TLS version | 1.2 |
| Browser Integrity Check | Off (see Floods and bots) |

Resend's records, for sending as `no-reply@lumeserve.com`: CNAMEs on `send` and `rsend`, and a DKIM
TXT on `resend._domainkey`, their values in `resend.auto.tfvars`; and a DMARC TXT on `_dmarc`,
`p=none`, which only reports. None is proxied. If Resend's records change, copy the new values into
`resend.auto.tfvars`.

lume receives mail through Cloudflare Email Routing, on for the zone. Terraform holds it as
`cloudflare_email_routing_dns`, imported since it was already on, so Terraform doesn't notice if it is
turned off. It has no name: Cloudflare takes a name as a subdomain, and refuses the apex's (code 2007);
with none, creating it turns Email Routing on for the apex, as Cloudflare's support answered in
cloudflare/terraform-provider-cloudflare#5890. Cloudflare adds and locks its own records (the MX records
and SPF TXT at the apex, and a DKIM TXT on a `_domainkey` name of its own), so they aren't written in
Terraform. One rule, `lume-privacidade`, forwards `privacidade@lumeserve.com`, lume's contact address in
the legal texts, to `ALERT_EMAIL`, the one destination address, which Cloudflare forwards to only once it
is verified (One-time steps). Changing `ALERT_EMAIL` replaces the destination with a new one, which
nothing reaches until its link is clicked too. There is no catch-all: mail to any other address bounces.
A new address is a new rule.

### Floods and bots

The zone's one rate limiting rule, `lume-flood`, in the ruleset `lume-rate-limits` in the
`http_ratelimit` phase, stops a flood from one address before it reaches the cluster, never ordinary
use: an address that makes more than 300 requests in 10 seconds gets a 429 for 10 seconds. It is
Cloudflare's half of the rate limits in `lume-backlog`'s Target architecture (doc-43); `lume-api`
limits each caller itself. Hosted agents call `/mcp` and `/oauth/token` from a few shared addresses,
so 300 in 10 seconds is well over what `lume-api` lets any one caller make (100 in 10 seconds for a
person).

The Free plan allows one rule, which can't match a host, so it matches every path in the zone: every
proxied host, `api`, `cellar` and `argocd` through the tunnel, `console` and the site (`lumeserve.com` and
`www`) on Pages, and `files` on R2. Ordinary use there never comes near it: a Cellar page and its photos
from `files`, or Console's and the site's static files, come to tens of requests a load; a buyer's whole
office behind one address would have to load a page every few seconds together to reach it. Cloudflare
counts each address in each of its data centres (`cf.colo.id`, which every rate limiting rule counts by).

Cloudflare's bot protections would challenge hosted agents, which run no browser, so they are off:
Browser Integrity Check (`cloudflare_zone_setting` `browser_check`), and, in
`cloudflare_bot_management`, Bot Fight Mode (`fight_mode` false), the blocking of AI crawlers
(`ai_bots_protection`), of AI assistants and agents (`ai_user`), of each personal AI agent (`ai_agents`:
Anthropic's, OpenAI's, Google's and the rest) and of content bots (`content_bots_protection`), all
`disabled`. The flood rule and `lume-api`'s own limits stand in for them.

## The tunnel

`api.lumeserve.com` reaches `lume-api`, `cellar.lumeserve.com` reaches `lume-cellar`, and
`argocd.lumeserve.com` reaches Argo CD's UI, behind Cloudflare Access (see Argo CD's UI), through a
Cloudflare Tunnel, `lume-tunnel`, so nothing in the cluster accepts a connection from the internet (the
firewall lets in only the Kubernetes API). Terraform holds the tunnel and its configuration, which
Cloudflare keeps (`config_src = "cloudflare"`): `api.lumeserve.com` goes to
`http://lume-api.lume.svc.cluster.local:8080`, `cellar.lumeserve.com` to
`http://lume-cellar.lume.svc.cluster.local:3000`, `argocd.lumeserve.com` to
`http://argocd-server.argocd.svc.cluster.local:80`, and any other hostname gets a 404. The `api`,
`cellar` and `argocd` records are proxied CNAMEs to `<tunnel id>.cfargotunnel.com`. A new public hostname is a new
rule there, before the 404, and a new record.

cloudflared, two replicas from `charts/cloudflared` with the image's tag pinned in
`environments/production/cloudflared/values.yaml`, connects out to Cloudflare with the tunnel's token,
from the Secret `cloudflared-token`; it doesn't update itself (`--no-autoupdate`). Each replica is ready
once it holds a connection to Cloudflare (`/ready` on its metrics port, 2000), and is restarted when it
loses it for 30 seconds; it asks for 20m of CPU and 64 Mi, with 128 Mi as its limit. Each replica holds
its own connections, and either one's can carry requests, so the API and lume-cellar keep answering
while one restarts. It has no service account token, since it never calls Kubernetes. Behind the
tunnel, Cloudflare still terminates TLS for `api`, `cellar` and `argocd`; the zone's Full (strict) setting
doesn't apply to them, since no origin certificate is involved.

## Argo CD's UI

`argocd.lumeserve.com` shows every application, with the revision it synced, its health, and why a sync
failed. There are two sign-ins:

1. Cloudflare Access, at the edge, lets in only `ARGOCD_EMAIL`, with a code Cloudflare emails to it. A
   sign-in lasts 24 hours. Nobody else reaches Argo CD; they get no code either, though the page always
   says one was sent.
2. Argo CD's own `admin` login. Dex is off, so there is no other.

Terraform holds the Access application and its policy, both `lume-argocd`, and the login method,
`lume-email-code`, the only one the application takes. The DNS record depends on the application, so the
hostname never resolves without Access in front of it.

From the UI you may refresh and sync, such as when a sync has used up its retries. Every application
still syncs from `main` and heals itself, so an edit made there is undone. A deletion isn't: deleting an
application there deletes what it runs too, and `lume-db` would come back empty, to be restored from its
backups (see Backups). The `argocd` CLI doesn't reach it from outside the cluster, since Access stands in
front.

## Files

One R2 bucket for files, `lume-files`, in Terraform, in R2's EU jurisdiction: public, read at
`files.lumeserve.com`, its custom domain in Cloudflare, with minimum TLS 1.2; its `r2.dev` address is
off. Apps upload to it through presigned URLs at R2's S3 address, allowed from Console's address,
`console.lumeserve.com`, by its CORS rule: `PUT`, with `Content-Type`. Its lifecycle rules delete what
is under `pending/` after a day, and abort multipart uploads after 7 days, the rule R2 gives every
bucket, kept since Terraform owns all of them. R2's S3 address,
`https://<account id>.eu.r2.cloudflarestorage.com`, is the Terraform output `r2_endpoint`, given to the
API as `lume.files.endpoint` and to Console's build as `UPLOAD_ORIGIN`.

The API's keys are an account API token, `lume-files`, that Terraform makes, allowed only to read and
write this bucket's objects: R2's access key id is the token's id, its secret the SHA-256 of the
token's value.

## Console

Cloudflare Pages builds and serves Console: the project `lume-console`, in Terraform, built from
`cantilevr/lume-console` through Cloudflare's GitHub app, with `main` as its production branch (doc-6,
Until staging exists). It runs `pnpm run build` on build image v3 and serves `dist`, at
`console.lumeserve.com`, its custom domain, with a proxied CNAME to the project's `pages.dev` address.
A branch or pull request gets a preview build at Cloudflare's own address.

| Build variable | Production | Preview |
|---|---|---|
| `NODE_VERSION` | `26` | `26` |
| `VITE_API_URL` | `https://api.lumeserve.com` | The same |
| `VITE_SENTRY_DSN` | The output `console_sentry_dsn` | Not set, so previews send nothing to Sentry |
| `VITE_SENTRY_ENVIRONMENT` | `production` | `preview` |
| `UPLOAD_ORIGIN` | The output `r2_endpoint` | The same |
| `FILES_ORIGIN` | `https://files.lumeserve.com` | The same |
| `pnpm_config__auth` | A secret, `{"https://npm.pkg.github.com":{"@cantilevr":{"authToken":"<the read:packages token>"}}}`, so pnpm installs `@cantilevr` packages: pnpm reads registry tokens from the environment, never from the repo's `.npmrc` | The same |

Sentry's release is the commit, which Pages gives every build as `CF_PAGES_COMMIT_SHA`.

## The site

Cloudflare Pages builds and serves lume-site the same way: the project `lume-site`, built from
`cantilevr/lume-site` with `main` as its production branch, running `pnpm run build` on build image v3
and serving `dist`, with its Pages Functions from `functions/`. It is served at `lumeserve.com`, its
custom domain, with a proxied CNAME at the zone's apex to the project's `pages.dev` address, which
Cloudflare flattens. A branch or pull request gets a preview build at Cloudflare's own address.

Its build variables are the same in production and preview: `NODE_VERSION`, `26`, and
`pnpm_config__auth`, the secret Console's build gets. The site has no Sentry.

`www.lumeserve.com` is a proxied CNAME to `lumeserve.com`, which nothing reaches: the zone's redirect
rules, the ruleset `lume-redirects` in the `http_request_dynamic_redirect` phase, answer it with a 301
to `https://lumeserve.com` with the same path and query string. A new redirect is a new rule there.

## Monitoring

Grafana Cloud's stack `vividcow650`, in its EU region, was made by hand (One-time steps); Terraform reads
it by its slug, and its name can't change on the free plan. Terraform makes the access policy
`lume-alloy`, which can only write metrics, logs and traces to that stack, and a token for it, and writes
into `grafana-cloud`, in `monitoring`, the stack's Prometheus remote write, Loki push and OTLP (`/otlp`) addresses,
each one's user, and the token. The provider takes CI's `GRAFANA_CLOUD_TOKEN` as
`GRAFANA_CLOUD_ACCESS_POLICY_TOKEN`.

The application `k8s-monitoring` installs Grafana's Kubernetes monitoring chart, at the version in
`apps/values.yaml`, with its values in `environments/production/k8s-monitoring/values.yaml`. It runs the
Alloy Operator, kube-state-metrics, Node Exporter, and one Alloy collector, `alloy`, a DaemonSet (so one
pod on the one node) asking for 100m of CPU and 256 Mi, with 512 Mi as its memory limit. It has clustering
on, which the chart requires for annotation discovery, though one pod never shares work. The operator,
kube-state-metrics and Node Exporter each have requests and a memory limit too. The chart's hooks that
hold the operator back until every Alloy is gone are off (`waitForAlloyRemoval`): Argo CD may not run
Helm's pre-delete hook, which would leave the operator stuck deleting. Alloy can't read Secrets or
ConfigMaps across the cluster, as the chart's default rules would let it: its rules leave them out, and
a Role in `monitoring`, `k8s-monitoring-alloy-grafana-cloud`, lets it read only `grafana-cloud`. The
collector:

| Collects | How | Sends to |
|---|---|---|
| The node's and the pods' metrics | The kubelet, cAdvisor, kube-state-metrics and Node Exporter, with the chart's default lists of metrics to keep, every minute | Prometheus |
| The API's and the database's metrics | Any pod annotated `k8s.grafana.com/scrape: "true"`, at the port and path its annotations name, with no token (the chart would send Alloy's service account token, which the API reads as a session and refuses): `lume-api` at 8081, `/actuator/prometheus`; `lume-db`, through CloudNativePG's `inheritedMetadata`, at its exporter's 9187 on the `postgres` container | Prometheus |
| Every pod's logs | Their files under `/var/log/pods`, new lines only | Loki |
| The node's logs | k3s's unit in the journal | Loki |
| The API's traces | OTLP over HTTP on port 4318 of the Service `k8s-monitoring-alloy`, which `lume-api`'s `values.yaml` points `management.opentelemetry.tracing.export.otlp.endpoint` at | The OTLP gateway |

A new app's metrics are scraped by annotating its pods the same way.

### Alerts

Terraform manages the stack's alerting through a second Grafana provider, `grafana.stack`, which uses a
stack service account, `lume-terraform` (Admin), and its token, both made with CI's cloud token. The same
provider manages synthetic monitoring, with the access token of `grafana_synthetic_monitoring_installation`,
which publishes its results through the access policy `lume-synthetic-monitoring`.

- **The uptime checks**, one per app in `uptime_checks`: `lume-api-health`,
  `GET https://api.lumeserve.com/health`, and `lume-cellar-health`,
  `GET https://cellar.lumeserve.com/health`, each every 4 minutes from Frankfurt (probe 22) and London
  (21), failing on anything but a 2xx over TLS. Grafana's checks page shows 22,320 runs a month each,
  44,640 together, of the free tier's 100,000; but its quota counted the API's check alone, every 2
  minutes, as 86,400 when it refused lume-cellar's, twice what that page showed for it. By the quota's
  count the two checks take about 86,400, so there is no room for a third.
- **Contact points**: `lume-email` emails `ALERT_EMAIL`; `lume-urgent` sends to Grafana IRM's
  integration `lume-urgent`, whose escalation chain `lume-urgent` notifies you with your important
  notification rule, a push from the IRM app.
- **The notification policy**: every alert is emailed; one labelled `level=urgent` also goes to
  `lume-urgent`.
- **The rules**, in the folder `lume-alerts`, evaluated every minute, in two groups, `lume-urgent` and
  `lume-email`, after their `level`. A rule with no data is OK. One whose query fails raises a
  `DatasourceError` with the rule's labels, so it goes where the rule would: an urgent rule's pages too.
- `grafana.stack` authenticates with `lume-terraform`'s token from Terraform's state: revoking or
  replacing that token outside Terraform breaks every plan until a targeted apply makes a new one.

| Rule | Level | Fires when | Reads |
|---|---|---|---|
| API unreachable | `urgent` | `lume-api-health`'s latest run fails from both places | `probe_success` |
| lume-cellar unreachable | `urgent` | `lume-cellar-health`'s latest run fails from both places | `probe_success` |
| API keeps restarting | `urgent` | `lume-api` restarts 3 times in 15 minutes | `kube_pod_container_status_restarts_total` |
| Node out of memory | `urgent` | Above 90% for 10 minutes | Node Exporter's memory |
| Node out of disk | `urgent` | The root filesystem above 90% | Node Exporter's filesystem |
| lume-cellar keeps restarting | `email` | `lume-cellar` restarts 3 times in 15 minutes | `kube_pod_container_status_restarts_total` |
| Errors rising | `email` | More than 1% of requests to `lume` answer 5xx, over 5 minutes, for 15 minutes | `http_server_requests_seconds_count` |
| An event can't be delivered | `email` | A listener has an event that failed 10 times | `lume_event_stuck` |
| A job failed | `email` | A job's run ends in an error, in the last 10 minutes | `lume_job_run_seconds_count{outcome="failed"}` |
| A job stopped running | `email` | A job's newest success, across pods, is older than twice its interval | `lume_job_last_success_seconds`, `lume_job_interval_seconds` |
| Database getting full | `email` | The root filesystem, which holds the database's volume (k3s's local-path), above 80% | Node Exporter's filesystem |
| Database busy | `email` | Postgres uses more than 80% of the node's CPUs for 30 minutes | cAdvisor's `container_cpu_usage_seconds_total` |
| A free tier running out | `email` | Metrics series, logs or traces pass 80% of the free tier, from the latest figures of the last 7 days | `grafanacloud_org_*` in `grafanacloud-usage` |
| Telemetry stopped | `email` | No node metrics for 10 minutes, so Alloy may have stopped | `node_memory_MemTotal_bytes` |

An unreachable rule counts the probes whose latest run failed and fires at two, so one probe failing while
the other has stopped reporting doesn't page.
Synthetic monitoring is left out of "A free tier running out": its use is fixed, at about 86% by its
quota's count.
"A job failed" also counts a job's first failure since the API started, whose series is new.

## Sentry

The organisation `cantilevr`, in Sentry's EU region (`de.sentry.io`), on the free Developer plan, was
made by hand (One-time steps), with its team `cantilevr`; Terraform reads neither and holds the
projects and their keys. Each project's team is `cantilevr`, since CI's token can't create a team.

| Project | Platform | Its DSN reaches |
|---|---|---|
| `lume-api` | `java-spring-boot` | `SENTRY_DSN` in `lume-api-terraform` |
| `lume-console` | `javascript-react` | The output `console_sentry_dsn`, for Console's build |
| `lume-cellar` | `javascript-nextjs` | `SENTRY_DSN` in `lume-cellar-terraform` |

Each project has one key, Terraform's, and no default key. The keys have no rate limit, since the
Developer plan has none, so a looping bug can use up the month's 5,000 errors. Each project's alert, `A
new error in <project>`, emails its members when its error monitor sees a new issue (`first_seen_event`).
Those of `lume-api` and Console are Sentry's default alerts, imported into Terraform; Sentry's own
default triggers only on high-priority issues. `lume-cellar`'s is made by Terraform, and its project is
made without Sentry's default alert (`default_rules = false`), so a new error sends one email.
`lume-cellar`'s project keeps no IP address (`scrub_ip_addresses`), as its conventions ask.

# lume-infra

lume's infrastructure: Terraform for the Hetzner Cloud, Cloudflare (DNS, Pages, R2), Grafana Cloud and
Sentry resources, a Helm chart per app, and the versions and configuration Argo CD deploys. What runs
where is in `lume-backlog` (the System overview); this repo holds the infrastructure's code and its own
docs, under `docs/`.

## Setup

After cloning, run `git config core.hooksPath .githooks` once, so commitlint checks every commit
message. The `commit-msg` hook runs it through `npx`, so it needs Node.

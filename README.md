# lume-infra

lume's infrastructure: Terraform for the Hetzner Cloud, Cloudflare (DNS, Pages, R2), Grafana Cloud and
Sentry resources, a Helm chart per app, and the versions and configuration Argo CD deploys. What runs
where is in `lume-backlog` (the System overview); this repo holds the infrastructure's code and its own
docs, under `docs/`.

## Setup

After cloning, run `git config core.hooksPath .githooks` once, so every commit is checked:

- `pre-commit` checks Terraform's format, the charts and the secrets (see
  [Conventions](docs/conventions.md)). It needs `terraform`, `helm`, `yq` and the network, since it
  fetches the upstream charts.
- `commit-msg` runs commitlint on the message through `npx`, so it needs Node.

To reach Terraform's state from your machine, copy `.env.example` to `.env`, which git ignores, and fill
it in (see [Terraform's state](docs/README.md#terraforms-state)).

# Conventions

The tools, the rules CI enforces, and how a task here is checked. What every lume repo follows is in
`lume-backlog`'s Engineering conventions.

| Piece | Choice |
|---|---|
| Terraform | The current 1.x release, with the providers' versions pinned in `.terraform.lock.hcl` |
| Providers | Hetzner Cloud, Cloudflare, Grafana, Sentry, Kubernetes, random, tls |
| Charts | Helm 4: CI pins the version the deployed Argo CD ships (`HELM_VERSION` in Argo CD's `hack/tool-versions.sh`), and an Argo CD upgrade that changes it moves the pin too, by hand: Renovate leaves it alone |
| Secrets | SOPS with age; Argo CD decrypts with ksops |
| Deploys | Argo CD, app of apps |

## Rules

| Rule | Enforced by |
|---|---|
| Terraform is formatted | `terraform fmt -check` |
| Terraform is valid | `terraform validate` |
| Every chart renders and lints | `helm lint`, and `helm template` with production's values |
| A hand-made secret is committed only encrypted | `scripts/check-sops.sh`: every document of every `secrets.sops.yaml` holds SOPS metadata and no plain values |
| A resource's name starts with `lume-` | Review |
| Every resource is in Terraform or a chart; nothing is created in a console by hand, except the one-time steps in the README | Review |
| A comment says only what the code does not: a non-obvious constraint, a measured reason for an unusual choice, a pointer to the doc that explains it, or a script's usage. No narrating, no restating the line below, no doc block added for its own sake, no section banners; long reasoning goes in `docs/` and the comment points to it | Review |

## Before a commit

`.githooks/pre-commit` runs `terraform fmt -check`, `scripts/check-charts.sh` and
`scripts/check-sops.sh`, as CI does, on the whole repo as the commit would hold it: what is staged, not
the working tree. It refuses a commit that fails, and never changes or stages a file.
`terraform validate` stays in CI, since it needs `terraform init`.

## CI

- A pull request runs the rules above, commitlint on its commits and title, and `terraform plan`
  against production's state, posted as a comment.
- The `charts` workflow runs `scripts/check-charts.sh`: it lints and renders `apps/`, renders each
  upstream chart with its production values, and lints and renders each chart in `charts/` with its
  production values.
- Only a push to `main` runs `terraform apply`, whoever pushed it: your fast-forward of the integration
  branch, landing, or a pull request into `main` (see the README).
- Task status is reported to `lume-backlog` as in the other repos.

## Checking a task

Most of what a task here builds can't be tested in CI. Each acceptance criterion is shown by what CI
renders (the plan, `helm template`), and the pull request describes the check to run in production once
the integration branch reaches `main`: the command, and what it should show. A check that needs the API
stopped scales it to zero through a pull request, then back.

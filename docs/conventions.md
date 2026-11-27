# Conventions

The tools, the rules CI enforces, and how a task here is checked. What every lume repo follows is in
`lume-backlog`'s Engineering conventions.

| Piece | Choice |
|---|---|
| Terraform | The current 1.x release, with the providers' versions pinned in `.terraform.lock.hcl` |
| Providers | DigitalOcean, Cloudflare, Grafana, Sentry, Kubernetes, random |
| Charts | Helm 3 |
| Secrets | SOPS with age; Argo CD decrypts with ksops |
| Deploys | Argo CD, app of apps |

## Rules

| Rule | Enforced by |
|---|---|
| Terraform is formatted | `terraform fmt -check` |
| Terraform is valid | `terraform validate` |
| Every chart renders and lints | `helm lint`, and `helm template` with production's values |
| A hand-made secret is committed only encrypted | A CI check that every `secrets.sops.yaml` holds SOPS metadata and no plain values |
| A resource's name starts with `lume-` | Review |
| Every resource is in Terraform or a chart; nothing is created in a console by hand, except the one-time steps in the README | Review |

## CI

- A pull request runs the rules above, commitlint on its commits and title, and `terraform plan`,
  posted as a comment.
- Every push to `main` or to an integration branch runs `terraform apply` on that branch, whoever
  pushed it: a merged pull request, `lume-bot`'s version commits, or landing (see the README). An
  integration branch is any branch a task's pull request targets other than `main`.
- Task status is reported to `lume-backlog` as in the other repos.

## Checking a task

Most of what a task here builds can't be tested in CI. Each acceptance criterion is checked against
production, which stands in for staging (doc-6), and the pull request describes the check: the command
run and what it showed. A check that needs the API stopped scales it to zero through a pull request,
then back.

# lume-infra

The infrastructure's own docs are under `docs/`; read `docs/README.md` first. Everything else (the
task, what runs where, the roadmap) is in `lume-backlog`, read through the `cantilevr` skills.

- Infrastructure is written from `docs/`: read the docs for what you're changing before changing it.
- A change to what a doc describes updates that doc in the same commit. If a doc and the code
  disagree, ask which is right; never pick one silently.
- A choice the docs don't settle is asked, never decided.
- Never run `terraform apply`, `kubectl apply` or anything that changes a provider or the cluster;
  CI applies on merge. Reading (`plan`, `get`, `describe`) is fine.
- Never print, commit or log a secret's value.

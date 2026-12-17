# plain-muffin

Astro site on Cloudflare Workers ([plain-muffin.btsolutions.workers.dev](https://plain-muffin.btsolutions.workers.dev)) calling a FastAPI service on k3s ([plain-muffin-api.o1.btsolutions.co](https://plain-muffin-api.o1.btsolutions.co/api/hello)).

```
frontend/          Astro (npm); wrangler deploys dist/
backend/           FastAPI (uv)
charts/            Helm chart for backend
infra/bootstrap/   Terraform: R2 bucket for state (local state)
infra/cloudflare/  Terraform: Worker + optional custom domain (state in R2)
infra/k8s/         namespace + namespaced CI ServiceAccount
```

## Dev

```bash
(cd frontend && npm install && npm run dev)   # PUBLIC_API_BASE_URL overrides the API URL
(cd backend && uv sync && uv run pytest && uv run uvicorn app.main:app --reload)
```

## Deploy

Push to `main` runs `.github/workflows/deploy.yml`: backend image → k3s via Helm, frontend → `wrangler deploy`. Terraform runs only by hand or via the manual `terraform.yml`.

Manual:

```bash
# Cloudflare (Terraform reads CLOUDFLARE_API_TOKEN or CLOUDFLARE_EMAIL + CLOUDFLARE_API_KEY)
(cd infra/bootstrap && terraform init && terraform apply)
(cd infra/cloudflare && source ~/.config/plain-muffin/r2-tfstate.env \
  && terraform init -backend-config=backend.hcl && terraform apply)
(cd frontend && npm run deploy)

# k3s (admin kubeconfig)
kubectl apply -f infra/k8s/namespace.yaml -f infra/k8s/ci-rbac.yaml
helm upgrade --install plain-muffin-api charts/plain-muffin-api -n plain-muffin \
  --rollback-on-failure --wait=watcher --set image.tag=<tag>
```

## Notes

- **Ownership:** Terraform owns the Worker and custom domain, and Wrangler owns the code, assets, `workers_dev` and observability (`ignore_changes`).
- **Images:** CI pushes over Tailscale to the cluster's private registry, which k3s pulls as `localhost:5000`. Images are arm64.
- **Public host:** the API host is routed to the cluster's ingress by a reverse proxy that terminates TLS.
- **CORS:** the backend accepts `localhost:4321` and `*.workers.dev` previews. Add a custom domain via `SITE_ORIGIN` / `cors.extraOrigins`.
- **R2 credentials:** stored in `~/.config/plain-muffin/r2-tfstate.env`. That key is limited to the state bucket.
- **Registry cleanup:** manual (delete old tags, then run registry garbage collection).

## CI setup

- **Tailscale:**
  - Tag `tag:ci`.
  - An OIDC trust credential (GitHub issuer, `auth_keys` scope, that tag), subject `repo:<owner>@<owner-id>/<repo>@<repo-id>:environment:production`.
  - An access rule allowing `tag:ci` to reach the cluster host's registry and k8s API ports.
- **Secrets:**
  - `TS_OAUTH_CLIENT_ID`, `TS_AUDIENCE` (the credential's client ID and audience)
  - `KUBE_CONFIG` (`infra/k8s/ci-kubeconfig.sh | gh secret set KUBE_CONFIG`)
  - `CLOUDFLARE_API_TOKEN` (Workers Scripts: Edit, Account Settings: Read), `CLOUDFLARE_ACCOUNT_ID`
  - `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`
- **Optional vars:** `PUBLIC_API_BASE_URL`, `SITE_ORIGIN`, `CUSTOM_DOMAIN`, `ZONE_ID`.

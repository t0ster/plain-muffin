# plain-muffin

- **Web**: static [Astro](https://astro.build) site (`frontend/`) on Cloudflare **Workers static assets**. Terraform (`infra/cloudflare/`) owns the Worker and its custom domain; Wrangler uploads the site.
- **API**: [FastAPI](https://fastapi.tiangolo.com) (`backend/`) on the oracle-1 k3d cluster, packaged as a Helm chart (`charts/plain-muffin-api/`) and served at `https://plain-muffin-api.o1.btsolutions.co`. The site calls it from the browser.
- **CI/CD**: GitHub Actions (`.github/workflows/`). A push to `main` deploys both.

**Live** (provisioned 2026-12-18): site https://plain-muffin.btsolutions.workers.dev, API https://plain-muffin-api.o1.btsolutions.co. Cloudflare account `b87ab7dfb1c613c8250a09d4b785b6d4`, Terraform state in R2 bucket `plain-muffin-tfstate`.

```
browser ─▶ Cloudflare Worker (dist/)          ─ static HTML/JS
        └▶ Coolify Traefik :443 (Let's Encrypt) ─▶ k3d Traefik ─▶ Ingress ─▶ plain-muffin-api pods
```

## Layout

```
frontend/                 Astro site (npm; wrangler.jsonc deploys dist/)
backend/                  FastAPI service (uv) + Dockerfile
charts/plain-muffin-api/  Helm chart for the API
infra/bootstrap/          Terraform: R2 bucket for remote state (local state)
infra/cloudflare/         Terraform: Worker + optional custom domain (state in R2)
infra/k8s/                Cluster prerequisites: namespace + CI ServiceAccount (kubectl apply once)
.github/workflows/        ci.yml, deploy.yml, terraform.yml
```

## Local development

Requires Node >= 22.23.4 + npm, [uv](https://docs.astral.sh/uv/), Terraform >= 1.10 (`brew install hashicorp/tap/terraform`; core Homebrew stops at 1.5.7), Helm 4.

```bash
cd frontend
npm install
npm run dev          # http://localhost:4321
npm run build        # -> dist/
npm run preview
```

The API base URL is inlined at build time from `PUBLIC_API_BASE_URL` (default `https://plain-muffin-api.o1.btsolutions.co`; see `frontend/.env.example` and `frontend/astro.config.mjs`).

```bash
cd backend
uv sync
uv run pytest
uv run uvicorn app.main:app --reload    # http://localhost:8000/api/hello
PUBLIC_API_BASE_URL=http://localhost:8000 npm run dev   # in frontend/, site -> local API
```

API env: `CORS_ALLOW_ORIGINS` (comma-separated) and `CORS_ALLOW_ORIGIN_REGEX`; `APP_VERSION` is set by the chart to the image tag.

## Cloudflare (web)

Terraform owns the **Worker** (`cloudflare_worker`) and the optional **custom domain** (`cloudflare_workers_custom_domain`, which also creates the DNS record and certificate). Wrangler (`frontend/wrangler.jsonc`) uploads versions: the code plus the `frontend/dist/` assets, along with `workers_dev` and observability. Wrangler-owned settings are listed in `lifecycle.ignore_changes`, because the provider defaults them to disabled and would undo every deploy. After a `wrangler deploy`, `terraform plan` shows no changes.

Locally, the Terraform provider and Wrangler also accept the Global API Key (`CLOUDFLARE_EMAIL` + `CLOUDFLARE_API_KEY`); that is how this was provisioned. For CI, use a scoped token:

1. API token (Dashboard → My Profile → API Tokens → Custom token):
   - Account → **Workers Scripts: Edit**. The API docs list only this, custom domains included.
   - With `custom_domain`, also Zone → **Workers Routes: Edit** + **DNS: Edit** on that zone. This is a precaution, because attaching a domain writes a DNS record.
2. **State bucket** (`infra/bootstrap/`, its own state stays local and gitignored). The token also needs Account → **Workers R2 Storage: Edit**.

```bash
export CLOUDFLARE_API_TOKEN=...                 # never commit
cd infra/bootstrap
cp terraform.tfvars.example terraform.tfvars    # account_id
terraform init && terraform apply               # creates R2 bucket plain-muffin-tfstate
```

If the local bootstrap state is lost: `terraform import cloudflare_r2_bucket.tfstate '<account_id>/plain-muffin-tfstate/default'`.

3. **R2 credentials** for the state backend: Dashboard → R2 → Manage API tokens → create a token with **Object Read & Write** scoped to `plain-muffin-tfstate`. Keep the Access Key ID and Secret Access Key. These aren't managed in Terraform, because creating them would need a token that can edit API tokens.
   - **Done:** a token with Bucket Item Read + Write on `plain-muffin-tfstate` only was created via the API (`/user/tokens`; access key ID = token ID, secret = SHA-256 of the token value). It is stored outside the repo in `~/.config/plain-muffin/r2-tfstate.env` (mode 600): `source` it before running `terraform` in `infra/cloudflare/`, and use the same values for the `R2_*` GitHub secrets.

4. **Main infra** (`infra/cloudflare/`, state in R2 via the `s3` backend, [Cloudflare guide](https://developers.cloudflare.com/terraform/advanced-topics/remote-backend/)):

```bash
cd infra/cloudflare
cp backend.hcl.example backend.hcl              # bucket + https://<account_id>.r2.cloudflarestorage.com
cp terraform.tfvars.example terraform.tfvars    # account_id (+ custom_domain, zone_id)
export AWS_ACCESS_KEY_ID=<r2 access key id> AWS_SECRET_ACCESS_KEY=<r2 secret>
terraform init -backend-config=backend.hcl      # add -migrate-state if a local terraform.tfstate already exists
terraform plan && terraform apply
cd ../../frontend && CLOUDFLARE_ACCOUNT_ID=... npm run deploy   # astro build && wrangler deploy
```

**State locking:** `use_lockfile = true` uses Terraform's S3-native lock file, which needs Terraform >= 1.10 and atomic conditional `PutObject` (`If-None-Match`). [R2's S3 compatibility docs](https://developers.cloudflare.com/r2/api/s3/api/) list that as supported. Verified on 2026-12-18: plan/apply acquired and released the lock in R2. Concurrent runs have not been tested. The manual workflow also runs one at a time (`concurrency`).

Run `terraform apply` before the first `wrangler deploy`. If Wrangler creates the Worker first, `terraform import cloudflare_worker.site '<account_id>/<worker_id>'` brings it under Terraform (the Worker ID is shown in the dashboard and returned by the Workers API).

If you set `custom_domain`, also allow `https://<custom_domain>` in the API's CORS (`SITE_ORIGIN` repo variable, or `--set cors.extraOrigins={https://...}`). The `custom_domain_url` output prints it.

**Terraform in CI** never runs on push. `ci.yml` only runs `fmt`/`validate` (both roots), and `plan`/`apply` go through the manual `terraform.yml` workflow (see CI/CD).

## Kubernetes (API)

Cluster: k3d `dev` on oracle-1 (arm64). The API is reachable only over Tailscale at `https://100.71.37.20:6550` / `oracle-1.churra-banjo.ts.net:6550`, with the admin kubeconfig at `~/.kube/oracle-k3d-dev.yaml`.

**One-time bootstrap** (done 2026-12-18, with the admin kubeconfig):

```bash
export KUBECONFIG=~/.kube/oracle-k3d-dev.yaml
kubectl apply -f infra/k8s/namespace.yaml -f infra/k8s/ci-rbac.yaml
```

- `ci-deployer` is a ServiceAccount with a **namespaced** Role (no ClusterRole). It can manage deployments, services, configmaps and ingresses in `plain-muffin`.
- Helm stores releases as Secrets, so **CI can read and write every Secret in `plain-muffin`**. Keep unrelated secrets out of this namespace.

**Public host.** Coolify's Traefik owns 80/443 and terminates TLS. `/data/coolify/proxy/dynamic/k8s.yaml` on oracle-1 lists `plain-muffin-api.o1.btsolutions.co` in both the `k8s` and `k8s-http` router rules (added 2026-12-18; backup in `/data/coolify/proxy/k8s.yaml.bak-*`). The chart's Ingress has no `tls:` block.

**Images.** There is one registry with two names; keep both:

- CI pushes to `100.71.37.20:5000/plain-muffin-api:<git sha>` (plain HTTP, tailnet only).
- The chart pulls `localhost:5000/plain-muffin-api:<tag>`, because k3d mirrors `localhost:5000` to the `local-registry` container. Images must be `linux/arm64`.

**Manual deploy** (Helm 4: `--rollback-on-failure` replaced `--atomic`):

```bash
helm upgrade --install plain-muffin-api charts/plain-muffin-api \
  --namespace plain-muffin --create-namespace \
  --rollback-on-failure --wait=watcher --timeout 5m \
  --set image.tag=<tag>
```

Chart values (`values.yaml`, defaults for oracle-1): `image.repository`/`image.tag`, `replicaCount`, `ingress.host`, `cors.allowOrigins`, `cors.extraOrigins`, `cors.allowOriginRegex`, `resources`.

**Registry disk.** Every push to `main` adds a `<sha>` tag (about 55 MB, mostly shared layers), and oracle-1 has about 23 GB free. Cleanup is manual for now: keep the last N tags, delete the rest, then garbage-collect. Deletes are enabled in `/data/registry/compose.yaml`.

```bash
ssh ubuntu@oracle-1 bash -s <<'EOF'
R=http://127.0.0.1:5000; IMG=plain-muffin-api
for tag in <old tags>; do
  d=$(curl -sI -H 'Accept: application/vnd.docker.distribution.manifest.v2+json' $R/v2/$IMG/manifests/$tag | awk -F': ' 'tolower($1)=="docker-content-digest"{print $2}' | tr -d '\r')
  curl -s -X DELETE $R/v2/$IMG/manifests/$d
done
cd /data/registry && docker compose exec registry registry garbage-collect --delete-untagged /etc/docker/registry/config.yml
EOF
```

Deleting by digest removes every tag that points to it, `latest` included if it's the same image, so never delete the digest of the running tag.

## CI/CD (GitHub Actions)

- `ci.yml` runs on PRs and pushes to `main`: Astro build, API pytest, `helm lint`/`template`, `terraform fmt`/`validate`.
- `deploy.yml` runs on pushes to `main` (and manually), one at a time per ref (`concurrency`, never cancelled midway):
  - **backend**: runs on `ubuntu-24.04-arm` (native arm64). It joins the tailnet with `tailscale/github-action` as an ephemeral, pre-approved `tag:ci` node, removed after the run. It pushes the image over HTTP to `100.71.37.20:5000`, then runs `helm upgrade --install --rollback-on-failure` with `image.tag=$GITHUB_SHA`, using the namespaced `ci-deployer` kubeconfig.
  - **frontend**: `npm ci`, `astro build`, `wrangler deploy` (in `frontend/`).
- `terraform.yml` is manual only (`workflow_dispatch`, choose `plan` or `apply`) and never runs twice at once. It runs `infra/cloudflare/` against the R2 backend and builds `backend.hcl` from `CLOUDFLARE_ACCOUNT_ID` + `TF_STATE_BUCKET` (default `plain-muffin-tfstate`). It never touches `infra/bootstrap/`.

`ubuntu-24.04-arm` works in private repos as of January 2026 ([GitHub changelog](https://github.blog/changelog/2026-01-29-arm64-standard-runners-are-now-available-in-private-repositories)). In private repos it uses the plan's included minutes, and minutes past that are billed. I haven't checked the per-minute arm64 rate; see GitHub's Actions pricing page. In public repos it is free.

### Setup checklist

1. Create the GitHub repo and push.
2. Tailscale (admin console):
   - Create tag `tag:ci`, owned by you or `autogroup:admin`.
   - Create an OAuth client with the **auth_keys** (write) scope and tag `tag:ci`.
   - Add a grant/ACL allowing `tag:ci` → `100.71.37.20` on ports `5000` (registry) and `6550` (k8s API).
3. Repo secrets:

| Secret | Value |
| --- | --- |
| `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET` | Tailscale OAuth client |
| `KUBE_CONFIG` | `KUBECONFIG=~/.kube/oracle-k3d-dev.yaml infra/k8s/ci-kubeconfig.sh \| gh secret set KUBE_CONFIG` (printed to stdout only; never write it to a file in the repo) |
| `CLOUDFLARE_API_TOKEN` | Token from the Cloudflare section |
| `CLOUDFLARE_ACCOUNT_ID` | Cloudflare account ID |
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | R2 API token for the state bucket (used by `terraform.yml` as `AWS_*`) |

4. Optional repo variables: `PUBLIC_API_BASE_URL` (the API URL baked into the site), `SITE_ORIGIN` (the custom-domain origin for API CORS), `TF_STATE_BUCKET`, `CUSTOM_DOMAIN` + `ZONE_ID` (for `terraform.yml`).
5. Run the bootstrap, create the R2 token, then `terraform apply` `infra/cloudflare/` (locally or via `terraform.yml`) before the first push to `main`.

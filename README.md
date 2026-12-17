# plain-muffin

- **Web**: static [Astro](https://astro.build) site on Cloudflare **Workers static assets**. Terraform (`infra/`) owns the Worker and its custom domain; Wrangler uploads the site.
- **API**: [FastAPI](https://fastapi.tiangolo.com) (`api/`) on the oracle-1 k3d cluster, packaged as a Helm chart (`deploy/helm/plain-muffin-api/`) and served at `https://plain-muffin-api.o1.btsolutions.co`. The site calls it from the browser.
- **CI/CD**: GitHub Actions (`.github/workflows/`). A push to `main` deploys both.

```
browser ─▶ Cloudflare Worker (dist/)          ─ static HTML/JS
        └▶ Coolify Traefik :443 (Let's Encrypt) ─▶ k3d Traefik ─▶ Ingress ─▶ plain-muffin-api pods
```

## Local development

Requires Node >= 22.23.4 + npm, [uv](https://docs.astral.sh/uv/), Terraform >= 1.5, Helm 4.

```bash
npm install
npm run dev          # http://localhost:4321
npm run build        # -> dist/
npm run preview
```

The API base URL is inlined at build time from `PUBLIC_API_BASE_URL` (default `https://plain-muffin-api.o1.btsolutions.co`; see `.env.example` and `astro.config.mjs`).

```bash
cd api
uv sync
uv run pytest
uv run uvicorn app.main:app --reload    # http://localhost:8000/api/hello
PUBLIC_API_BASE_URL=http://localhost:8000 npm run dev   # from the repo root, site -> local API
```

API env: `CORS_ALLOW_ORIGINS` (comma-separated) and `CORS_ALLOW_ORIGIN_REGEX`; `APP_VERSION` is set by the chart to the image tag.

## Cloudflare (web)

Terraform owns the **Worker** (`cloudflare_worker`) and the optional **custom domain** (`cloudflare_workers_custom_domain`, which also creates the DNS record and certificate). Wrangler (`wrangler.jsonc`) uploads versions: the code plus the `dist/` assets, along with `workers_dev` and observability. Settings Terraform leaves unset are optional/computed, so the two tools don't drift.

1. API token (Dashboard → My Profile → API Tokens → Custom token):
   - Account → **Workers Scripts: Edit**. The API docs list only this, custom domains included.
   - With `custom_domain`, also Zone → **Workers Routes: Edit** + **DNS: Edit** on that zone. This is a precaution, because attaching a domain writes a DNS record.
2. Provision once, then deploy:

```bash
export CLOUDFLARE_API_TOKEN=...                 # never commit
cd infra
cp terraform.tfvars.example terraform.tfvars    # account_id (+ custom_domain, zone_id)
terraform init && terraform plan && terraform apply
cd .. && CLOUDFLARE_ACCOUNT_ID=... npm run deploy   # astro build && wrangler deploy
```

Run `terraform apply` before the first `wrangler deploy`. If Wrangler creates the Worker first, `terraform import cloudflare_worker.site <account_id>/<worker_name>` brings it under Terraform.

If you set `custom_domain`, also allow `https://<custom_domain>` in the API's CORS (`SITE_ORIGIN` repo variable, or `--set cors.extraOrigins={https://...}`). The `custom_domain_url` output prints it.

**Terraform state** is local (`infra/terraform.tfstate`, gitignored) and **no remote backend is configured yet**. The likely choice is Cloudflare R2 via the `s3` backend. Until a backend exists, Terraform stays out of CI: CI only runs `fmt`/`validate`, and `plan`/`apply` are run by hand.

## Kubernetes (API)

Cluster: k3d `dev` on oracle-1 (arm64). The API is reachable only over Tailscale at `https://100.71.37.20:6550` / `oracle-1.churra-banjo.ts.net:6550`, with the admin kubeconfig at `~/.kube/oracle-k3d-dev.yaml`.

**One-time bootstrap** (done 2026-12-18, with the admin kubeconfig):

```bash
export KUBECONFIG=~/.kube/oracle-k3d-dev.yaml
kubectl apply -f deploy/k8s-bootstrap/namespace.yaml -f deploy/k8s-bootstrap/ci-rbac.yaml
```

- `ci-deployer` is a ServiceAccount with a **namespaced** Role (no ClusterRole). It can manage deployments, services, configmaps and ingresses in `plain-muffin`.
- Helm stores releases as Secrets, so **CI can read and write every Secret in `plain-muffin`**. Keep unrelated secrets out of this namespace.

**Public host.** Coolify's Traefik owns 80/443 and terminates TLS. `/data/coolify/proxy/dynamic/k8s.yaml` on oracle-1 lists `plain-muffin-api.o1.btsolutions.co` in both the `k8s` and `k8s-http` router rules (added 2026-12-18; backup in `/data/coolify/proxy/k8s.yaml.bak-*`). The chart's Ingress has no `tls:` block.

**Images.** There is one registry with two names; keep both:

- CI pushes to `100.71.37.20:5000/plain-muffin-api:<git sha>` (plain HTTP, tailnet only).
- The chart pulls `localhost:5000/plain-muffin-api:<tag>`, because k3d mirrors `localhost:5000` to the `local-registry` container. Images must be `linux/arm64`.

**Manual deploy** (Helm 4: `--rollback-on-failure` replaced `--atomic`):

```bash
helm upgrade --install plain-muffin-api deploy/helm/plain-muffin-api \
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
  - **api**: runs on `ubuntu-24.04-arm` (native arm64). It joins the tailnet with `tailscale/github-action` as an ephemeral, pre-approved `tag:ci` node, removed after the run. It pushes the image over HTTP to `100.71.37.20:5000`, then runs `helm upgrade --install --rollback-on-failure` with `image.tag=$GITHUB_SHA`, using the namespaced `ci-deployer` kubeconfig.
  - **web**: `npm ci`, `astro build`, `wrangler deploy`.
- Terraform is never applied by CI.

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
| `KUBE_CONFIG` | `KUBECONFIG=~/.kube/oracle-k3d-dev.yaml deploy/k8s-bootstrap/ci-kubeconfig.sh \| gh secret set KUBE_CONFIG` (printed to stdout only; never write it to a file in the repo) |
| `CLOUDFLARE_API_TOKEN` | Token from the Cloudflare section |
| `CLOUDFLARE_ACCOUNT_ID` | Cloudflare account ID |

4. Optional repo variables: `PUBLIC_API_BASE_URL` (the API URL baked into the site), `SITE_ORIGIN` (the custom-domain origin for API CORS).
5. Run `terraform apply` once (see the Cloudflare section) before the first push to `main`.

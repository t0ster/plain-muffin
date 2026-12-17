# plain-muffin

Static [Astro](https://astro.build) site served from Cloudflare **Workers static assets**, provisioned with Terraform (`infra/`).

- App: `src/` → `npm run build` → `dist/` (static HTML, no adapter needed).
- Hosting: one assets-only Worker (`cloudflare_workers_script` with `assets.directory = ../dist`), optional `workers.dev` URL, optional custom domain.
- Terraform uploads the assets, so `terraform apply` **is** the deploy. No Wrangler needed.

## Requirements

Node >= 22.23.4 (see `package.json` engines), npm, Terraform >= 1.5.

## App

```bash
npm install
npm run dev        # http://localhost:4321
npm run build      # -> dist/
npm run preview    # serve dist/ locally
```

## Infra (`infra/`)

1. Create a Cloudflare API token (Dashboard → My Profile → API Tokens → Custom token) with:
   - Account → **Workers Scripts: Edit** (the API docs list only this, including for custom domains)
   - With `custom_domain`, also add Zone → **Workers Routes: Edit** + **DNS: Edit** for that zone. Attaching the domain writes a DNS record, so these are a safe superset.
2. Configure:

```bash
export CLOUDFLARE_API_TOKEN=...          # never commit this
cd infra
cp terraform.tfvars.example terraform.tfvars   # set account_id (+ custom_domain, zone_id)
```

3. Provision / deploy:

```bash
npm run build                 # from repo root; Terraform uploads dist/
cd infra
terraform init
terraform plan
terraform apply
```

| Variable | Default | Notes |
| --- | --- | --- |
| `account_id` | (required) | Cloudflare account ID |
| `worker_name` | `plain-muffin` | Worker name / `workers.dev` subdomain |
| `assets_dir` | `../dist` | Astro build output |
| `compatibility_date` | `2026-12-01` | Workers runtime date |
| `workers_dev_enabled` | `true` | Serve on `<worker_name>.<account>.workers.dev` |
| `custom_domain` | `null` | e.g. `www.example.com`; Cloudflare creates the DNS record and certificate |
| `zone_id` | `null` | Required with `custom_domain` |

State is local (`infra/terraform.tfstate`, gitignored). Move it to a remote backend before sharing the repo.

## Deploys

Every deploy is "build, then apply":

```bash
npm run deploy     # = astro build && terraform -chdir=infra apply
```

Terraform hashes `dist/` (`assets.asset_manifest_sha256`), so a changed build appears as an in-place update in `plan`. For CI, run the same two steps with `CLOUDFLARE_API_TOKEN` as a secret and the tfvars from CI variables (`TF_VAR_account_id`, …), and keep state in a remote backend.

Don't also run `wrangler deploy` against this Worker: Terraform owns it, and Wrangler would cause drift.

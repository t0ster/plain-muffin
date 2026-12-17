# The Worker entity only. Wrangler (`npm run deploy` / CI) uploads versions: code + static assets
# from frontend/dist, and owns the settings in frontend/wrangler.jsonc (workers_dev, preview_urls, observability).
resource "cloudflare_worker" "site" {
  account_id = var.account_id
  name       = var.worker_name

  lifecycle {
    # The provider defaults these to "disabled" and would undo every `wrangler deploy`.
    ignore_changes = [subdomain, observability, logpush, tail_consumers, tags]
  }
}

# Optional custom domain. Cloudflare creates the DNS record and edge certificate.
# Requests return errors until the first `wrangler deploy` uploads a version.
resource "cloudflare_workers_custom_domain" "site" {
  count = var.custom_domain == null ? 0 : 1

  account_id = var.account_id
  zone_id    = var.zone_id
  hostname   = var.custom_domain
  service    = cloudflare_worker.site.name

  lifecycle {
    precondition {
      condition     = var.zone_id != null
      error_message = "zone_id is required when custom_domain is set."
    }
  }
}

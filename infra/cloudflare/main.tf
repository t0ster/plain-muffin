resource "cloudflare_worker" "site" {
  account_id = var.account_id
  name       = var.worker_name

  lifecycle {
    # Owned by frontend/wrangler.jsonc; the provider would reset them to disabled.
    ignore_changes = [subdomain, observability, logpush, tail_consumers, tags]
  }
}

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

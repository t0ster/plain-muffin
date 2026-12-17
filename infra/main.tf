# Static Astro build served by Workers static assets (no Worker code needed).
# https://developers.cloudflare.com/workers/static-assets/
resource "cloudflare_workers_script" "site" {
  account_id         = var.account_id
  script_name        = var.worker_name
  compatibility_date = var.compatibility_date

  assets = {
    directory = var.assets_dir
    config = {
      html_handling      = "auto-trailing-slash"
      not_found_handling = "404-page" # serves dist/404.html if src/pages/404.astro exists
    }
  }
}

resource "cloudflare_workers_script_subdomain" "site" {
  account_id  = var.account_id
  script_name = cloudflare_workers_script.site.script_name
  enabled     = var.workers_dev_enabled
}

# Optional custom domain. The DNS record and edge certificate are managed by Cloudflare.
resource "cloudflare_workers_custom_domain" "site" {
  count = var.custom_domain == null ? 0 : 1

  account_id = var.account_id
  zone_id    = var.zone_id
  hostname   = var.custom_domain
  service    = cloudflare_workers_script.site.script_name

  lifecycle {
    precondition {
      condition     = var.zone_id != null
      error_message = "zone_id is required when custom_domain is set."
    }
  }
}

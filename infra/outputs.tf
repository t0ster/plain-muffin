output "worker_name" {
  value = cloudflare_workers_script.site.script_name
}

output "custom_domain_url" {
  value = var.custom_domain == null ? null : "https://${var.custom_domain}"
}

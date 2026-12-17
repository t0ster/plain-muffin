output "worker_name" {
  value = cloudflare_worker.site.name
}

output "custom_domain_url" {
  description = "Also add this origin to the API's CORS list (SITE_ORIGIN repo variable)."
  value       = var.custom_domain == null ? null : "https://${var.custom_domain}"
}

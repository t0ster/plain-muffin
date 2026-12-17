output "custom_domain_url" {
  value = var.custom_domain == null ? null : "https://${var.custom_domain}"
}

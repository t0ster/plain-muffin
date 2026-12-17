variable "account_id" {
  description = "Cloudflare account ID (Dashboard > Workers & Pages > Account details)."
  type        = string
}

variable "worker_name" {
  description = "Name of the Worker that serves the site. Also the <name>.<account-subdomain>.workers.dev hostname."
  type        = string
  default     = "plain-muffin"
}

variable "assets_dir" {
  description = "Astro build output to upload as Workers static assets, relative to infra/. Run `npm run build` first."
  type        = string
  default     = "../dist"
}

variable "compatibility_date" {
  description = "Workers runtime compatibility date."
  type        = string
  default     = "2026-12-01"
}

variable "workers_dev_enabled" {
  description = "Serve the Worker on its workers.dev subdomain."
  type        = bool
  default     = true
}

variable "custom_domain" {
  description = "Optional hostname (zone apex or subdomain, e.g. \"www.example.com\") to attach to the Worker. Cloudflare creates the DNS record and certificate. Leave null to skip."
  type        = string
  default     = null
}

variable "zone_id" {
  description = "Zone ID that contains custom_domain. Required when custom_domain is set."
  type        = string
  default     = null
}

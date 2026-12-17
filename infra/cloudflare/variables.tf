variable "account_id" {
  description = "Cloudflare account ID (Dashboard > Workers & Pages > Account details)."
  type        = string
}

variable "worker_name" {
  description = "Worker name. Must match `name` in frontend/wrangler.jsonc."
  type        = string
  default     = "plain-muffin"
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

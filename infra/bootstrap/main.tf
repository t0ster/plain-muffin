# Creates the R2 bucket that holds infra/cloudflare's Terraform state.
# This root's own state stays LOCAL (gitignored); if it is lost, re-import the bucket:
#   terraform import cloudflare_r2_bucket.tfstate '<account_id>/<bucket_name>/default'
terraform {
  required_version = ">= 1.10"
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}

# Token from CLOUDFLARE_API_TOKEN (needs Account > Workers R2 Storage: Edit).
provider "cloudflare" {}

variable "account_id" {
  description = "Cloudflare account ID."
  type        = string
}

variable "bucket_name" {
  description = "R2 bucket for Terraform state."
  type        = string
  default     = "plain-muffin-tfstate"
}

variable "location" {
  description = "Optional R2 location hint (apac, eeur, enam, weur, wnam, oc). Null lets Cloudflare choose."
  type        = string
  default     = null
}

resource "cloudflare_r2_bucket" "tfstate" {
  account_id = var.account_id
  name       = var.bucket_name
  location   = var.location

  lifecycle {
    prevent_destroy = true
  }
}

output "bucket" {
  value = cloudflare_r2_bucket.tfstate.name
}

output "s3_endpoint" {
  description = "Use as endpoints.s3 in infra/cloudflare/backend.hcl."
  value       = "https://${var.account_id}.r2.cloudflarestorage.com"
}

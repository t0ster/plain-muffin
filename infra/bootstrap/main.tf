terraform {
  required_version = ">= 1.10"
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}

variable "account_id" {
  type = string
}

resource "cloudflare_r2_bucket" "tfstate" {
  account_id = var.account_id
  name       = "plain-muffin-tfstate"

  lifecycle {
    prevent_destroy = true
  }
}

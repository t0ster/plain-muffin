# State lives in Cloudflare R2 (S3-compatible). Partial configuration: the bucket and endpoint
# come from backend.hcl (gitignored; see backend.hcl.example):
#   terraform init -backend-config=backend.hcl
# Credentials: AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY = an R2 API token's access key ID and secret.
# https://developers.cloudflare.com/terraform/advanced-topics/remote-backend/
terraform {
  backend "s3" {
    key    = "plain-muffin/terraform.tfstate"
    region = "auto"

    use_path_style              = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true

    # S3-native lock file (Terraform >= 1.10) via conditional PutObject (If-None-Match).
    use_lockfile = true
  }
}

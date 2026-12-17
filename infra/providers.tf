# Auth: the provider reads the API token from the CLOUDFLARE_API_TOKEN env var.
# Never put the token in a .tf or .tfvars file.
provider "cloudflare" {}

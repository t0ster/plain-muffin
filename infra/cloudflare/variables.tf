variable "account_id" {
  type = string
}

variable "worker_name" {
  type    = string
  default = "plain-muffin"
}

variable "custom_domain" {
  type    = string
  default = null
}

variable "zone_id" {
  type    = string
  default = null
}

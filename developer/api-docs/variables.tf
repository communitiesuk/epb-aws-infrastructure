variable "bucket_name" {
  default = "epbr-api-docs"
  type    = string
}

variable "ci_account_id" {
  type = string
}

variable "domain_name" {
  type = string
}

variable "ci_role_id" {
  type = string
}

variable "waf_acl_arn" {
  type = string
}

variable "logs_bucket_url" {
  type = string
}
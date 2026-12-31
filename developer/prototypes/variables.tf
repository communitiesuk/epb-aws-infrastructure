variable "prefix" {
  type    = string
  default = "epb-dev-prototypes"
}

variable "cidr_block" {
  type    = string
  default = "10.1.0.0/16"
}

variable "ci_role_id" {
  type = string
}

variable "environment_variables" {
  type = map(string)
}

variable "domain_name" {
  type = string
}

variable "region" {
  type    = string
  default = "eu-west-2"
}

variable "waf_acl_arn" {
  type = string
}

variable "waf_alb_acl_arn" {
  type        = string
  description = "Web ACL ARN for ALBs in the regional (eu-west) region"
}

variable "logs_bucket_url" {
  type = string
}
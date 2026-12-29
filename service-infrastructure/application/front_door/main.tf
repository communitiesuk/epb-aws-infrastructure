terraform {
  required_version = "~>1.3"

  required_providers {
    aws = {
      version = "~>6.75"
      source  = "hashicorp/aws"
    }
    random = {
      version = "~>3.9"
      source  = "hashicorp/random"
    }
  }
}

locals {
  origin_id       = "${var.prefix}-origin"
  cdn_header_name = "X-CDN-HEADER"
}

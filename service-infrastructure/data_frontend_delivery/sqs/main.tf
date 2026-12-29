terraform {
  required_version = "~>1.3"

  required_providers {
    aws = {
      version = "~>6.75"
      source  = "hashicorp/aws"
    }
    archive = {
      version = "~>2.8"
      source  = "hashicorp/archive"
    }

  }
}

locals {
  resource_name = "${var.prefix}-${var.name}-${var.queue_name}"
}

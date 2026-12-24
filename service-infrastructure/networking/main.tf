terraform {
  required_version = "~>1.3"

  required_providers {
    aws = {
      version = "~>6.75"
      source  = "hashicorp/aws"
    }
  }
}

locals {
  availability_zones = ["a", "b", "c"]
}

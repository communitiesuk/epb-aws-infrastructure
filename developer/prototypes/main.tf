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

provider "aws" {
  region                   = "eu-west-2"
  shared_config_files      = ["~/.aws/config"]
  shared_credentials_files = ["~/.aws/credentials"]
}

provider "aws" {
  alias  = "us-east"
  region = "us-east-1"
}

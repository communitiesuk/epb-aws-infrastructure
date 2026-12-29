terraform {
  required_version = "~>1.3"

  required_providers {
    tls = {
      version = "~>4.4"
      source  = "hashicorp/tls"
    }

    random = {
      version = "~>3.9"
      source  = "hashicorp/random"
    }
  }
}

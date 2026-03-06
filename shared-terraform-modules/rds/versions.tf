terraform {
  required_version = "~> 1.7, < 1.9"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "3.6.0"
    }
  }


}

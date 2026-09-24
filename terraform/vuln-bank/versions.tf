terraform {
  required_version = ">= 1.5.0"

  cloud {
    organization = "Geepee-Devsecops-Org"

    workspaces {
      name = "vuln-bankapp-test"
    }
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project    = "Accounting-Firm-AWS"
      Compliance = "201-CMR-17.00"
      ManagedBy  = "Terraform"
    }
  }
}

terraform {
  # use_lockfile (S3 native locking) requires Terraform 1.10+
  required_version = ">= 1.10"

  backend "s3" {
    bucket       = "tfstate-905418350123"
    key          = "gha-lambda/terraform.tfstate"
    region       = "ap-northeast-1"
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}


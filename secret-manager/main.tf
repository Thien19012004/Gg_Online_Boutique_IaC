terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 4.0"
    }
  }
  backend "s3" {
    bucket         = "terraform-state-thesis-137763692774"
    key            = "iam/secret-manager/terraform.tfstate"
    region         = "ap-southeast-1"
    encrypt        = true
  }
}

provider "aws" {
  region  = "ap-southeast-1"
}

resource "aws_secretsmanager_secret" "dev-online-boutique" {
  name        = "dev-online-boutique"
  description = "Shared secret for online-boutique namespace"

  recovery_window_in_days = 7

  tags = {
    Environment = "dev"
    Namespace   = "online-boutique"
    ManagedBy   = "terraform"
  }
}
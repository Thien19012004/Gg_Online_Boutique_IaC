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
    key            = "iam/ecr-pull/terraform.tfstate"
    region         = "ap-southeast-1"
    encrypt        = true
  }
}

provider "aws" {
  region  = "ap-southeast-1"
}

data "local_file" "trust_policy" {
  filename = "trust-policy.json"
}

data "local_file" "role_policy" {
  filename = "role-policy.json"
}

resource "aws_iam_role" "ecr-pull_role" {
  name = "ecr-pull-role"

  assume_role_policy = data.local_file.trust_policy.content

}

resource "aws_iam_policy" "role_policy" {
  name        = "ecr-pull-policy"
  
  policy = data.local_file.role_policy.content
}

resource "aws_iam_role_policy_attachment" "ecr-pull_attachment" {
  role       = aws_iam_role.ecr-pull_role.name
  policy_arn = aws_iam_policy.role_policy.arn
}


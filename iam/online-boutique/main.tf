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
    key            = "iam/online-boutique/terraform.tfstate"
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

resource "aws_iam_role" "online-boutique_role" {
  name = "online-boutique-read-secret-role"

  assume_role_policy = data.local_file.trust_policy.content

}

resource "aws_iam_policy" "role_policy" {
  name        = "online-boutique-read-secret-policy"
  
  policy = data.local_file.role_policy.content
}

resource "aws_iam_role_policy_attachment" "online-boutique_attachment" {
  role       = aws_iam_role.online-boutique_role.name
  policy_arn = aws_iam_policy.role_policy.arn
}


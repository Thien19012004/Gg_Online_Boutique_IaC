# main.tf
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
    key            = "iam/falco/terraform.tfstate"
    region         = "ap-southeast-1"
    encrypt        = true
  }
}


provider "aws" {
  region  = "ap-southeast-1"
}

# Đọc file trust policy từ file JSON bên ngoài
data "local_file" "trust_policy" {
  filename = "trust-policy.json"
}

# Đọc file role policy từ file JSON bên ngoài
data "local_file" "role_policy" {
  filename = "role-policy.json"
}

# Tạo IAM Role
resource "aws_iam_role" "falco_role" {
  name = "eks-falco-cloudwatch-role"
  description = "IAM Role for Falco to access CloudWatch Logs"

  assume_role_policy = data.local_file.trust_policy.content

  tags = {
    Environment = "dev"
    Cluster     = "tool-cluster-dev"
    Application = "falco"
    ManagedBy   = "terraform"
  }
}

# Tạo IAM Policy từ file JSON
resource "aws_iam_policy" "cloudwatch_logs_policy" {
  name        = "falco-cloudwatch-logs-policy"
  description = "Policy for Falco to read CloudWatch Logs"
  
  policy = data.local_file.role_policy.content
}

# Attach policy vào role
resource "aws_iam_role_policy_attachment" "falco_attachment" {
  role       = aws_iam_role.falco_role.name
  policy_arn = aws_iam_policy.cloudwatch_logs_policy.arn
}


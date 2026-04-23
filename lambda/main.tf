# lambda-bedrock.tf - Lambda với Bedrock Full Access

terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 4.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = ">= 2.0"
    }
  }
  backend "s3" {
    bucket         = "terraform-state-thesis-137763692774"
    key            = "lambda-bedrock/terraform.tfstate"
    region         = "ap-southeast-1"
    encrypt        = true
  }
}

# Provider
provider "aws" {
  region = var.aws_region
}

# Data sources
data "aws_caller_identity" "current" {}

# Layer ARN - Version 2
locals {
  pandas_layer_arn = "arn:aws:lambda:ap-southeast-1:336392948345:layer:AWSSDKPandas-Python314:2"
}

# Zip file Python
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = var.python_file_path
  output_path = "lambda_function.zip"
}

# IAM Role cho Lambda
resource "aws_iam_role" "lambda_role" {
  name = "${var.function_name}-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

# Attach AmazonBedrockFullAccess - AWS managed policy
resource "aws_iam_role_policy_attachment" "bedrock_full_access" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonBedrockFullAccess"
}

# Attach basic Lambda execution policy
resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Lambda Function
resource "aws_lambda_function" "this" {
  filename         = data.archive_file.lambda_zip.output_path
  function_name    = var.function_name
  role            = aws_iam_role.lambda_role.arn
  handler         = var.handler
  runtime         = "python3.14"
  timeout         = 900
  memory_size     = 1024
  
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  layers = [
    local.pandas_layer_arn  # Dùng version 2
  ]

  environment {
    variables = var.environment_variables
  }
}

# variables.tf
variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "ap-southeast-1"
}

variable "function_name" {
  description = "Tên Lambda function"
  type        = string
  default     = "bedrock-ai-suggestion"
}

variable "python_file_path" {
  description = "Đường dẫn đến file Python"
  type        = string
  default     = "main.py"
}

variable "handler" {
  description = "Handler function (filename.function_name)"
  type        = string
  default     = "main.lambda_handler"
}

variable "environment_variables" {
  description = "Environment variables"
  type        = map(string)
  default = {
    DEFAULT_MODEL = "anthropic.claude-v2"
    MAX_TOKENS    = "2000"
    TEMPERATURE   = "0.7"
  }
}

# outputs.tf
output "function_name" {
  value = aws_lambda_function.this.function_name
}

output "function_arn" {
  value = aws_lambda_function.this.arn
}

output "role_arn" {
  value = aws_iam_role.lambda_role.arn
}

output "layer_arn" {
  description = "ARN của layer AWSSDKPandas-Python314 version 2"
  value       = local.pandas_layer_arn
}
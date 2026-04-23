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
    key            = "ecr/terraform.tfstate"
    region         = "ap-southeast-1"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region
}

# Data sources
data "aws_caller_identity" "current" {}

# ECR Repositories - CHỈ TẠO 10 REPOSITORIES
resource "aws_ecr_repository" "this" {
  for_each = toset(var.repo_names)
  
  name = each.value
  
  image_scanning_configuration {
    scan_on_push = true  # Auto scan images for security
  }
  
  tags = {
    Name        = each.value
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# ECR Lifecycle Policy với 6 rules theo yêu cầu
resource "aws_ecr_lifecycle_policy" "this" {
  for_each = aws_ecr_repository.this
  
  repository = each.value.name
  
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1  # Rule 1: prod-
        description  = "Keep at least 10 images with tags starting with prod-"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["prod-"]
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2  # Rule 2: uat-
        description  = "Keep at least 10 images with tags starting with uat-"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["uat-"]
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 3  # Rule 3: staging-
        description  = "Keep at least 10 images with tags starting with staging-"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["staging-"]
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 4  # Rule 4: dev-
        description  = "Keep at least 10 images with tags starting with dev-"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["dev-"]
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 5  # Rule 5: release- (giữ 30 images)
        description  = "Keep at least 30 images with tags starting with release-"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["release-"]
          countType     = "imageCountMoreThan"
          countNumber   = 30
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 6  # Rule 6: Tất cả các tags khác (any)
        description  = "Keep only the 50 most recent images for all others tags"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 50
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
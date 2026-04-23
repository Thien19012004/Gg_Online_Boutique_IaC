# variables.tf
variable "aws_region" {
  description = "AWS region để tạo resources"
  type        = string
  default     = "ap-southeast-1"  # Singapore region
}

variable "environment" {
  description = "Environment name (dev/staging/prod)"
  type        = string
  default     = "dev"
}

variable "repo_names" {
  description = "Danh sách 10 tên ECR repositories"
  type        = list(string)
  default = [
    "adservice",
    "cartservice",
    "checkoutservice",
    "currencyservice",
    "emailservice",
    "frontend",
    "paymentservice",
    "productcatalogservice",
    "recommendationservice",
    "shippingservice"
  ]
}
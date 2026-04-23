# outputs.tf
output "repository_urls" {
  description = "URL của các ECR repositories"
  value = {
    for name, repo in aws_ecr_repository.this :
    name => repo.repository_url
  }
}

output "repository_names" {
  description = "Danh sách tên các repositories đã tạo"
  value = keys(aws_ecr_repository.this)
}

output "aws_account_id" {
  description = "AWS Account ID đang sử dụng"
  value       = data.aws_caller_identity.current.account_id
}

output "ecr_login_command" {
  description = "Docker login command for ECR"
  value       = "aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}
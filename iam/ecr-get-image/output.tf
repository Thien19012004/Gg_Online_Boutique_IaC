output "role_arn" {
  description = "ARN của IAM Role"
  value       = aws_iam_role.ecr-pull_role.arn
}

output "role_name" {
  description = "Tên của IAM Role"
  value       = aws_iam_role.ecr-pull_role.name
}

output "policy_arn" {
  description = "ARN của IAM Policy"
  value       = aws_iam_policy.role_policy.arn
}
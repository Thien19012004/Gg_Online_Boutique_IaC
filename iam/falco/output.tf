output "role_arn" {
  description = "ARN của IAM Role"
  value       = aws_iam_role.falco_role.arn
}

output "role_name" {
  description = "Tên của IAM Role"
  value       = aws_iam_role.falco_role.name
}

output "policy_arn" {
  description = "ARN của IAM Policy"
  value       = aws_iam_policy.cloudwatch_logs_policy.arn
}
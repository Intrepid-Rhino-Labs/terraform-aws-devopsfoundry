output "policy_json" {
  description = "The policy document, for a role's inline policy (for example `ec2-host`'s `inline_policy_jsons`) or `aws_iam_policy`."
  value       = data.aws_iam_policy_document.this.json
}

output "actions" {
  description = "The actions the policy allows, sorted."
  value       = local.actions
}

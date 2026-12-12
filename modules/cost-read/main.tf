# Read-only access to this account's costs, as an IAM policy document for a role to hold: an observability app that
# shows spend reads it with ce:GetCostAndUsage. Nothing here can change a budget, a cost allocation tag, a Savings Plan
# or a bill. Cost Explorer has no resource-level permissions, so the statement's resource is "*"; each call costs
# $0.01, which is the caller's to limit.

locals {
  actions = sort(distinct(concat(["ce:GetCostAndUsage"], var.forecast ? ["ce:GetCostForecast"] : [], var.dimension_values ? ["ce:GetDimensionValues"] : [])))
}

data "aws_iam_policy_document" "this" {
  statement {
    sid       = var.sid
    actions   = local.actions
    resources = ["*"]
  }
}

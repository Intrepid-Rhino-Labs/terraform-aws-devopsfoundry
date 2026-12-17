# cost-read

Read-only access to an account's costs: an IAM policy document allowing `ce:GetCostAndUsage`, and on request
`ce:GetCostForecast` and `ce:GetDimensionValues`, for an observability app's role. It creates nothing itself: give its
`policy_json` to the role that reads costs.

```hcl
module "cost_read" {
  source = "git::https://github.com/Intrepid-Rhino-Labs/terraform-aws-devopsfoundry.git//modules/cost-read?ref=v1.30.0"
}

module "host" {
  source             = "git::https://github.com/Intrepid-Rhino-Labs/terraform-aws-devopsfoundry.git//modules/ec2-host?ref=v1.30.0"
  # ...
  inline_policy_jsons = { costs = module.cost_read.policy_json }
}
```

Nothing it allows can change a budget, a cost allocation tag, a Savings Plan or a bill. Cost Explorer has no
resource-level permissions, so the statement's resource is `*`. Each Cost Explorer call costs $0.01: the app reading
costs should limit how often it asks (once every few hours is plenty; AWS updates a day's figures a few times a day).
In an AWS Organizations member account it sees that account's costs only.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.7.0 |
| aws | >= 5.60 |

## Providers

| Name | Version |
| ---- | ------- |
| aws | >= 5.60 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_iam_policy_document.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| dimension\_values | Also allow `ce:GetDimensionValues`, to list the services, accounts or tags costs can be grouped by. | `bool` | `false` | no |
| forecast | Also allow `ce:GetCostForecast`, the month's forecast spend. | `bool` | `false` | no |
| sid | Statement id in the policy. | `string` | `"ReadCosts"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| actions | The actions the policy allows, sorted. |
| policy\_json | The policy document, for a role's inline policy (for example `ec2-host`'s `inline_policy_jsons`) or `aws_iam_policy`. |
<!-- END_TF_DOCS -->

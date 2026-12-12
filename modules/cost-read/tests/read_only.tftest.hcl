# What the cost reader may do: read costs, and the forecast or dimension values only when asked; never anything that
# changes a budget, a tag, a commitment or a bill. Plans only, against a mocked provider: no AWS account is touched.

mock_provider "aws" {
  override_data {
    target = data.aws_iam_policy_document.this
    values = { json = "{}" }
  }
}

run "defaults_read_costs_only" {
  command = plan

  assert {
    condition     = toset(output.actions) == toset(["ce:GetCostAndUsage"])
    error_message = "By default the policy must allow ce:GetCostAndUsage and nothing else."
  }
  assert {
    condition     = data.aws_iam_policy_document.this.statement[0].sid == "ReadCosts" && toset(data.aws_iam_policy_document.this.statement[0].resources) == toset(["*"])
    error_message = "The one statement must be ReadCosts on *, since Cost Explorer has no resource-level permissions."
  }
}

run "forecast_and_dimension_values_when_asked" {
  command = plan

  variables {
    forecast         = true
    dimension_values = true
    sid              = "NestCosts"
  }

  assert {
    condition     = output.actions == tolist(["ce:GetCostAndUsage", "ce:GetCostForecast", "ce:GetDimensionValues"])
    error_message = "Asked for, the forecast and dimension values must be allowed too, and still nothing that writes."
  }
  assert {
    condition     = alltrue([for a in output.actions : can(regex("^ce:Get", a))])
    error_message = "Every action must be a Cost Explorer read."
  }
}

run "a_statement_id_with_other_characters_is_refused" {
  command = plan

  variables {
    sid = "read costs"
  }

  expect_failures = [var.sid]
}

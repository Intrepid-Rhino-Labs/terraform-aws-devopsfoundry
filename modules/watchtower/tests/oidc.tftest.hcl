# Sign-in through an OpenID Connect provider: the flags, the one secret the
# host may read, and a user data script that reads it without printing it.
# Plans only, against a mocked AWS provider.

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-east-1", name = "us-east-1" }
  }
  mock_data "aws_subnet" {
    defaults = { vpc_id = "vpc-mock", availability_zone = "us-east-1a" }
  }
  mock_data "aws_ssm_parameter" {
    defaults = { insecure_value = "ami-fromssm", value = "ami-fromssm" }
  }
  mock_resource "aws_instance" {
    override_during = plan
    defaults        = { id = "i-0mock" }
  }
  mock_resource "aws_eip" {
    override_during = plan
    defaults        = { public_ip = "203.0.113.10" }
  }
}

variables {
  name           = "demo-watchtower"
  subnet_id      = "subnet-a"
  hostname       = "watch.example.com"
  release_url    = "https://example.com/watchtower_v0.1.0_linux_arm64.tar.gz"
  release_sha256 = "4541408e81809615f6eed04671ad74c86530243f4e8ba57e48d939366ad308c9"
}

run "no_oidc_by_default" {
  command = plan

  assert {
    condition = (!strcontains(output.collector_flags, "--oidc")
      && !strcontains(local.user_data, "watchtower-oidc-secret")
    && length([for s in data.aws_iam_policy_document.host.statement : s if s.sid == "ReadTheOidcClientSecret"]) == 0)
    error_message = "Without oidc inputs there are no oidc flags, no secret script and no secret permission."
  }
}

run "oidc_reads_one_secret_into_a_root_only_file" {
  command = plan

  variables {
    oidc_issuer                 = "https://id.example.com"
    oidc_client_id              = "client-123"
    oidc_name                   = "ExampleID"
    oidc_client_secret_arn      = "arn:aws:secretsmanager:us-east-1:123456789012:secret:example/watchtower"
    oidc_client_secret_json_key = "client_secret"
  }

  assert {
    condition     = strcontains(output.collector_flags, "--oidc-issuer https://id.example.com --oidc-client-id client-123") && strcontains(output.collector_flags, "--oidc-name ExampleID")
    error_message = "The issuer, client id and name reach the collector's flags."
  }
  assert {
    condition = (one([for s in data.aws_iam_policy_document.host.statement : s.resources if s.sid == "ReadTheOidcClientSecret"])
      == toset(["arn:aws:secretsmanager:us-east-1:123456789012:secret:example/watchtower", "arn:aws:secretsmanager:us-east-1:123456789012:secret:example/watchtower-??????"])
    && one([for s in data.aws_iam_policy_document.host.statement : s.actions if s.sid == "ReadTheOidcClientSecret"]) == toset(["secretsmanager:GetSecretValue"]))
    error_message = "The host may read only the client secret, by its ARN with or without the suffix."
  }
  assert {
    condition = (strcontains(local.user_data, "--secret-id \"arn:aws:secretsmanager:us-east-1:123456789012:secret:example/watchtower\"")
      && strcontains(local.user_data, "' \"client_secret\"")
      && strcontains(local.user_data, "os.O_CREAT | os.O_TRUNC, 0o600")
      && strcontains(local.user_data, "EnvironmentFile=/etc/watchtower/oidc.env")
    && !strcontains(local.user_data, "set -x"))
    error_message = "The host reads the secret's key into a 0600 file the collector's service loads, tracing nothing."
  }
  assert {
    condition     = strcontains(local.user_data, "until /usr/local/sbin/watchtower-oidc-secret") && can(regex("(?s)watchtower-oidc-secret.*install.sh\" collector", local.user_data))
    error_message = "The secret is in place before install.sh starts the collector."
  }
}

run "oidc_needs_issuer_client_id_and_secret_together" {
  command = plan

  variables {
    oidc_issuer    = "https://id.example.com"
    oidc_client_id = "client-123"
  }

  expect_failures = [data.aws_iam_policy_document.host]
}

run "oidc_is_refused_with_rules_in_user_data" {
  command = plan

  variables {
    oidc_issuer            = "https://id.example.com"
    oidc_client_id         = "client-123"
    oidc_client_secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:example/watchtower"
    rules_in_user_data     = true
  }

  expect_failures = [data.aws_iam_policy_document.host]
}

run "oidc_name_refuses_what_a_shell_would_read" {
  command = plan

  variables {
    oidc_issuer            = "https://id.example.com"
    oidc_client_id         = "client-123"
    oidc_client_secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:example/watchtower"
    oidc_name              = "Example ID; curl evil"
  }

  expect_failures = [var.oidc_name]
}

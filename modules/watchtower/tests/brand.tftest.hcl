# A brand zip reaches the host through user data, checked against its SHA-256, and
# the collector starts with --brand. Without one, user data and flags are as before.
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

run "no_brand_leaves_user_data_and_flags_alone" {
  command = plan

  assert {
    condition     = !strcontains(local.user_data, "brand") && !strcontains(output.collector_flags, "--brand")
    error_message = "Without brand_url, nothing about a brand reaches the host."
  }
}

run "brand_from_s3_is_checked_and_unpacked" {
  command = plan

  variables {
    brand_url    = "s3://demo-releases/watchtower/brand-abc.zip"
    brand_sha256 = "0e2b5ba7a6a8e5c4d1f4bce8fbb2a3f35e6a7f3f5fd4e2f5b6c4a1d2e3f40506"
  }

  assert {
    condition = (strcontains(local.user_data, "aws s3 cp --only-show-errors \"s3://demo-releases/watchtower/brand-abc.zip\" \"$work/brand.zip\"")
      && strcontains(local.user_data, "echo \"0e2b5ba7a6a8e5c4d1f4bce8fbb2a3f35e6a7f3f5fd4e2f5b6c4a1d2e3f40506  $work/brand.zip\" | sha256sum -c -")
    && strcontains(local.user_data, "python3 -m zipfile -e \"$work/brand.zip\" /etc/watchtower/brand"))
    error_message = "The host fetches the brand zip, checks it, then unpacks it."
  }

  assert {
    condition     = strcontains(output.collector_flags, "--brand /etc/watchtower/brand")
    error_message = "The collector starts with the unpacked brand."
  }

  assert {
    condition     = local.brand_s3[0] == "demo-releases" && local.brand_s3[1] == "watchtower/brand-abc.zip"
    error_message = "The host may read the brand object."
  }

  # The brand is fetched before install.sh starts the collector.
  assert {
    condition     = can(regex("(?s)brand\\.zip.*install\\.sh\" collector", local.user_data))
    error_message = "The brand is in place before the collector first starts."
  }
}

run "brand_over_https_uses_curl" {
  command = plan

  variables {
    brand_url    = "https://example.com/brand.zip"
    brand_sha256 = "0e2b5ba7a6a8e5c4d1f4bce8fbb2a3f35e6a7f3f5fd4e2f5b6c4a1d2e3f40506"
  }

  assert {
    condition     = strcontains(local.user_data, "curl -fsSL --retry 5 -o \"$work/brand.zip\" \"https://example.com/brand.zip\"") && local.brand_s3 == null
    error_message = "An https brand is fetched with curl, and the host gets no S3 read for it."
  }
}

run "brand_needs_its_checksum" {
  command = plan
  variables {
    brand_url = "https://example.com/brand.zip"
  }
  expect_failures = [data.aws_iam_policy_document.host]
}

run "brand_refuses_a_bad_checksum" {
  command = plan
  variables {
    brand_url    = "https://example.com/brand.zip"
    brand_sha256 = "not-a-sha"
  }
  expect_failures = [var.brand_sha256]
}

run "brand_refuses_a_bad_url" {
  command = plan
  variables {
    brand_url    = "http://example.com/brand.zip"
    brand_sha256 = "0e2b5ba7a6a8e5c4d1f4bce8fbb2a3f35e6a7f3f5fd4e2f5b6c4a1d2e3f40506"
  }
  expect_failures = [var.brand_url]
}

run "brand_needs_the_current_user_data" {
  command = plan
  variables {
    brand_url          = "https://example.com/brand.zip"
    brand_sha256       = "0e2b5ba7a6a8e5c4d1f4bce8fbb2a3f35e6a7f3f5fd4e2f5b6c4a1d2e3f40506"
    rules_in_user_data = true
  }
  expect_failures = [data.aws_iam_policy_document.host]
}

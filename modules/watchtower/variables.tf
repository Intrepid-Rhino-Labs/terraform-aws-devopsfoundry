variable "name" {
  description = "Name for the host and its resources, such as `myapp-watchtower`."
  type        = string
}

variable "subnet_id" {
  description = "A public subnet: people, agents and the ACME CA reach the collector on 443."
  type        = string
}

variable "hostname" {
  description = "The collector's public name, such as `watch.example.com`. It gets its certificate for this name."
  type        = string
}

variable "aliases" {
  description = "Other names the collector answers on, such as its old name while it moves to a new `hostname`. Each gets a certificate and, with `zone_id`, an A record; agents and API clients keep working there, and a browser opening a page there is sent to `hostname`. Needs a Watchtower release with `--acme-alias`. To move to a new name without the old record ever being deleted: set the new `hostname` and put the old name here in one change, and before applying it run `terraform state mv` from `aws_route53_record.this[0]` to `aws_route53_record.alias[\"<old name>\"]` (under the module's address). A `moved` block can't do this, since `this[0]` stays declared for the new name."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for a in var.aliases : can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", a))]) && length(distinct(var.aliases)) == length(var.aliases)
    error_message = "aliases must be distinct lower-case DNS names, such as old.example.com."
  }
}

variable "zone_id" {
  description = "Route53 zone to put the hostname's A record in. Null leaves DNS to you: point the name at the `public_ip` output."
  type        = string
  default     = null
}

variable "release_url" {
  description = "The full Watchtower release tarball (`watchtower_<version>_linux_<arch>.tar.gz`), as `https://...` or `s3://bucket/key`. Its arch must match `instance_type` (arm64 for Graviton). An `s3://` URL gives the host read access to that one object."
  type        = string

  validation {
    condition     = can(regex("^(https://|s3://[^/]+/.+)", var.release_url))
    error_message = "release_url must be an https:// URL or s3://bucket/key."
  }
}

variable "release_sha256" {
  description = "SHA-256 of the tarball at `release_url`, from the release's SHA256SUMS. The host refuses any other file."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{64}$", var.release_sha256))
    error_message = "release_sha256 must be 64 lowercase hex characters."
  }
}

variable "brand_url" {
  description = "Optional: a `.zip` of the collector's own name and art (DevOpsWatchtower's brand directory: `brand.json`, `logo-light.svg`, `logo-dark.svg`, `icon.svg` and the icon PNGs, at the zip's top level), as `https://...` or `s3://bucket/key`. The host unpacks it to `/etc/watchtower/brand` and starts the collector with `--brand`. An `s3://` URL gives the host read access to that one object. Needs DevOpsWatchtower v0.34.0 or later for the icon files; older collectors read only `brand.json`, `logo`, `mark` and `favicon`. A new zip replaces the instance; the data volume is kept."
  type        = string
  default     = null

  validation {
    condition     = var.brand_url == null || can(regex("^(https://|s3://[^/]+/.+)", var.brand_url))
    error_message = "brand_url must be an https:// URL or s3://bucket/key."
  }
}

variable "brand_sha256" {
  description = "SHA-256 of the zip at `brand_url`. The host refuses any other file. Set with `brand_url`."
  type        = string
  default     = null

  validation {
    condition     = var.brand_sha256 == null || can(regex("^[0-9a-f]{64}$", var.brand_sha256))
    error_message = "brand_sha256 must be 64 lowercase hex characters."
  }
}

variable "rules_yaml" {
  description = "Alarm rules and probes, as Watchtower's YAML. Empty for none. They reach the host through an SSM parameter, and a change restarts the collector within a minute; it doesn't replace the instance. Gzipped, they must fit 4 KB."
  type        = string
  default     = ""

  validation {
    condition     = var.rules_yaml == "" || can(yamldecode(var.rules_yaml))
    error_message = "rules_yaml must be YAML; the collector would not start with these rules."
  }
  validation {
    condition     = length(base64gzip(var.rules_yaml)) <= 4096
    error_message = "rules_yaml, gzipped and base64-encoded, must fit a Standard SSM parameter's 4096 characters."
  }
}

variable "check_rules" {
  description = "Has the host check changed rules with the collector (`watchtower --check-rules`, releases after v0.28.0) before installing them and restarting it. Refused rules are not installed: the collector keeps running on the current ones, and `watchtower-rules.service` fails every minute until the rules are fixed. The apply still succeeds, so check the host after a rules change. An older release installs rules unchecked. With rules set, turning this on or off changes user data, so it replaces the instance once. Ignored with `rules_in_user_data`."
  type        = bool
  default     = false
}

variable "rules_alarm_actions" {
  description = "SNS topic ARNs to notify when, for 10 minutes, the host hasn't reported that the rules in the SSM parameter are in place, and when it does again: it refused them (needs `check_rules`), couldn't read them, or isn't reporting. Non-empty turns on a per-minute metric from the host and a CloudWatch alarm on it (both billed). With rules set, turning it on or off changes user data, so it replaces the instance once. Ignored without `rules_yaml` or with `rules_in_user_data`."
  type        = list(string)
  default     = []
}

variable "health_alarm_actions" {
  description = "SNS topic ARNs to notify when the collector stops answering `/healthz` for 5 minutes, and when it recovers. Non-empty turns on a per-minute health metric from the host and a CloudWatch alarm on it (both billed). Turning it on or off changes user data, so it replaces the instance once. Ignored with `rules_in_user_data`."
  type        = list(string)
  default     = []
}

variable "rules_in_user_data" {
  description = "Puts the rules in user data as before v1.25.0, so every rules change replaces the instance, and leaves the users' ids to chance. Only for an upgrade that must plan no change; the one replacement the default makes moves to the fixed ids."
  type        = bool
  default     = false
}

variable "mail_from" {
  description = "From address for sign-in links, invites and alarm email, sent through SES with the instance role. Null sends no email: invites are then printed links only."
  type        = string
  default     = null
}

variable "ses_identity_arn" {
  description = "ARN of the verified SES identity (domain or address) `mail_from` belongs to; the role may send as that identity only. Required with `mail_from`."
  type        = string
  default     = null
}

variable "ses_region" {
  description = "Region of the SES identity. Null uses the provider's region."
  type        = string
  default     = null
}

variable "acme_email" {
  description = "Contact address given to Let's Encrypt (optional)."
  type        = string
  default     = ""
}

variable "acme_directory" {
  description = "ACME directory URL. Empty for Let's Encrypt production; use `https://acme-staging-v02.api.letsencrypt.org/directory` for a test deployment."
  type        = string
  default     = ""
}

variable "retention_hours" {
  description = "How long raw 1 s samples are kept. The minute (90 days) and hour (2 years) tiers are fixed."
  type        = number
  default     = 72
}

variable "extra_flags" {
  description = "More collector flags, each one word such as \"--orgs\" or \"--org-max-sources=100\". They go on the collector's command line as given."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for f in var.extra_flags : can(regex("^--[a-z][a-z0-9-]*(=[A-Za-z0-9._:/@,+-]+)?$", f))])
    error_message = "Each extra flag is --name or --name=value, with letters, digits and ._:/@,+- in the value; nothing a shell would read."
  }
}

variable "ingress_cidr_blocks" {
  description = "IPv4 ranges allowed to reach 443. Agents on Fargate tasks and the ACME CA come from anywhere, so narrow this only if every source is known."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "instance_type" {
  description = "Instance type. The default is Graviton, so `release_url` must be the arm64 tarball."
  type        = string
  default     = "t4g.micro"
}

variable "ami_ssm_parameter" {
  description = "Public SSM parameter holding the AMI. Amazon Linux 2023 is what the user data is written for."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

variable "data_volume_size_gib" {
  description = "Data volume for the TSDB, its rollups and the auth database. It outlives the instance."
  type        = number
  default     = 40
}

variable "snapshot_retain_count" {
  description = "Daily data volume snapshots to keep."
  type        = number
  default     = 14
}

variable "kms_key_arn" {
  description = "Customer managed key for the volumes. Null uses the account's default EBS key."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
  default     = {}
}

variable "oidc_issuer" {
  description = "Offer sign-in through this OpenID Connect provider (its issuer URL, such as `https://id.example.com`) to people who link their Watchtower account to it. Set it with `oidc_client_id` and `oidc_client_secret_arn`, or leave all three null. The provider must allow `https://<hostname>/auth/sso/callback` as a redirect URI. Needs a Watchtower release with `--oidc-issuer` (v0.32.0 or later). Not with `rules_in_user_data`."
  type        = string
  default     = null

  validation {
    condition     = var.oidc_issuer == null || can(regex("^https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~/-]*)?$", var.oidc_issuer))
    error_message = "oidc_issuer must be an https:// URL with letters, digits and ._~/- in its path."
  }
}

variable "oidc_client_id" {
  description = "The client id the provider gave the collector, with `oidc_issuer`. Not a secret: it goes on the collector's command line."
  type        = string
  default     = null

  validation {
    condition     = var.oidc_client_id == null || can(regex("^[A-Za-z0-9._:@+-]+$", var.oidc_client_id))
    error_message = "oidc_client_id may hold letters, digits and ._:@+- only."
  }
}

variable "oidc_name" {
  description = "The provider's name on the sign-in page, one word such as `ExampleID` (the collector's flags are split on spaces). Null shows the issuer's host."
  type        = string
  default     = null

  validation {
    condition     = var.oidc_name == null || can(regex("^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$", var.oidc_name))
    error_message = "oidc_name must be 1 to 40 letters, digits and ._- starting with a letter or digit, with no spaces."
  }
}

variable "oidc_client_secret_arn" {
  description = "Secrets Manager secret holding the client secret, with `oidc_issuer`. Its full ARN, or the ARN without the six-character suffix Secrets Manager adds. The host reads it at boot into a root-only file the collector's service loads as `WATCHTOWER_OIDC_CLIENT_SECRET`; the value never enters user data, Terraform state or a log. A new value reaches the collector when the instance is replaced or the host's `watchtower-oidc-secret` is run again and the collector restarted."
  type        = string
  default     = null

  validation {
    condition     = var.oidc_client_secret_arn == null || can(regex("^arn:[a-z-]+:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", var.oidc_client_secret_arn))
    error_message = "oidc_client_secret_arn must be a Secrets Manager secret ARN."
  }
}

variable "oidc_client_secret_json_key" {
  description = "When the secret is a JSON object, the key that holds the client secret, such as `client_secret`. Null reads the whole secret string as the client secret."
  type        = string
  default     = null

  validation {
    condition     = var.oidc_client_secret_json_key == null || can(regex("^[A-Za-z0-9_.-]+$", var.oidc_client_secret_json_key))
    error_message = "oidc_client_secret_json_key may hold letters, digits and _.- only."
  }
}

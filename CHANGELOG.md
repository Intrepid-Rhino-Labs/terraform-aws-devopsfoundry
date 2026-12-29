# Changelog

All notable changes. Versions are git tags; pin modules with `?ref=<tag>`. v1.2.0 is the first public release;
the earlier versions below were private and their tags are not in this repository.

## v1.36.0

- `preflight --json` prints one JSON object with every check, for a program to read. Each check has a name, a state
  (`pass`, `note`, `warn` or `fail`) and what a person would have read. `ok` is false and the exit code is 1 when one
  fails, as before. It works without `jq`, since a missing `jq` is one of the things it reports. The first program to
  read it is `gomoe check`, from gomoe-cli.
- `preflight` carries on when there's no `backend.tfvars`. It used to stop there, so the Namecheap checks never ran. The
  missing file still counts as a failed hard check, and the exit code is still 1.
- `preflight` saves nothing. The scripts used to make `logs/` as soon as one started. Now it's made with the first line
  that's logged. `preflight` also tells Terraform not to look for a newer version, which saved a file in the home folder.
  No module changes, so upgrading plans no change.

## v1.35.0

- `deploy-app` shows Terraform's plan before it asks, and applies exactly that plan. It used to ask first and then run
  `terraform apply -auto-approve`, so nobody saw what a deploy would change until it was changing. The question now
  names everything a yes covers: the image it builds and pushes, the plan, and the service it rolls. If the state
  changes during the build, Terraform refuses the plan and nothing is applied; run `deploy-app` again for a new one.
- `deploy-app --yes` still asks nothing and still plans after the build, so overlapping CI deploys work as before. It
  prints the plan and applies the one it printed.
- `deploy-app` without `--yes` and with nobody to answer prints the plan, changes nothing, says so and exits 1. It
  used to exit 1 with no message.
- Terraform 1.10.0 and 1.10.1 can't apply a saved plan next to an `image.auto.tfvars` that names an older image
  ([hashicorp/terraform#36180](https://github.com/hashicorp/terraform/issues/36180)), so an `IMAGE_PIN="sha"` root
  needs 1.10.2 or later there. Earlier minor versions aren't affected. No module changes, so upgrading plans no change.

## v1.34.1

- `deploy-app` fails when the health check fails. It used to warn, print "Deployed", exit 0 and close the Watchtower
  window as succeeded, whatever `health_check_path` answered. Now it tries three times, then exits 1 and names the URL
  and its answer. It accepts a 200 and whatever the app's `health_check_matcher` accepts, which it reads from the
  Terraform state. The new image is still live when the check fails. An app that sets `VERIFY_SCRIPT` gets that script
  instead of the health check, as before. No module changes, so upgrading plans no change.

## v1.34.0

- `static-site`: `directory_index = true` serves each prerendered page at its own address: `/about` and `/about/`
  return `about/index.html`, through a CloudFront function. Before, they returned the home page's HTML, which search
  engines and link previews then read. Off by default, so upgrading plans no change.

## v1.33.0

- `deploy-app` can pin the task definition to the `git-<sha>` image instead of `:latest` (#64). With
  `IMAGE_PIN="sha"` in `app.env` it applies with `container_image` set to that image, waits for the service to run
  it (a circuit-breaker rollback still fails the deploy), and records it in `.devopsfoundry/image.auto.tfvars` so later
  applies keep it. `--image git-<sha>` deploys an image already in ECR without building: a rollback with no
  re-tagging. New app roots get `IMAGE_PIN="sha"` and ignore `image.auto.tfvars`; existing roots keep pulling
  `:latest` until they add the line, after which their next deploy changes the task definition once. No module
  changes, so upgrading plans no change. ECR tags stay mutable: `IMMUTABLE_WITH_EXCLUSION` needs AWS provider 6.x.

## v1.32.1

- Watchtower is open source as DevOpsWatchtower: links now point at
  `github.com/Intrepid-Rhino-Labs/DevOpsWatchtower`. The `watchtower` and `watchtower-agent` modules, their inputs
  and the binaries they install keep their names, so upgrading plans no change.

## v1.32.0

- `watchtower`: the collector's own name and art. `brand_url` (`https://` or `s3://`) and `brand_sha256` name a
  `.zip` of a DevOpsWatchtower brand directory; the host checks it, unpacks it to `/etc/watchtower/brand` and starts
  the collector with `--brand`. An `s3://` URL gives the host read access to that one object. Set both or neither,
  and not with `rules_in_user_data`. Needs DevOpsWatchtower v0.34.0 or later for the icon files. Setting it replaces
  the instance once (the data volume is kept); without it the user data is unchanged, so upgrading plans no change.

## v1.31.1

- The repository moved to the Intrepid-Rhino-Labs organization: it is now
  `github.com/Intrepid-Rhino-Labs/terraform-aws-devopsfoundry`, and Watchtower is
  `github.com/Intrepid-Rhino-Labs/Watchtower`. GitHub redirects the old URLs, so existing pins keep working; update
  them when convenient. `bin/new-app` and `bin/new-site` now write the new URL, and the plugin marketplace is
  `Intrepid-Rhino-Labs/terraform-aws-devopsfoundry`. The Terraform Registry entry is still
  `theJuddson/devopsfoundry/aws`. No module changes, so upgrading plans no change.

## v1.31.0

- New `cost-read` module: read-only access to an account's costs, as an IAM policy document for the role of an app
  that shows spend. It allows `ce:GetCostAndUsage`, and `ce:GetCostForecast` and `ce:GetDimensionValues` only when
  asked (`forecast`, `dimension_values`). It creates nothing: give `policy_json` to the role, for example
  `ec2-host`'s `inline_policy_jsons`. Nothing it allows can change a budget, a tag, a commitment or a bill. No other
  module changes, so upgrading plans no change.

## v1.30.0

- `watchtower`: sign-in through an OpenID Connect provider. `oidc_issuer`, `oidc_client_id` and
  `oidc_client_secret_arn` (with `oidc_name` and `oidc_client_secret_json_key`) pass the collector its
  `--oidc-issuer`, `--oidc-client-id` and `--oidc-name` flags, let the host read that one secret, and have the host
  write the client secret at boot to a root-only file the collector's service loads as
  `WATCHTOWER_OIDC_CLIENT_SECRET`. The value never enters user data, Terraform state or a log. Set all three or none,
  and not with `rules_in_user_data`. Needs Watchtower v0.32.0 or later. Turning it on or off replaces the instance
  once; without it nothing changes: upgrading plans no change.

## v1.29.0

- `watchtower`: `rules_alarm_actions` (SNS topic ARNs, off by default) tells you when the host isn't running the rules
  you applied. With `check_rules`, the host keeps its current rules when the collector refuses new ones, but the apply
  had already succeeded and only the host's log said so. The host's rules timer now puts a `Watchtower/RulesCurrent`
  metric every minute, 1 when the parameter's rules are in place and 0 when they were refused or couldn't be read. A
  CloudWatch alarm (`rules_alarm_arn`) notifies the topics after 10 minutes without a 1, and when they are in place
  again. No data counts too, so a stopped timer, a script that hangs or a host that is down also fires it. It may fire
  once when you first turn it on. The metric and the alarm are billed, and with rules set, turning it on or off
  replaces the instance once. Without it nothing changes: upgrading plans no change.

## v1.28.0

- `watchtower`: `check_rules` (off by default) has the host check changed rules with the collector before it
  installs them and restarts it. The collector doesn't start on rules it refuses, so until now one bad rule took it
  down. With it on, refused rules are not installed: the collector keeps running on the current ones, and
  `watchtower-rules.service` fails with the reason every minute until they are fixed. The apply still succeeds, so
  check the host after a rules change. It needs a Watchtower release with `--check-rules` (after v0.28.0); an older
  one installs rules unchecked, as before. A new instance's first rules aren't checked. With rules set, turning it
  on or off replaces the instance once. Without it nothing changes: upgrading plans no change.

## v1.27.0

- `watchtower`: `aliases`, other names the collector answers on, such as its old name while it moves to a new
  `hostname`. Each gets a certificate (Watchtower's `--acme-alias`, which needs a release that has it) and, with
  `zone_id`, an A record of its own at the same fixed address. To move to a new name without the old record
  ever being deleted, set the new `hostname` and add the old name to `aliases` in one change, and before applying
  it run `terraform state mv '<module>.aws_route53_record.this[0]' '<module>.aws_route53_record.alias["<old name>"]'`.
  The plan then leaves the old record as it is and creates only the new name's. A `moved` block can't express
  this, because `this[0]` stays declared for the new name. Without `aliases` nothing changes: upgrading plans no
  change.

## v1.26.1

- `ec2-host`: a stopped instance launched with `associate_public_ip_address = true` no longer plans as a replacement.
  The provider reads the attribute back from the instance's current public IP, which a stopped instance doesn't
  have, so a parked host (one that starts on demand) planned `false -> true`, which forces a new instance, on every
  plan while it was stopped. The attribute is now in `ignore_changes`, like `ami`: it's set at launch, and changing
  it on purpose takes `terraform apply -replace` on the instance. Upgrading plans no change.

## v1.26.0

- `deploy-app`, `deploy` and `rotate-secret` tell Watchtower a deployment is `live` as soon as the new version is
  up and checked: `VERIFY_SCRIPT` passed or the health check answered 200, the CloudFront invalidation completed,
  or the rotation finished. Clients that hold off while a deploy runs (`wait?until=live`, Watchtower v0.21.0)
  carry on then, instead of after the settle (2 to 15 minutes) or, for a target that never settles, the window's
  expiry. The window still closes after the settle, as before. A Watchtower without `live` gets a warning only.

## v1.25.1

- CI runs its checks as parallel jobs: the module checks in 3 shards, the `bin/` script tests in 6, and the
  repository-wide checks and the upgrade check alongside. The `terraform` check, which the main branch requires,
  passes only when all of them do. The one job took about 24 minutes, 16 of them on the script tests.
- `new-site` and `new-app` stop at once when the zone's `name_servers` output is empty after phase 1, instead of
  polling public DNS for 15 minutes for nothing (on bash 4 and later; macOS's bash 3.2 stopped with "unbound
  variable"). A CLI test hit exactly this on Linux, and was 15 of CI's 24 minutes; its stub now returns nameservers.
- `bin/check-modules --part <name>` runs one part (`fmt`, `modules`, `templates`, `cli`, `plugin`, `checkov`;
  repeatable), and `--shard K/N` every Nth module directory and script test. With neither it runs everything, as
  before. `tests/cli/run.sh` takes the shard from `CLI_SHARD=K/N`.

## v1.25.0

- `watchtower`: a rules change no longer replaces the collector's instance, and a replaced instance can read the kept
  data volume (#87). On one replacement the new instance made the `watchtower` user with a different uid from the
  old one, so the collector couldn't write its own database and never came up.
  - `rules_yaml` goes to an SSM parameter (`/watchtower/<name>/rules`, gzipped, Standard tier) instead of user
    data. A `watchtower-rules` timer on the host reads it every minute and restarts the collector when it changed.
    `rules_yaml` must be YAML and fit the parameter gzipped (4096 characters).
  - The user data makes `watchtower` and `watchtower-agent` with fixed ids (61001, 61002) before `install.sh` runs,
    and hands any file under `/var/lib/watchtower` that another id owns to `watchtower`.
  - **Upgrading replaces the collector's instance once**, because its user data changes. The new instance re-owns
    the kept volume, so this replacement is the safe kind; expect a few minutes down. `rules_in_user_data = true`
    keeps the old user data and plans no change, with the old behavior.
  - `health_alarm_actions` (SNS topic ARNs, off by default): a `watchtower-health` timer on the host checks its own
    `/healthz` every minute and reports a `Watchtower/CollectorHealthy` metric, and a CloudWatch alarm notifies the
    topics after 5 minutes down, missing data included. It catches a collector that's down while its instance passes
    status checks. Billed; turning it on replaces the instance once, so set it with the upgrade.

## v1.24.0

- The scripts use the Namecheap gateway when `NAMECHEAP_GATEWAY` is set in `.env`, so they need no Namecheap key or
  allowlisted IP on this machine. Unset, nothing changes. `NAMECHEAP_DIRECT=1` keeps the Namecheap provider even when
  it is set.
  - `new-app` and `new-site` scaffold the root as `release-nameservers` would leave it (`manage_nameservers = false`
    and a placeholder provider; `namecheap.tf.released`). Phase 1b creates only the zone; `bin/namecheap set` then
    delegates the domain to it. `new-app` asks first unless `--yes`, and `--plan-only` says what it would set.
    `--sandbox` is refused with the gateway. Resuming a root whose delegation the provider manages stops and names
    `release-nameservers`; one that hadn't applied it yet switches over.
  - `destroy-app` and `destroy-site` reset the domain to Namecheap's default DNS through the gateway before
    destroying, instead of re-adopting the record with the provider. A record still in state is dropped from it
    first, which doesn't call Namecheap. If the reset fails nothing is destroyed. `--keep-ns` never calls the gateway.
  - `preflight` skips the key and client IP checks, and a gateway that doesn't answer is a hard failure.
- `bin/namecheap set` and `reset` read their yes from stdin when it's piped, like `new-app`'s questions.

## v1.23.0

- `namecheap-gateway`: a Lambda that makes Namecheap's nameserver calls from a fixed address. It runs in private
  subnets behind a NAT gateway, so every call leaves from the NAT's Elastic IP and one allowlist entry works from any
  network. The API key is an SSM SecureString created outside Terraform, read at run time and sent to Namecheap in a
  POST body; it is never in state, the function's environment, a log or a result. The function does four things only:
  check access, read a domain's nameservers, set them, reset the domain to Namecheap's default DNS. `allowed_domains`
  narrows which domains it may touch. HTTPS out only, nothing in.
- `namecheap-ns-gateway`: `namecheap-ns` through the gateway, as an `aws_lambda_invocation` with lifecycle scope CRUD.
  Create and update set the nameservers; destroy resets the domain to Namecheap's default DNS. A separate module, so
  roots on `namecheap-ns` keep their state addresses and plan no change.
- `bin/namecheap check|get|set|reset|put-key` calls the gateway (`NAMECHEAP_GATEWAY`, default
  `devopsfoundry-namecheap`). `set` and `reset` show the change and ask first. `put-key` stores the key from `.env` or
  stdin, passing it to `aws` on stdin. `bin/preflight` checks the gateway when `NAMECHEAP_GATEWAY` is set.
- The scripts that delegate (`new-app`, `new-site`, `destroy-*`, `release-nameservers`) still use the Namecheap
  provider directly; moving them to the gateway is a later release.

## v1.22.0

- `watchtower`: `extra_flags` adds collector flags, each one word such as `"--orgs"` or `"--org-max-sources=100"`,
  after the module's own. Anything a shell would read is refused at plan time. Empty, the default, plans no change.
  Watchtower v0.12.0's organizations need `--orgs` (and `--signup` for anyone to make one).

## v1.21.0

- Fix: `watchtower`'s instance role may now send mail. SES checks `ses:SendEmail` against each recipient's identity
  in the account as well as the sender's, so a role allowed only `ses_identity_arn` was refused for every alarm
  email. The resource is now every identity in that identity's account and region; the `ses:FromAddress` condition
  still limits the sender to `mail_from`. Applying it updates the role's inline policy in place.

- Deployment windows on a Watchtower collector, the first client of its deployments API. With `WATCHTOWER_URL`
  and `WATCHTOWER_TOKEN_PARAMETER` set in `.env`, `app.env` or `site.env`, `deploy-app`, `deploy` and
  `rotate-secret` start a deployment after the confirmation, extend it before long waits, poll until the target
  settles, and close it as succeeded, rolled-back or failed (an EXIT trap catches every failure). `deploy` waits
  for the CloudFront invalidation first when a window is open. Optional: unset, nothing changes and no request is
  made; an unreachable or erroring collector only warns. The deploy token comes from an SSM SecureString and reaches
  curl on stdin. See the README's "Deployment windows (Watchtower)".
- `watchtower`: a `deploy_token_command` output that mints a deploy token on the collector over SSM and stores it
  as a SecureString from stdin. Needs a Watchtower release with deploy tokens.

## v1.20.0

- `container-service` and `full-stack`: `waf_allowed_countries` blocks requests from outside a list of countries
  (`["US"]`, say) with a WAF geo-match rule at priority 1, after the rate limit and before the managed groups. It
  blocks even when `waf_count_only` counts everything else. Empty, the default, adds no rule, so existing stacks plan
  no change. It needs a WAF the module creates: on a shared-platform guest, or with `waf_web_acl_arn`, it's refused
  at plan time, so it can't look on while doing nothing. Set it on the platform host to cover every guest.
  `waf_country_exempt_paths` lets exact request paths through the country rule from anywhere, for webhooks the app
  authenticates itself (Stripe's, say); the rate rule and managed groups still see them.
- `static-site`: `allowed_countries` serves a site only to viewers in those countries, with CloudFront's free
  geo restriction; everyone else gets a 403. Empty, the default, keeps today's "none". The static template passes
  it from `terraform.tfvars`.

## v1.19.0

- `watchtower`: a [Watchtower](https://github.com/theJuddson/Watchtower) collector, the self-hosted
  monitoring server for hosts, containers, Fargate tasks and app pushes. One `ec2-host` (`t4g.micro`, about $12 a
  month) with 443 open and nothing else, an Elastic IP and an optional A record, and a 40 GiB data volume at
  `/var/lib/watchtower` that survives the instance and is snapshotted daily. The user data fetches the release
  (`https://` or `s3://`), refuses it unless its SHA-256 matches `release_sha256`, and runs its `install.sh`. The
  collector gets its own certificate from Let's Encrypt (TLS-ALPN-01 on 443; `acme_directory` for staging) and
  sends mail through SES with the instance role, which may read only its release object and send only as
  `mail_from`. Outputs include `first_admin_command`, which prints the first sign-in link. Needs Watchtower
  v0.1.0 or later.
- `watchtower-agent`: no resources; a user data script and the policy it needs to install and enroll the agent on
  your own hosts. It fetches with `curl --aws-sigv4` and the instance role, so it needs no AWS CLI and runs on
  Amazon Linux and Ubuntu; the group enrollment key comes from one SSM parameter and never reaches a command line.
- Proven by applying `watchtower` in a test account: install, a production certificate, the host's own agent
  enrolled and pushing, an instance replacement that kept the data volume, and a destroy that left nothing but the
  final snapshot `ec2-host` takes by design.

## v1.18.3

- The app and site scripts initialize Terraform again when a root's module source changed since its last init
  (#77). A pull that moves the module pin (`?ref=v1.2.8` to `v1.17.0`) left `.terraform` on the old module, and
  `deploy-app`, `destroy-app`, `rotate-secret`, `email-status`, `release-nameservers`, `deploy` and `destroy-site`
  stopped with Terraform's "Module source has changed" until someone ran `terraform init` by hand. They now compare
  each top-level module block's `source` with the one `.terraform/modules/modules.json` recorded, and say which
  changed before initializing. Init still runs without `-upgrade`, so a provider lock that no longer fits stops
  with Terraform's own error.


## v1.18.2

- Plans and deploys stop needing Namecheap credentials once a domain's delegation is live, for apps and static sites.
  Namecheap is only needed to set the delegation up and, by default, to revert it on destroy.
  - Apps: `bin/release-nameservers` (which `new-app` runs) now also switches the root's `namecheap.tf` to the
    placeholder provider v1.18.1 gave `--existing-zone` apps, so `deploy-app`'s applies need no credentials. The
    template is renamed `templates/full-stack/namecheap-unused.tf.tmpl` (was `namecheap-existing-zone.tf.tmpl`).
    Re-run `bin/release-nameservers --config <dir>` on an app released earlier, or on an `--existing-zone` app made
    before v1.18.1; a root whose `main.tf` still holds `provider "namecheap" {}` has it moved to `namecheap.tf`. A
    hand-written Namecheap provider block is refused before anything changes. `destroy-app` puts the real provider
    back to re-adopt and revert a released delegation, and the placeholders again if that fails.
  - Static sites: `bin/release-nameservers --config <dir>` now takes a site root. Once public DNS answers only the
    zone's Route53 nameservers, it removes the Namecheap record from state and renames `namecheap.tf` to
    `namecheap.tf.released`; commit both. `new-site` runs it after phase 2, and a site made earlier can run it once.
    `destroy-site` renames the file back and re-adopts the record to revert the delegation, or with `--keep-ns`
    leaves it aside. `bin/deploy` is unchanged: it only reads outputs and never needed Namecheap.
  - Tests: `tests/app-root` plans a released app and `tests/static-root` a released site, each with no Namecheap
    credentials and the Namecheap provider unmocked.

## v1.18.1

- `bin/new-app --existing-zone` no longer needs Namecheap credentials. The app template's Namecheap provider block
  moves out of `main.tf` into its own `namecheap.tf`, as the static template's did in v1.18.0. An `--existing-zone`
  root gets a `namecheap.tf` that configures the provider with placeholders: the `full-stack` module still declares
  the provider, Terraform configures every provider a module declares even when nothing uses it, and this one
  refused to configure without `NAMECHEAP_USER_NAME`, `NAMECHEAP_API_USER` and `NAMECHEAP_API_KEY`. The module
  creates no Namecheap resource in that mode, so the placeholders are never sent. `new-app --existing-zone` also no
  longer looks up a public IP for Namecheap's whitelist.
  - An app root scaffolded with `--existing-zone` before v1.18.1: replace `provider "namecheap" {}` in its `main.tf`
    with the block in `templates/full-stack/namecheap-existing-zone.tf.tmpl`. Roots that delegate through Namecheap
    need no change.
  - `tests/app-root/run.sh` (run by `bin/check-modules`) plans an `--existing-zone` root with the real Namecheap
    provider and no Namecheap credentials.
- CHANGELOG: the `v1.16.0` heading was missing, so v1.16.0's WAF logging and `AGENTS.md` notes read as part of
  v1.17.0. They now sit under their own heading.

## v1.18.0

- `bin/new-site --existing-zone [ZONE]`: provision a static site into a public Route53 zone that already exists, the
  domain's own (apex and `www`) or a parent's (a subdomain site, no `www`). No zone is created, Namecheap is never
  called and needs no settings, and ACM validation and alias records never overwrite a record already in the zone.
  `ZONE` is a name or a zone id; a missing zone, a zone that isn't the domain or a parent, a private zone, and two
  zones of one name (named by id) are refused. Bare `--existing-zone` lists the zones that fit, with ids and record
  counts, and asks which to use. Before anything is applied, public DNS must answer the zone's own nameservers; if
  not, it shows both and stops with `--resume` (exit 75). `--email` and `--sandbox` are refused in this mode.
- **Behaviour change:** without `--existing-zone`, `new-site` no longer creates a second zone where a public zone
  for the domain or a parent already exists. It lists them and asks whether to use one or stop; with `--yes` it
  stops and prints the `--existing-zone` argument to pass.
- The mode is recorded as `existing_zone_id` (and `include_www`) in the site root's `terraform.tfvars`.
  `bin/destroy-site` then removes only the site's records, never the zone or its nameservers, without calling
  Namecheap; `--keep-ns` is refused. `bin/deploy` is unchanged.
- `templates/static`: new site roots keep the Namecheap provider and delegation in their own `namecheap.tf`, left out
  in existing-zone mode, so such a root never configures the Namecheap provider. New roots address the zone as
  `module.route53_zone[0]`. Site roots made by earlier releases are not touched. `tests/static-root` tests the
  rendered root in both modes against mocked providers, from `bin/check-modules`.
- `route53-records` and `static-site`: `include_www` (default `true`). `route53-records` moves `www_a` and
  `www_aaaa` to `[0]` with `moved` blocks; an upgrade plans only those moves (checked offline against a v1.17.0
  state).
- `bin/preflight --existing-zone` skips the Namecheap checks; `--config <dir>` checks the state bucket in that
  root's `backend.tfvars`.

## v1.17.0

- Confused-deputy protection on the service roles' trust policies (#65), as AWS documents for each service. **The one
  deliberate change an upgrade plans:** an in-place update to these trust policies, nothing replaced or restarted.
  `trust_policy_source_conditions = false` (on `container-service`, `networking`, `database` and `full-stack`)
  restores the old policies exactly.
  - `container-service`: the **task role** trusts `ecs-tasks.amazonaws.com` only with `aws:SourceAccount` equal to the
    account and `aws:SourceArn` like `arn:aws:ecs:<region>:<account>:*` (AWS doesn't support naming one cluster).
    The execution role keeps its plain trust, since AWS documents no conditions for it; the two no longer share one
    policy document.
  - `networking`: the flow logs role trusts `vpc-flow-logs.amazonaws.com` only for `vpc-flow-log/*` in the account.
  - `database`: the Enhanced Monitoring role trusts `monitoring.rds.amazonaws.com` only for this instance's ARN.
  - Account, region and partition come from ARNs the modules already have (cluster, VPC, DB subnet group), so nothing
    is looked up at plan time. `ec2-host`'s instance and DLM roles are unchanged: EC2 instance roles don't support
    these conditions.
  - `bin/check-compat` now proves both: with the switch off an upgrade plans nothing, and with the default the task
    role's trust policy is the only change.
  - Existing app roots get the protection on their next apply; to hold it back, add the variable and `module "app"`
    argument from `templates/full-stack` and set it false.
- `AGENTS.md`: which sign-in steps work with Claude Code's `!` (`aws sso login`, and `aws login` unless it asks to
  repoint the profile) and which need a real terminal (`aws configure sso`, the Agent Toolkit wizard); a lapsed
  sign-in mid-session shows as every AWS MCP tool answering "Unknown tool".

## v1.16.0

- `container-service` and `full-stack`: opt-in WAF request logging, `waf_logging` (#66). With `create_waf`, the web
  ACL logs to the CloudWatch log group `aws-waf-logs-<name>-alb` (the prefix WAF requires), with the Authorization
  and Cookie headers redacted and, unless `waf_log_all_requests`, only the requests a rule blocked or counted: what
  tuning count mode needs, as AWS advises turning logging on first. `waf_log_retention_days` (30) sets retention;
  `log_kms_key_arn` encrypts it. Output `waf_log_group`. Off by default, so existing stacks plan no change. The
  README gains a WAF section.
- `AGENTS.md`: the Agent Toolkit notes now cover what an expired sign-in looks like (the AWS MCP server fails to start
  with `-32602`, like a missing profile), that `aws login` and `aws configure sso` need a real terminal, that
  `aws login` signs in as whatever account the browser is in, and that an IAM Identity Center profile works with the
  AWS MCP server. AWS's documentation confirms v1.13.0's note that CloudWatch alarms can't publish to a topic under
  the AWS-managed SNS key.

## v1.15.0

- Static sites keep their Terraform root in their own repo's `.devopsfoundry/`, like apps, so the config is committed
  with the site instead of living only in this checkout's untracked `sites/`.
  - `bin/new-site <domain> --config <dir> --module-ref vX.Y.Z` scaffolds the root there, with its modules pinned to
    a release (or `--module-path DIR`) and a `.gitignore` for `.terraform/`. `--config` without either is refused.
  - `bin/deploy --config <dir>` and `bin/destroy-site --config <dir>` read the domain from the root's
    `terraform.tfvars` and initialize a fresh clone first (the root's own `backend.tfvars` wins over the shared one,
    as for apps). `site.env` paths are relative to the directory holding `.devopsfoundry/`, so the committed file
    has no machine paths. `destroy-site --config --purge` deletes the repo's directory, so it refuses `--yes`.
  - The state key is still `devopsfoundry/<domain>/terraform.tfstate`, so an existing root moves without an AWS
    change: the README's "Moving a site root out of `sites/`" has the steps, ending in a no-change plan.
  - The build-freshness check skips `.devopsfoundry/`, whose `.terraform/` changes on every init.
  - Without `--config` nothing changes: `sites/<domain>/` and the domain argument still work. `sites/` is now
    gitignored, as AGENTS.md already said it was.

## v1.14.0

- New `bin/estimate-cost --config <dir>` (#63): the app's monthly on-demand cost from its `app.tfvars` (and its
  `variables.tf` defaults) and AWS's Price List API, read at run time. Fargate vCPU and memory (x86 or ARM), the ALB,
  the NAT gateway, public IPv4 addresses, RDS PostgreSQL (instance, Single- or Multi-AZ, and gp3 storage) and
  ElastiCache Redis, each priced and multiplied out in the script, never by reasoning, as AWS's billing guidance
  requires. A shared platform counts only the guest's own resources. Each price must match its usage type exactly in
  an AWS Region, so lookalikes (Trust Store units, Outposts, extended-support nodes, idle instances) are never
  picked; no price or two different prices stops the estimate instead of guessing. Usage-driven costs (data
  transfer, LCUs, NAT processing, logs, requests) are listed, not priced. Read-only: it calls only the Price List API.
  The plugin's skill and `docs/CONSUMER_PROMPT.md` now use it instead of asking the agent for figures.

## v1.13.0

- Opt-in baseline alarms (#62), following AWS's CloudWatch alarm guidance: 1-minute periods, alarm on 2 of the last 3,
  error rate as a percentage rather than a count, latency at p99 rather than Average, missing data set explicitly.
  Off unless asked, so existing stacks plan no change.
  - `container-service`: `alarm_emails` creates an SNS topic with email subscriptions (each address confirms AWS's
    email) and four alarms on the app's own target group, so they work on a shared ALB too: 5xx rate over
    `alarm_5xx_percent` (5%, quiet minutes under `alarm_min_requests` count as 0%), p99 latency over
    `alarm_p99_seconds` (2s), any unhealthy target, and no healthy target at all (only when `desired_count` > 0).
    `alarm_sns_topic_arns` adds existing topics, or turns the alarms on alone. `alarm_topic_kms_key_arn` encrypts the
    topic with a customer managed key (CloudWatch can't use the AWS-managed SNS key). Outputs `alarm_topic_arn` and
    `alarm_names`.
  - `database`: free storage under `alarm_free_storage_percent` (10%) of `allocated_storage`, CPU over
    `alarm_cpu_percent` (80%) for 15 minutes, and CPU credits under `alarm_cpu_credit_balance` (20) on `db.t*`
    classes, sent to `alarm_sns_topic_arns`; `alarms_enabled` decides when the topic is made in the same apply.
  - `full-stack`: `alarm_emails` and `alarm_sns_topic_arns` turn on both, the database's sharing the service's topic.
    New app roots have the line commented in `app.tfvars`; existing ones copy the variables and `module "app"`
    arguments from `templates/full-stack`. About $0.10 per alarm per month.


- DevOpsFoundry is an agent plugin (#60). `plugins/devopsfoundry` packages a `deploying-with-devopsfoundry` skill in
  the format of AWS's Agent Toolkit for AWS: the deploy workflow, what a person must approve, secrets, costs,
  operating and troubleshooting, loaded by the agent when needed instead of pasting `docs/CONSUMER_PROMPT.md`.
  Install in Claude Code with `/plugin install devopsfoundry --marketplace theJuddson/terraform-aws-devopsfoundry`;
  Codex and Cursor read the same repository (README, "With AI agents"). It passes AWS's plugin spec and marketplace
  validators and Claude Code's `claude plugin validate`. The skill asks for your DevOpsFoundry checkout, since the
  scripts run from there.
- The plugin's hook enforces the approval rules (#61). Before a shell command it asks the person when the command
  skips a plan approval (`bin/...` with `--yes`, `--request-production`, `terraform apply/destroy -auto-approve`,
  apply with `-replace` or `-target`, `terraform state rm/mv/push`), and denies reading `.env` or `site.env` and
  fetching a secret's value. Best-effort, not a security boundary; it fails open on anything it can't parse.
- `bin/check-plugin` validates the plugin as AWS's validator does (skill frontmatter, names, links, manifests) and
  that its version is the newest release; `--fix` sets it. `bin/check-modules` runs it and the hook's tests.


Improvements from a review of AWS's Agent Toolkit for AWS, plus the agent guidance below.

- `container-service` and `full-stack`: opt-in ECS deployment circuit breaker, `deployment_circuit_breaker` (#54). A
  deployment whose tasks keep failing is stopped and rolled back in minutes instead of retrying until ECS gives up.
  Off by default, so existing stacks plan no change; new app roots from `bin/new-app` turn it on (existing roots: add
  the variable and `module "app"` argument from `templates/full-stack`). `bin/deploy-app` and `bin/rotate-secret`
  now check that the deployment they started is the one that settled, so a rolled-back deploy fails with that said,
  instead of reporting "Service stable".
- Secret checks never read a value (#55). `deploy-app`'s check uses `describe-secret` only: the secret exists, isn't
  scheduled for deletion, and has a current version. Nothing in DevOpsFoundry calls `get-secret-value`, so the
  deploying identity no longer needs `secretsmanager:GetSecretValue`.
- `bin/put-secret` tags every secret `Project=devopsfoundry` and `App=<app>` (`--app`, else the name's first
  segment), and takes `--kms-key` to use a customer managed key (#56).
- `bin/email-status` reports whether the sending domain is ready (verified for sending, DKIM, custom MAIL FROM) and
  refuses `--request-production` until it is, since AWS reviews the request against it (#57). The domain is
  `--domain`, else the app's `domain_name`.
- `bin/preflight` tells an expired sign-in (`aws login`, IAM Identity Center) from missing or rejected credentials,
  with the command that fixes each, and notes when the profile uses long-term access keys (#58).
- `organization`: the plan warns, naming each service, before an apply would switch off organization trusted access
  that was turned on outside Terraform (#59). The README explains that `service_access_principals` is authoritative.

- `bin/deploy` sets each file's cache header from its name. Only files with a content hash in their name
  (`index-B4kq9z1x.js`) keep the one-year `immutable` header. Every HTML page is never cached, where before only
  `index.html` was, and other files (`styles.css`, images, `robots.txt`) are revalidated on each request. Until now
  those were cached for a year, so returning visitors could keep an old stylesheet or page after a deploy.
  Unhashed files are re-uploaded on every deploy so an object uploaded under the old header gets the new one.

### Agent guidance

- `AGENTS.md` (imported by `CLAUDE.md`): rules for AI agents that use or change DevOpsFoundry, covering what a person
  must approve, secrets, upgrade safety and checks. It ends with AWS's Agent Toolkit rules (Apache-2.0, attributed in
  `NOTICE`), with where DevOpsFoundry's rules take precedence. The README's new "With AI agents" section points to
  AWS's Agent Toolkit setup. `docs/CONSUMER_PROMPT.md` is brought up to date: plans shown before applying,
  `put-secret`, `VERIFY_SCRIPT`, `email-status`, `--module-ref`, shared platforms.
- `AGENTS.md` gains "Setting up the AWS Agent Toolkit": AWS CLI 2.35.9 or later, the two steps a person runs, us-east-1
  only, a named profile with `AWS_MCP_PROXY_PROFILES`, and how to check the install.

## v1.10.2

- `ec2-host` no longer strips the data volume's `dlm-snapshot` tag. The provider reads the instance's `volume_tags`
  back from every attached volume, data volume included, so each apply planned to remove the tag the snapshot
  policy selects on, which would silently stop the daily snapshots. `volume_tags` now tags the root volume at
  launch only (`ignore_changes`). Existing hosts see no plan change.

## v1.10.1

- App scripts work in a fresh clone or a moved app repo (#45). `deploy-app`, `destroy-app`, `release-nameservers`,
  `rotate-secret` and `email-status --config` run `terraform init` first when the app root has no `.terraform`
  (it's gitignored), with the app's own `backend.tfvars` if it has one, else the shared one, as `new-app` does.
  An app that is already initialized is not initialized again.

## v1.10.0

- Access for other people, two ways. Both need Terraform 1.9 or later.
  - **Their own account (recommended when a project needs a real boundary).** New `organization` module: an AWS
    Organization run from the account it's applied in, with member accounts, optional organizational units, and
    `OrganizationAccountAccessRole` ARNs for building inside each member. Accounts are never destroyed by Terraform.
    New `identity-center` module: IAM Identity Center users, groups, permission sets and account assignments, so
    people sign in with AWS's own portal and MFA and get rights in named accounts only.
  - **A tag boundary in a shared account.** New `project-access` module: a role limited to resources tagged with
    the project (SSM shells and commands on its instances, its log groups, ECS and ECR reads, optional Cost Explorer),
    no tagging rights, MFA to assume, and an optional IAM user that can only assume it. Its README lists what a tag
    boundary can't hide.

## v1.9.0

- Secret rotation (#22). New `bin/rotate-secret --config <dir> redis|smtp` replaces an app's Redis auth token or
  SES SMTP password without a failed request: it publishes the new credential while the old one still works,
  forces an ECS deployment and waits for it, then retires the old one. Each apply is planned and refused if it
  changes anything else, and `app.tfvars` records progress so a re-run after a failure carries on.
  - `cache`: new `auth_token_generation` (bumping it makes a new token) and `auth_token_update_strategy`
    (`ROTATE` keeps the old token valid, `SET` retires it), and an `auth_token_rotation` output. The token output
    now waits for the replication group, so the secret never holds a token Redis doesn't accept yet.
  - `email`: two SMTP key slots. New `smtp_active_key` (`a`/`b`, the key in the secret) and `smtp_standby_key`
    (`none`, `active` or `inactive`), and an `smtp_keys` output. A `moved` block makes the existing key slot `a`.
  - `full-stack` passes them through as `cache_auth_token_generation`, `cache_auth_token_update_strategy`,
    `smtp_active_key` and `smtp_standby_key`. Existing app roots: add those variables and `module "app"`
    arguments from `templates/full-stack` to rotate.
  - Upgrading plans no change: the token keeps no keepers at generation 0 and the SMTP key moves in place.
- `bin/preflight` warns about any app Redis or SMTP secret whose current value is older than 90 days
  (`DF_SECRET_MAX_AGE_DAYS`), with the command to rotate it. It never reads secret values.

## v1.8.0

- Email: DMARC reports sent to another domain (#26). Receivers only send aggregate reports to a `dmarc_rua_email`
  on another domain once that domain publishes `<sender>._report._dmarc.<report domain> TXT "v=DMARC1"`
  (RFC 7489 7.1). New `dmarc_report_zone_id` on `email` and `full-stack` creates it in that zone; without it
  nothing changes and the new `dmarc_report_authorization` output gives the record to add. A parent or subdomain of
  the sender counts as the same domain. Existing app roots: add the variable, the `module "app"` argument and the
  output from `templates/full-stack` to use them.
- New `bin/email-status` (#25): whether SES in a region has production access, a review pending, a denial, or is
  still in the sandbox, plus an app's DMARC report record. `--request-production --website-url URL --use-case
  TEXT` asks AWS for production access (TRANSACTIONAL); it asks first unless `--yes`, and only sends from the
  sandbox. `new-app --enable-email` ends with the same report, and `bin/preflight` shows the SES status.
- Tests for `acm-cert`, `namecheap-ns`, `route53-zone` and `static-site` (#23): the certificate's names and DNS
  validation, the nameservers sent to Namecheap, validation records deduplicated per name, and the site bucket
  readable only by its own distribution through origin access control.

## v1.7.1

- `bin/check-readme-pins` fails CI when the root README's `?ref=` or `--module-ref` examples pin an older release
  than the newest in `CHANGELOG.md` (#24); `--fix` bumps them. The README pinned v1.6.0 after v1.7.0 shipped.

## v1.7.0

- `bin/deploy` refuses to upload a stale static build (#43). Without a `BUILD_CMD`, it compares the newest file in
  `BUILD_DIR` with its source (`SRC_DIR`, else `BUILD_DIR`'s parent, skipping `.git` and `node_modules`) and any
  new `BUILD_INPUTS` paths, and stops before uploading if a source file is newer, naming it. `--allow-stale` deploys
  anyway; `SRC_DIR` = `BUILD_DIR` marks a hand-written site with no build. A passing check is printed, and
  uncommitted source changes are warned about. The newest build file, not the oldest, marks the last build:
  builds often copy static assets with their original times.
- `deploy-app` tags an image built with uncommitted changes to tracked files `git-<sha>-dirty`, with a warning.
- Fix: `release-nameservers` left a blank line between every line of the `manage_nameservers` variable it adds.

## v1.6.0

- Shared platforms can be renamed (#30). `full-stack` takes an opt-in `platform_name`: the host then publishes a
  platform descriptor, the SSM parameter `/devopsfoundry/platform/<platform_name>`, holding its VPC, subnet, ALB
  security group, ALB and cluster IDs. `shared-platform` reads it before falling back to naming conventions, so
  guests can switch to `shared_platform = "<platform_name>"` with no plan changes and nothing in AWS renamed or
  replaced. A malformed descriptor stops the plan before any lookup. See *Renaming a shared platform* in the
  README. Off by default: existing stacks plan no changes. Guests now read `/devopsfoundry/platform` at plan,
  which needs `ssm:GetParametersByPath` on that path.
- `container-service` outputs `alb_arn`; `shared-platform` outputs `platform_source` (`descriptor` or `naming`);
  `full-stack` outputs `platform_descriptor_name`.
- `templates/full-stack` exposes `platform_name`.

## v1.5.1

- Fix: `bin/release-nameservers` on app roots scaffolded before v1.5.0. Their `main.tf` doesn't pass
  `manage_nameservers` to the module, so setting it in `app.tfvars` did nothing and the next apply recreated the
  Namecheap record. The script now adds the variable and argument (default `true`, so nothing changes yet), checks
  offline with `terraform validate` that the app's module accepts it, and only then touches state. A module older than
  v1.2.5 is refused with the files restored. A literal `manage_nameservers = false` in `main.tf` counts as released.
- Fix: `release-nameservers`, the `deploy-app` guard and `destroy-app` now recognise states not applied since v1.2.5,
  whose Namecheap record and zone still have their unindexed addresses (`module.app.module.namecheap_ns...` rather
  than `namecheap_ns[0]`). Before, `release-nameservers` reported such apps as having nothing to release.

## v1.5.0

- CLI:
  - `bin/release-nameservers --config DIR` (#35): once a domain answers only with its Route53 nameservers, it
    removes the Namecheap record from Terraform state and then sets `manage_nameservers = false` (the other
    order would delete the delegation). `new-app` runs it after provisioning, so `deploy-app` never calls
    Namecheap or needs a whitelisted IP. For an existing app, run it once. `deploy-app` refuses a hand-set
    `manage_nameservers = false` while the record is still in state, and `destroy-app` re-adopts a released
    record so it still reverts the delegation (unless `--keep-ns`).
  - `bin/put-secret NAME [--env ENV_NAME]` (#27): stores a secret from a hidden prompt or stdin, passing it to the
    AWS CLI on stdin so it never reaches argv or shell history; creates the secret or adds a version, and prints
    the ARN or the `app.tfvars` line.
  - `deploy-app` checks every secret in `app.tfvars` before building (#28): it must exist, not be scheduled for
    deletion, and have a non-empty value. Values are never printed.
  - `new-app` plans each phase, shows a summary, asks before applying (unless `--yes`) and applies exactly the
    reviewed plan (#29). `--plan-only` applies nothing; on a new app only phase 1a can be planned exactly.
  - `terraform init` in `new-app` and `new-site` retries network errors (#32), not configuration errors.
- `container-service` and `full-stack`: `cpu_architecture` (`X86_64` default, or `ARM64` for Graviton) and a
  `cpu_architecture` output (#31). `deploy-app` builds `linux/arm64` or `linux/amd64` to match.
- The `new-app` scaffold exposes `manage_nameservers` and `cpu_architecture`, and ignores `*.tfplan`.
- `tests/cli` tests the `bin/` scripts against stub `aws`, `terraform` and `docker` commands; `bin/check-modules`
  (and so CI) runs them.

## v1.4.0

- New opt-in settings, all off by default, so existing plans are unchanged:
  - `container-service`: ALB access logs (#17). `alb_access_logs` writes them to a private, SSE-S3 encrypted
    bucket `<name>-alb-logs-<account>` with TLS-only access and a lifecycle expiry
    (`alb_access_logs_retention_days`, default 90), or to an existing bucket named in `alb_access_logs_bucket`.
  - Customer managed KMS keys (#19): `cache` `kms_key_arn` (setting it on an existing cache replaces it),
    `container-service` `log_kms_key_arn` and `secrets_kms_key_arns` (grants the task execution role
    `kms:Decrypt`), `email` `kms_key_arn` and `networking` `flow_log_kms_key_arn`. Keys must be key ARNs, not
    aliases.
  - `database`: Postgres slow-query logging (#20). `log_min_duration_ms` creates a parameter group for the engine's
    major version; an existing instance picks it up at its next reboot.
- New module `route53-zone-security` (#21): DNSSEC signing (an ECC_NIST_P256 KMS key, a key-signing key, and the
  DS record as an output) and DNS query logging for a hosted zone, in us-east-1. Turning DNSSEC on and off needs
  registrar steps in a set order: see `docs/dnssec.md`.
- `full-stack` exposes them: `alb_access_logs`, `alb_access_logs_bucket`, `alb_access_logs_retention_days`,
  `kms_key_arn` (one key for Redis, the Redis and SMTP secrets, the app's logs and flow logs),
  `db_log_min_duration_ms`, `enable_dnssec`, `enable_dns_query_logging` and `dns_query_log_retention_days`, plus
  outputs `dnssec_ds_record`, `dnssec_ds_record_fields` and `dns_query_log_group_name`. DNSSEC and query logging
  apply only to a zone the stack created, never one named in `existing_zone_name`. The `new-app` scaffold
  includes them.

## v1.3.1

- Fix (#34): a guest app on a shared platform built without a NAT gateway put its tasks in the host's private
  subnets, which have no route out, so they never started and `deploy-app` failed only after its 20-minute timeout.
  The plan now fails instead, saying to set `tasks_in_public_subnets = true` as the host does (or give the host a
  NAT gateway).
  - `shared-platform` checks the host's private route tables for a default route, takes a new
    `tasks_in_public_subnets` input (default `false`) and outputs `private_subnets_have_egress`.
  - `full-stack` passes `tasks_in_public_subnets` to it.
- No change for guests on a host with a NAT gateway. Deploying a guest now also needs `ec2:DescribeRouteTables`.

## v1.3.0

- New opt-in settings, all off by default, so existing plans are unchanged:
  - `networking`: `enable_flow_logs` sends VPC flow logs to a CloudWatch log group with its own delivery role;
    `flow_log_traffic_type` (`ACCEPT`, `REJECT` or `ALL`) and `flow_log_retention_days` tune it. New output
    `flow_log_group_name`.
  - `container-service`: `container_insights` and `alb_deletion_protection`.
  - `database`: `performance_insights_enabled` (free 7-day retention), `monitoring_interval` for enhanced monitoring
    (creates the monitoring role), and `iam_database_authentication_enabled`.
  - `cache`: `num_cache_clusters`; 2 or more adds replicas with Multi-AZ automatic failover.
  - `full-stack` passes them all through: `enable_flow_logs`, `flow_log_traffic_type`, `flow_log_retention_days`,
    `container_insights`, `alb_deletion_protection`, `db_performance_insights_enabled`, `db_monitoring_interval`,
    `db_iam_database_authentication_enabled` and `cache_num_cache_clusters`.
- Opt-in WAF on the ALB (`container-service`, passed through by `full-stack` and the `new-app` template):
  - `create_waf` creates a regional web ACL with a per-IP rate limit (`waf_rate_limit`, default 2000 requests per
    5 minutes) and AWS managed rule groups (`waf_managed_rule_groups`, default IP reputation, core rule set and
    known bad inputs), and attaches it to the ALB. About $5/month + $1/rule + $0.60 per million requests.
  - `waf_count_only` counts matches without blocking, for a safe first rollout on a live ALB; `waf_rule_overrides`
    counts individual managed rules instead of blocking them.
  - `waf_web_acl_arn` attaches an existing web ACL instead.
  - All are ignored in shared-platform mode: set them on the platform that owns the ALB and every guest app is
    covered. New output `waf_web_acl_arn`.
- `database` and `cache` have tests.
- The remaining accepted checkov findings are tracked as GitHub issues.

## v1.2.8

- Documentation only. Module READMEs show the Terraform Registry source with `version = "~> 1.2"` instead of a git
  source pinned to v1.2.1, and the main README's git examples pin v1.2.7. No module changes.

## v1.2.7

- Inputs that used to fail only at apply, or publish a broken record, now fail at plan:
  - `email`: `dmarc_policy` must be `none`, `quarantine` or `reject` (any case), `dmarc_rua_email` must be an email
    address, and `mail_from_subdomain` must be empty or DNS labels.
  - `kms-key`: `deletion_window_in_days` must be a whole number from 7 to 30, `rotation_period_in_days` from 90 to 2560.
  - `container-service`: `create_alb = false` needs `existing_alb_dns_name`, `existing_alb_zone_id` and
    `existing_https_listener_arn`; `create_cluster = false` needs `existing_cluster_arn` and `existing_cluster_name`.
- No resource changes for valid inputs. A plan that now fails had a value AWS would reject or that produced an invalid
  DMARC record.

## v1.2.6

- `container-service`, `kms-key`, `shared-filesystem` and `task-runner` no longer use `data.aws_region.current.name`,
  which aws provider 6.x deprecates. They read the region in a way that works on both 5.x and 6.x, so the minimum
  provider versions are unchanged. No resource changes.

## v1.2.5

- `full-stack` gains `manage_nameservers` (default `true`, no change for existing callers). Set it `false` once the
  Namecheap delegation is in place, so plans and deploys stop calling the Namecheap API and no longer need a
  whitelisted IP. The `namecheap` provider must still be passed in and its env vars set, but it makes no API calls.
  On an existing stack, run this once before the first apply with it `false`, or Terraform deletes the delegation:

  ```sh
  terraform state rm 'module.app.module.namecheap_ns[0].namecheap_domain_records.ns'
  ```

## v1.2.4

- Every module declares `required_version = ">= 1.7.0"` and minimum provider versions. The twelve modules that had
  none now state the floor they already needed: aws `>= 5.0` (`>= 5.60` for `container-service` and `full-stack`,
  which already required it through `ecr-repository`), namecheap `>= 2.1.0`, random `>= 3.0`. No resource changes.
- tflint warnings now fail CI for every module, not only the ones added in v1.2.0.

## v1.2.3

- README links to modules and docs are absolute GitHub URLs, so they work on the Terraform Registry page.

## v1.2.2

- Same code as v1.2.1; the tag was created on the v1.2.1 commit by mistake.

## v1.2.1

- The repository is renamed `terraform-aws-devopsfoundry` for the Terraform Registry
  (`theJuddson/devopsfoundry/aws//modules/<name>`). GitHub redirects the old URL; update pins when convenient.
- An empty root module, which the registry requires.
- README leads with the modules; the CLI is documented as clone-and-run.
- `bin/new-app --module-ref` writes the new repository URL.

## v1.2.0

- Apache-2.0 license, NOTICE, SECURITY, CONTRIBUTING, provenance notes.
- `backend.tfvars` is no longer tracked: copy `backend.tfvars.example`. **After pulling this change, restore your
  local `backend.tfvars`** (git deletes the previously tracked copy).
- `bin/preflight` checks the AWS account only when `DF_EXPECTED_AWS_ACCOUNT` is set.
- READMEs with terraform-docs tables for every module.
- New modules: `object-store`, `kms-key`, `shared-filesystem`, `task-runner`, `ecr-repository`, `ec2-host`,
  `budget-alarm`, each with an example under `examples/`.
- `container-service` builds its ECR repository through `ecr-repository`; `moved` blocks keep existing stacks
  unchanged.
- `bin/check-modules`, `bin/check-compat` and a CI workflow; `bin/soci-index` and `docs/soci.md`.

## v1.1.0

- Existing-zone mode (`--existing-zone`) and app-owned state (`--backend-config`) for `new-app`.
- Outputs for companion stacks: database endpoint and secret, RDS and task security groups, subnets.

## v1.0.0

- Static sites (S3 + CloudFront + ACM + Route53 with Namecheap delegation) and container apps (ECS Fargate behind an
  HTTPS ALB, optional RDS, Redis and SES), shared-platform mode, optional NAT gateway, `VERIFY_SCRIPT` for deploys.

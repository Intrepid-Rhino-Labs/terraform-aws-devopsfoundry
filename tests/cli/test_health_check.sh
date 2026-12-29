# shellcheck shell=bash
# Once the rollout is stable, deploy-app runs VERIFY_SCRIPT, or asks the service for its
# health path when app.env sets no script. Either one failing fails the deploy. The health
# path may answer 200 or any status the app's load balancer accepts (health_check_matcher).

URL=https://api.example.com/healthz

# health_app [app.env lines...]: an initialized app root whose rollout succeeds.
# The health check answers from $TMP/codes, one status a line, the last one repeated;
# "none" is a request that never got an answer.
health_app() {
  APP="$TMP/app/.devopsfoundry"; mkdir -p "$APP/.terraform/modules"
  touch "$APP/.terraform/terraform.tfstate" "$APP/.terraform/modules/modules.json" "$APP/main.tf" "$TMP/app/Dockerfile"
  printf 'domain_name = "example.com"\n' > "$APP/app.tfvars"
  printf '%s\n' "$@" > "$APP/app.env"
  stub terraform 'case "$*" in
  *"output -raw cpu_architecture"*) echo X86_64 ;;
  *"output -raw ecr_repository_url"*) echo 123456789012.dkr.ecr.us-east-1.amazonaws.com/demo ;;
  *"output -raw service_url"*) echo https://api.example.com ;;
  *"output -raw health_check_path"*) echo /healthz ;;
  *"output -raw"*) echo demo ;;
  *" show -json"*) cat "$(dirname "$CALLS")/state.json" 2>/dev/null ;;
esac; exit 0'
  stub git 'case "$*" in *"rev-parse --short HEAD"*) echo abc1234 ;; esac; exit 0'
  stub aws "case \"\$*\" in
  *'ecs update-service'*) echo ecs-svc/new ;;
  *'ecs describe-services'*) printf '%s\t%s\n' ecs-svc/new COMPLETED ;;
esac; exit 0"
  stub curl "code=\$(head -1 '$TMP/codes'); [[ \$(wc -l < '$TMP/codes') -le 1 ]] || sed -i.bak 1d '$TMP/codes'
[[ \$code != none ]] || { printf 000; exit 6; }
printf %s \"\$code\""
}
# matcher <codes>: the app's target group in the state accepts these. Another one accepts 418.
matcher() {
  jq -n --arg m "$1" 'def group($address; $matcher): {address: $address, type: "aws_lb_target_group", values: {health_check: [{matcher: $matcher}]}};
    {values: {root_module: {resources: [group("aws_lb_target_group.other"; "418")], child_modules: [{address: "module.app", child_modules: [
      {address: "module.app.module.container_service", resources: [group("module.app.module.container_service.aws_lb_target_group.app"; $m)]}]}]}}}' > "$TMP/state.json"
}
answers() { printf '%s\n' "$@" > "$TMP/codes"; }
verify_script() { printf 'echo "verify $1" >> "$CALLS"\nexit %s\n' "$1" > "$TMP/app/verify.sh"; }
deploy() { RC=0; OUT="$("$DF/bin/deploy-app" --config "$APP" --yes 2>&1)" || RC=$?; }

t_a_failed_health_check_fails_the_deploy_and_is_named() {
  health_app; answers 503
  deploy
  [[ "$RC" != 0 ]] || fail "a 503 at the health path must fail the deploy: $OUT"
  assert_contains "$OUT" "Health check failed: $URL answered 503"
  assert_not_contains "$OUT" "Deployed"
}

t_a_health_check_with_no_answer_fails_the_deploy() {
  health_app; answers none
  deploy
  [[ "$RC" != 0 ]] || fail "no answer at the health path must fail the deploy: $OUT"
  assert_contains "$OUT" "Health check failed: $URL gave no answer"
  assert_not_contains "$OUT" "Deployed"
}

# An app whose health path can't answer from outside sets VERIFY_SCRIPT to deploy.
t_a_verify_script_is_the_check_and_the_health_path_is_not_requested() {
  health_app 'VERIFY_SCRIPT="verify.sh"'; verify_script 0; answers 503
  deploy
  [[ "$RC" == 0 ]] || fail "a passing VERIFY_SCRIPT must pass the deploy: $OUT"
  assert_called "^verify https://api.example.com$"
  assert_not_called "^curl"
}

t_a_status_the_load_balancer_accepts_passes() {
  local case
  for case in "200-399 302" "200,401 401" "200,300-302 301"; do
    health_app; matcher "${case% *}"; answers "${case#* }"
    deploy
    [[ "$RC" == 0 ]] || fail "${case#* } must pass where the load balancer accepts ${case% *}: $OUT"
  done
}

t_a_status_the_load_balancer_refuses_fails_and_names_what_it_accepts() {
  local case
  for case in "200-399 503" "200,401 302" "200-299 418"; do
    health_app; matcher "${case% *}"; answers "${case#* }"
    deploy
    [[ "$RC" != 0 ]] || fail "${case#* } must fail where the load balancer accepts ${case% *}: $OUT"
    assert_contains "$OUT" "Health check failed: $URL answered ${case#* }, not ${case% *}"
  done
}

t_a_failed_verify_script_fails_the_deploy() {
  health_app 'VERIFY_SCRIPT="verify.sh"'; verify_script 1; answers 200
  deploy
  [[ "$RC" != 0 ]] || fail "a failed VERIFY_SCRIPT must fail the deploy: $OUT"
  assert_called "^verify https://api.example.com$"
  assert_contains "$OUT" "Verification FAILED"
}

t_a_healthy_service_deploys() {
  health_app; answers 200
  deploy
  [[ "$RC" == 0 ]] || fail "a 200 must pass: $OUT"
  assert_contains "$OUT" "Deployed"
}

# The first deploy's hostname can be minutes old.
t_a_first_request_that_fails_is_tried_again() {
  health_app; answers none 503 200
  deploy
  [[ "$RC" == 0 ]] || fail "a service that answers 200 on the third request must pass: $OUT"
  assert_contains "$OUT" "Deployed"
}

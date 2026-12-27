# shellcheck shell=bash
# deploy-app asks the service for its health path once the rollout is stable. Any
# answer but 200 fails the deploy, with or without a VERIFY_SCRIPT in app.env.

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

t_a_passing_verify_script_does_not_hide_a_failed_health_check() {
  health_app 'VERIFY_SCRIPT="verify.sh"'; verify_script 0; answers 503
  deploy
  [[ "$RC" != 0 ]] || fail "a 503 must fail the deploy when VERIFY_SCRIPT is set too: $OUT"
  assert_contains "$OUT" "Health check failed: $URL answered 503"
  assert_not_contains "$OUT" "Deployed"
}

t_a_failed_verify_script_fails_a_deploy_whose_health_check_passed() {
  health_app 'VERIFY_SCRIPT="verify.sh"'; verify_script 1; answers 200
  deploy
  [[ "$RC" != 0 ]] || fail "a failed VERIFY_SCRIPT must fail the deploy: $OUT"
  assert_called "^verify https://api.example.com$"
  assert_contains "$OUT" "Verification FAILED"
}

t_a_healthy_service_deploys_with_and_without_a_verify_script() {
  health_app; answers 200
  deploy
  [[ "$RC" == 0 ]] || fail "a 200 must pass: $OUT"
  assert_contains "$OUT" "Deployed"
  health_app 'VERIFY_SCRIPT="verify.sh"'; verify_script 0
  deploy
  [[ "$RC" == 0 ]] || fail "a 200 and a passing VERIFY_SCRIPT must pass: $OUT"
  assert_called "^verify https://api.example.com$"
}

# The first deploy's hostname can be minutes old.
t_a_first_request_that_fails_is_tried_again() {
  health_app; answers none 503 200
  deploy
  [[ "$RC" == 0 ]] || fail "a service that answers 200 on the third request must pass: $OUT"
  assert_contains "$OUT" "Deployed"
}

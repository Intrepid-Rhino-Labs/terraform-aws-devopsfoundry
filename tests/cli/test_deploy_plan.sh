# shellcheck shell=bash
# deploy-app shows Terraform's plan before it asks, and a yes applies that saved plan.
# With --yes it asks nothing, and applies the plan it printed.

ECR=123456789012.dkr.ecr.us-east-1.amazonaws.com/demo

# plan_app [app.env lines...]: an initialized app root and a terraform that behaves like
# the real one. Every plan gets a number, printed and saved in its -out file. Applying a
# saved plan applies that number, and fails when the state changed after the plan was made.
# apply -auto-approve makes a plan of its own. $TMP/applied holds the number applied.
plan_app() {
  APP="$TMP/app/.devopsfoundry"; mkdir -p "$APP/.terraform/modules"
  touch "$APP/.terraform/terraform.tfstate" "$APP/.terraform/modules/modules.json" "$APP/main.tf" "$TMP/app/Dockerfile"
  cp "$DF/templates/full-stack/variables.tf" "$APP/variables.tf"
  printf 'domain_name = "example.com"\n' > "$APP/app.tfvars"
  printf '%s\n' "$@" > "$APP/app.env"
  echo 1 > "$TMP/state"; echo 0 > "$TMP/plans"
  stub terraform "
new_plan() {
  n=\$((\$(cat '$TMP/plans') + 1)); echo \$n > '$TMP/plans'
  echo \"  # module.app.aws_ecs_service.app will be updated in-place\"; echo \"Plan \$n: 0 to add, 1 to change, 0 to destroy.\"
}
last=\"\${!#}\"
case \"\$*\" in
  *'output -raw cpu_architecture'*) echo X86_64 ;;
  *'output -raw ecr_repository_url'*) echo $ECR ;;
  *'output -raw service_url'*) echo https://api.example.com ;;
  *'output -raw'*) echo demo ;;
  *' plan '*)
    [[ ! -f '$TMP/plan-fails' ]] || { echo 'Error: Invalid value for variable' >&2; exit 1; }
    new_plan
    for a in \"\$@\"; do case \"\$a\" in -out=*) echo \"\$n \$(cat '$TMP/state')\" > \"\${a#-out=}\"; echo \"\${a#-out=}\" > '$TMP/plan-file' ;; esac; done ;;
  *' apply '*-auto-approve*) new_plan; echo \$n > '$TMP/applied' ;;
  *' apply '*)
    read -r n made_at < \"\$last\"
    [[ \$made_at == \$(cat '$TMP/state') ]] || { echo 'Error: Saved plan is stale' >&2; exit 1; }
    echo \$n > '$TMP/applied' ;;
esac; exit 0"
  stub git 'case "$*" in *"rev-parse --short HEAD"*) echo abc1234 ;; esac; exit 0'
  stub curl 'echo 200'
  stub aws "case \"\$*\" in
  *'ecs update-service'*) echo ecs-svc/new ;;
  *'ecs describe-services'*) printf '%s\t%s\n' ecs-svc/new COMPLETED ;;
  *'ecs describe-task-definition'*) echo $ECR:git-abc1234 ;;
esac; exit 0"
}
another_deploy_lands_during_the_build() { stub docker "case \"\$1\" in build) echo 2 > '$TMP/state' ;; esac; exit 0"; }
# answer <text piped to stdin> [args...]
answer() { local text="$1"; shift; RC=0; OUT="$(printf '%s' "$text" | "$DF/bin/deploy-app" --config "$APP" "$@" 2>&1)" || RC=$?; }
nothing_changed() {
  [[ ! -e "$TMP/applied" ]] || fail "nothing may be applied"
  assert_not_called "^docker"
  assert_not_called "update-service"
}

t_a_yes_applies_the_plan_that_was_shown() {
  plan_app
  answer $'y\n'
  [[ "$RC" == 0 ]] || fail "deploy must succeed: $OUT"
  assert_contains "$OUT" "module.app.aws_ecs_service.app will be updated in-place"
  assert_contains "$OUT" "Plan 1:"
  assert_not_contains "$OUT" "Plan 2:"
  [[ "$(cat "$TMP/applied")" == 1 ]] || fail "applied plan $(cat "$TMP/applied"), not the one shown"
  assert_before "^terraform .* plan " "^docker"
}

t_a_no_leaves_everything_as_it_was_after_showing_the_plan() {
  plan_app
  answer $'n\n'
  [[ "$RC" == 0 ]] || fail "a no is not an error: $OUT"
  assert_contains "$OUT" "Plan 1:"
  assert_contains "$OUT" "Aborted"
  nothing_changed
}

t_with_nobody_to_answer_it_shows_the_plan_and_changes_nothing() {
  plan_app
  answer ''
  [[ "$RC" != 0 ]] || fail "a deploy nobody approved must not look like a success"
  assert_contains "$OUT" "Plan 1:"
  assert_contains "$OUT" "No answer"
  nothing_changed
}

t_a_plan_that_fails_stops_before_the_question() {
  plan_app; touch "$TMP/plan-fails"
  answer $'y\n'
  [[ "$RC" != 0 ]] || fail "a failed plan must stop the deploy"
  assert_contains "$OUT" "Invalid value for variable"
  nothing_changed
}

# The image takes minutes to build. Terraform refuses the approved plan if the state
# changed in between, and a new plan would need a new yes.
t_an_approved_plan_that_went_stale_is_not_replaced_by_another() {
  plan_app; another_deploy_lands_during_the_build
  answer $'y\n'
  [[ "$RC" != 0 ]] || fail "a stale plan must fail the deploy: $OUT"
  [[ ! -e "$TMP/applied" ]] || fail "nothing may be applied"
  assert_contains "$OUT" "run deploy-app again"
  assert_not_called "update-service"
}

t_yes_flag_asks_nothing_and_applies_the_plan_it_printed() {
  plan_app
  answer '' --yes
  [[ "$RC" == 0 ]] || fail "--yes must deploy with no terminal: $OUT"
  assert_not_contains "$OUT" "No answer"
  assert_contains "$OUT" "Plan $(cat "$TMP/applied"):"
  assert_called "update-service"
}

t_yes_flag_deploys_when_another_deploy_lands_during_the_build() {
  plan_app; another_deploy_lands_during_the_build
  answer '' --yes
  [[ "$RC" == 0 ]] || fail "--yes must plan after the build, as CI relies on: $OUT"
  assert_contains "$OUT" "Plan $(cat "$TMP/applied"):"
}

t_with_image_pin_sha_the_approved_plan_names_the_image() {
  plan_app 'IMAGE_PIN="sha"'
  answer $'y\n'
  [[ "$RC" == 0 ]] || fail "deploy must succeed: $OUT"
  assert_contains "$OUT" "Plan 1:"
  assert_called "^terraform .* plan .*-var container_image=$ECR:git-abc1234( |$)"
  [[ "$(cat "$TMP/applied")" == 1 ]] || fail "applied plan $(cat "$TMP/applied"), not the one shown"
}

# A saved plan holds secret values.
t_the_saved_plan_is_deleted_after_a_yes_and_after_a_no() {
  local text
  for text in $'y\n' $'n\n'; do
    plan_app
    answer "$text"
    [[ -s "$TMP/plan-file" ]] || fail "the plan must be saved: $OUT"
    [[ ! -e "$(cat "$TMP/plan-file")" ]] || fail "$(cat "$TMP/plan-file") was left behind"
    [[ "$(cat "$TMP/plan-file")" != "$APP"/* ]] || fail "the plan must stay out of the app root"
  done
}

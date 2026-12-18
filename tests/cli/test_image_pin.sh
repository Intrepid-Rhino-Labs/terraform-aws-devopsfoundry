# shellcheck shell=bash
# deploy-app with IMAGE_PIN=sha names the git-<sha> image in the task definition
# instead of pulling :latest, keeps it in image.auto.tfvars, and deploys an
# earlier image with --image without building (#64).

ECR=123456789012.dkr.ecr.us-east-1.amazonaws.com/demo

# pin_app [app.env lines...]: an initialized app root whose variables.tf
# declares container_image, with the given app.env.
pin_app() {
  APP="$TMP/app/.devopsfoundry"; mkdir -p "$APP/.terraform/modules"
  touch "$APP/.terraform/terraform.tfstate" "$APP/.terraform/modules/modules.json" "$APP/main.tf" "$TMP/app/Dockerfile"
  cp "$DF/templates/full-stack/variables.tf" "$APP/variables.tf"
  printf 'domain_name = "example.com"\n' > "$APP/app.tfvars"
  printf '%s\n' "$@" > "$APP/app.env"
  stub terraform "case \"\$*\" in
  *'output -raw cpu_architecture'*) echo X86_64 ;;
  *'output -raw ecr_repository_url'*) echo $ECR ;;
  *'output -raw ecs_cluster_name'*) echo demo-cluster ;;
  *'output -raw ecs_service_name'*) echo demo-svc ;;
  *'output -raw log_group'*) echo /ecs/demo ;;
  *'output -raw'*) echo x ;;
esac; exit 0"
  stub git "case \"\$*\" in *'rev-parse --short HEAD'*) echo abc1234 ;; esac; exit 0"
  stub curl 'echo 200'
}

# ecs_after_apply <primary id after the apply> <rolloutState> <image of its task definition>
# The PRIMARY deployment is ecs-svc/old until terraform apply has run, and
# ecs-svc/forced once deploy-app forces one.
ecs_after_apply() {
  stub aws "case \"\$*\" in
  *'ecs describe-services'*)
    if grep -q 'ecs update-service' \"\$CALLS\"; then printf '%s\t%s\n' ecs-svc/forced COMPLETED
    elif grep -q '^terraform .*apply' \"\$CALLS\"; then printf '%s\t%s\t%s\n' '$1' '$2' 'arn:td/demo:2'
    else printf '%s\t%s\t%s\n' ecs-svc/old COMPLETED 'arn:td/demo:1'; fi ;;
  *'ecs describe-task-definition'*) printf '%s\n' '$3' ;;
  *'ecs update-service'*) echo ecs-svc/forced ;;
  *'ecr describe-images'*) [[ \"\$*\" == *git-gone* ]] && exit 254; echo '{}' ;;
esac; exit 0"
}

run_deploy() { RC=0; OUT="$("$DF/bin/deploy-app" --config "$APP" --yes "$@" 2>&1)" || RC=$?; }

t_without_image_pin_tasks_still_pull_latest() {
  pin_app 'DOCKERFILE="Dockerfile"'
  ecs_after_apply ecs-svc/forced COMPLETED "$ECR:latest"
  run_deploy
  [[ "$RC" == 0 ]] || fail "deploy must succeed: $OUT"
  assert_not_called "container_image="
  assert_called "ecs update-service .*--force-new-deployment"
  [[ ! -e "$APP/image.auto.tfvars" ]] || fail "IMAGE_PIN=latest must not write a pin"
}

t_image_pin_sha_applies_the_git_sha_image_and_pins_it() {
  pin_app 'IMAGE_PIN="sha"'
  ecs_after_apply ecs-svc/new COMPLETED "$ECR:git-abc1234"
  run_deploy
  [[ "$RC" == 0 ]] || fail "deploy must succeed: $OUT"
  assert_called "^terraform .*apply .*-var container_image=$ECR:git-abc1234"
  assert_before "docker push $ECR:git-abc1234" "^terraform .*apply"
  assert_not_called "force-new-deployment"
  grep -qxF "container_image = \"$ECR:git-abc1234\"" "$APP/image.auto.tfvars" || fail "pin not written: $(cat "$APP/image.auto.tfvars" 2>&1)"
}

t_a_pinned_deploy_that_rolls_back_fails_and_keeps_the_old_pin() {
  pin_app 'IMAGE_PIN="sha"'
  printf 'container_image = "%s"\n' "$ECR:git-0ld0000" > "$APP/image.auto.tfvars"
  ecs_after_apply ecs-svc/rollback COMPLETED "$ECR:git-0ld0000"
  run_deploy
  [[ "$RC" != 0 ]] || fail "a rolled-back deploy must fail"
  assert_contains "$OUT" "rolled the service back"
  grep -qF "git-0ld0000" "$APP/image.auto.tfvars" || fail "a failed deploy must not move the pin"
}

# Same commit again: the task definition doesn't change, so nothing rolls
# unless deploy-app forces it.
t_a_pinned_redeploy_of_the_same_image_forces_a_deployment() {
  pin_app 'IMAGE_PIN="sha"'
  ecs_after_apply ecs-svc/old COMPLETED "$ECR:git-abc1234"
  run_deploy
  [[ "$RC" == 0 ]] || fail "deploy must succeed: $OUT"
  assert_called "ecs update-service .*--force-new-deployment"
}

t_image_deploys_an_existing_image_without_building() {
  pin_app 'IMAGE_PIN="sha"'
  ecs_after_apply ecs-svc/new COMPLETED "$ECR:git-0ld0000"
  run_deploy --image git-0ld0000
  [[ "$RC" == 0 ]] || fail "deploy must succeed: $OUT"
  assert_called "^aws ecr describe-images --repository-name demo --image-ids imageTag=git-0ld0000"
  assert_not_called "^docker"
  assert_called "^terraform .*apply .*-var container_image=$ECR:git-0ld0000"
  grep -qF "git-0ld0000" "$APP/image.auto.tfvars" || fail "pin not written"
}

t_image_refuses_a_tag_ecr_does_not_have() {
  pin_app 'IMAGE_PIN="sha"'
  ecs_after_apply ecs-svc/new COMPLETED "$ECR:git-gone"
  run_deploy --image git-gone
  [[ "$RC" != 0 ]] || fail "a missing image must stop the deploy"
  assert_contains "$OUT" "No image tagged git-gone"
  assert_not_called "apply"
}

t_image_needs_image_pin_sha() {
  pin_app 'DOCKERFILE="Dockerfile"'
  ecs_after_apply ecs-svc/new COMPLETED "$ECR:git-0ld0000"
  run_deploy --image git-0ld0000
  [[ "$RC" != 0 ]] || fail "--image without IMAGE_PIN=sha must fail"
  assert_contains "$OUT" "--image needs IMAGE_PIN=sha"
  assert_not_called "apply"
}

t_image_pin_sha_refuses_a_container_image_set_in_app_tfvars() {
  pin_app 'IMAGE_PIN="sha"'
  printf 'container_image = "public.ecr.aws/nginx/nginx:1.27"\n' >> "$APP/app.tfvars"
  ecs_after_apply ecs-svc/new COMPLETED "$ECR:git-abc1234"
  run_deploy
  [[ "$RC" != 0 ]] || fail "must refuse"
  assert_contains "$OUT" "app.tfvars sets container_image"
  assert_not_called "^docker"
}

t_new_app_roots_pin_by_sha_and_ignore_the_pin_file() {
  grep -qx 'IMAGE_PIN="sha"' "$DF/templates/full-stack/app.env.tmpl" || fail "new roots must default to IMAGE_PIN=sha"
  grep -qx 'image.auto.tfvars' "$DF/templates/full-stack/gitignore.tmpl" || fail "new roots must ignore image.auto.tfvars"
}

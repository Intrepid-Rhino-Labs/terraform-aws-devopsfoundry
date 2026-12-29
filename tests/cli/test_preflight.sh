# shellcheck shell=bash
# preflight tells an expired sign-in from missing or rejected credentials, and
# notes long-term access keys, without ever printing a key (#58).

# sts <exit> <output>: what `aws sts get-caller-identity` answers. configure_list
# is what `aws configure list` prints (masked keys and their source).
sts() {
  printf '%s' "$2" > "$TMP/sts.out"
  printf '%s\n' "${3:-access_key : ****************ABCD     : login            : }" > "$TMP/configure.out"
  stub aws "case \"\$*\" in
  *get-caller-identity*) cat '$TMP/sts.out'; exit $1 ;;
  *'configure list'*) cat '$TMP/configure.out' ;;
esac; exit 0"
}
preflight() {
  printf 'bucket = "b"\n' > "$DF/backend.tfvars"
  OUT="$(AWS_PROFILE=main NAMECHEAP_USER_NAME=u NAMECHEAP_API_USER=u NAMECHEAP_API_KEY=k "$DF/bin/preflight" 2>&1)" || true
}

t_working_credentials_pass() {
  sts 0 111111111111
  preflight
  assert_contains "$OUT" "AWS account: 111111111111"
  assert_not_contains "$OUT" "long-term"
}

t_an_expired_sign_in_says_how_to_renew_it() {
  sts 255 "An error occurred (ExpiredToken) when calling the GetCallerIdentity operation: The security token included in the request is expired"
  preflight
  assert_contains "$OUT" "AWS sign-in for profile main has expired. Run: aws login --profile main"
  assert_not_contains "$OUT" "aws configure"
  assert_contains "$OUT" "hard check"
}

t_an_expired_sso_session_says_how_to_renew_it() {
  sts 255 "Error when retrieving token from sso: Token has expired and refresh failed"
  preflight
  assert_contains "$OUT" "has expired"
  assert_contains "$OUT" "aws sso login --profile main"
}

t_missing_credentials_say_how_to_sign_in() {
  sts 255 "Unable to locate credentials. You can configure credentials by running \"aws login\"."
  preflight
  assert_contains "$OUT" "No AWS credentials for profile main"
}

t_other_rejections_show_aws_s_reason() {
  sts 254 "An error occurred (InvalidClientTokenId) when calling the GetCallerIdentity operation: The security token included in the request is invalid."
  preflight
  assert_contains "$OUT" "AWS rejected the credentials for profile main: An error occurred (InvalidClientTokenId)"
}

t_long_term_keys_are_noted_without_showing_them() {
  sts 0 111111111111 "access_key     ****************WXYZ shared-credentials-file    "
  preflight
  assert_contains "$OUT" "uses long-term access keys"
  assert_not_contains "$OUT" "WXYZ"
}

t_long_term_keys_are_noted_in_the_newer_cli_layout() {
  sts 0 111111111111 "access_key : ****************WXYZ     : shared-credentials-file : ~/.aws/credentials"
  preflight
  assert_contains "$OUT" "uses long-term access keys"
  assert_not_contains "$OUT" "WXYZ"
}

t_short_lived_sign_ins_are_not_noted() {
  sts 0 111111111111 "access_key : ****************ABCD     : sso            : "
  preflight
  assert_not_contains "$OUT" "long-term"
}

t_an_sso_token_that_cannot_be_refreshed_counts_as_expired() {
  sts 255 "Error when retrieving token from sso: Token could not be refreshed"
  preflight
  assert_contains "$OUT" "has expired"
}

# ── --json, for a program to read ──────────────────────
# Sets OUT to stdout alone and CODE to the exit code.
preflight_json() {
  CODE=0
  OUT="$(AWS_PROFILE=main AWS_REGION=us-east-1 "$DF/bin/preflight" --existing-zone --json 2>/dev/null)" || CODE=$?
}
# json <jq filter>: what the one object on stdout holds there.
json() { jq -rs "if length == 1 then .[0] else error(\"not one object\") end | $1" <<<"$OUT" || fail "not one JSON object: $OUT"; }

t_json_is_one_object_with_every_check() {
  sts 0 111111111111
  preflight_json
  [[ "$CODE" == 0 && "$(json .ok)" == true && "$(json .account)" == 111111111111 ]] || fail "got $CODE: $OUT"
  [[ "$(json '[.checks[] | select(.state == "pass") | .check] | join(" ")')" == "aws terraform jq dig curl git sign-in state-bucket" ]] || fail "got: $OUT"
  assert_not_contains "$OUT" $'\033'
}

t_json_says_what_failed_and_exits_1() {
  sts 253 "Unable to locate credentials. You can configure credentials by running \"aws login\"."
  preflight_json
  [[ "$CODE" == 1 && "$(json .ok)" == false && "$(json .account)" == null ]] || fail "got $CODE: $OUT"
  assert_contains "$(json '.checks[] | select(.state == "fail") | .check + ": " + .say')" "sign-in: No AWS credentials for profile main"
}

t_json_keeps_quotes_backslashes_and_new_lines_readable() {
  sts 254 'An error "in quotes" with C:\\path'
  preflight_json
  assert_contains "$(json '.checks[] | select(.state == "fail") | .say')" 'An error "in quotes" with C:\path'
  stub aws "case \"\$*\" in *get-caller-identity*) echo 111111111111 ;; *'sesv2 get-account'*) echo '{\"ProductionAccessEnabled\":false}' ;; esac; exit 0"
  preflight_json
  assert_contains "$(json '.checks[] | select(.check == "email") | .say')" $'To request production access:\n    bin/email-status --region us-east-1 --request-production'
}

t_a_missing_backend_file_is_one_of_the_answers() {
  sts 0 111111111111
  rm "$DF/backend.tfvars"
  preflight_json
  [[ "$CODE" == 1 ]] || fail "got $CODE"
  assert_contains "$(json '.checks[] | select(.check == "state-bucket") | .state + " " + .say')" "fail No backend.tfvars. Copy backend.tfvars.example"
  assert_contains "$(json '.checks[-1].check')" "namecheap"
  OUT="$("$DF/bin/preflight" --existing-zone 2>&1)" && fail "it must exit 1"
  assert_contains "$OUT" "No backend.tfvars"
  assert_contains "$OUT" "Namecheap not checked"
  assert_contains "$OUT" "1 hard check(s) failed"
}

# A program needs the answer most when something is missing.
t_json_needs_no_jq() {
  sts 0 111111111111
  mkdir "$TMP/bin"
  local c; for c in bash dirname awk sed tr head cat; do ln -s "$(command -v "$c")" "$TMP/bin/$c"; done
  CODE=0; OUT="$(PATH="$STUBS:$TMP/bin" "$DF/bin/preflight" --existing-zone --json 2>/dev/null)" || CODE=$?
  [[ "$CODE" == 1 && "$(json '[.checks[] | select(.state == "fail") | .check] | join(" ")')" == jq ]] || fail "got $CODE: $OUT"
}

t_preflight_saves_nothing() {
  sts 0 111111111111
  stub terraform 'echo "CHECKPOINT_DISABLE=${CHECKPOINT_DISABLE:-}" >> "$CALLS"; exit 0'
  local before; before="$(find "$DF" | sort)"
  preflight_json
  [[ "$(find "$DF" | sort)" == "$before" ]] || fail "preflight made: $(find "$DF" -newer "$CALLS")"
  assert_called "^CHECKPOINT_DISABLE=1$"
}

t_the_first_logged_line_makes_the_logs_folder() {
  sts 0 111111111111
  rm -rf "$DF/logs"
  ( DF_SCRIPT_NAME=some-script; source "$DF/lib/common.sh"; log INFO "it ran" )
  assert_contains "$(cat "$DF/logs/devopsfoundry.log")" "| some-script | INFO | account=111111111111 | it ran"
}

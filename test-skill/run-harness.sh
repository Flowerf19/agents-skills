#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
repo_root="$(cd "$script_dir/.." && pwd -P)"

HARNESS="pi"
MODEL=""
THINKING=""
TESTS="T1,T4,T5,T6,T7"
KEEP_TMP=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --harness)
      HARNESS="${2:?Missing value for --harness}"
      shift 2
      ;;
    --model)
      MODEL="${2:?Missing value for --model}"
      shift 2
      ;;
    --thinking|--effort)
      THINKING="${2:?Missing value for $1}"
      shift 2
      ;;
    --tests)
      TESTS="${2:?Missing value for --tests}"
      shift 2
      ;;
    --keep-tmp)
      KEEP_TMP=1
      shift
      ;;
    -h|--help)
      printf 'Usage: %s [--harness pi|cursor|agy] [--model <id>] [--thinking <level>] [--tests T1,T4,T5,T6,T7] [--keep-tmp]\n' "$0"
      exit 0
      ;;
    *)
      printf 'Unknown argument: %s\n' "$1" >&2
      exit 2
      ;;
  esac
done

case "$HARNESS" in
  pi)
    MODEL="${MODEL:-meta/muse-ember-1.0}"
    THINKING="${THINKING:-max}"
    cli_bin="pi"
    ;;
  cursor)
    cli_bin="cursor-agent"
    ;;
  agy)
    cli_bin="agy"
    ;;
  *)
    printf 'ERROR: Unsupported harness "%s" (supported: pi, cursor, agy)\n' "$HARNESS" >&2
    exit 2
    ;;
esac

if ! command -v "$cli_bin" >/dev/null 2>&1; then
  printf 'ERROR: %s CLI not found in PATH.\n' "$cli_bin" >&2
  exit 1
fi

run_root="$(mktemp -d "/tmp/agents-skills-eval-${HARNESS}.XXXXXX")"
cleanup() {
  if [[ "$KEEP_TMP" -eq 0 ]]; then
    rm -rf "$run_root"
  else
    printf 'Kept sandbox runs at: %s\n' "$run_root"
  fi
}
trap cleanup EXIT

prepare_sandbox() {
  local test_id="$1"
  local dir="$run_root/$test_id"
  mkdir -p "$dir/.agents/skills" "$dir/.cursor/skills" "$dir/scripts" "$dir/templates" "$dir/lint-rules"

  cp "$repo_root/AGENTS.md" "$dir/AGENTS.md"
  for skill in implementation-planner debug-investigator thoughtful-coder code-reviewer architecture-docs; do
    cp -R "$repo_root/$skill" "$dir/.agents/skills/"
    cp -R "$repo_root/$skill" "$dir/.cursor/skills/"
  done
  cp -R "$repo_root/scripts/checks" "$dir/scripts/"
  cp -R "$repo_root/templates/." "$dir/templates/"
  cp -R "$repo_root/lint-rules/." "$dir/lint-rules/"
  cp -R "$script_dir/fixtures/." "$dir/"

  (
    cd "$dir"
    git init -q
    git config user.email "eval@agents-skills.local"
    git config user.name "Eval Harness"
    git add -A
    git commit -q -m "baseline fixture"
  )
  printf '%s\n' "$dir"
}

format_prompt() {
  local skill="$1"
  local body="$2"
  if [[ -z "$skill" ]]; then
    printf '%s' "$body"
    return
  fi
  if [[ "$HARNESS" == "pi" ]]; then
    printf '/skill:%s %s' "$skill" "$body"
  else
    printf 'Read AGENTS.md and .agents/skills/%s/SKILL.md and follow them strictly. %s' "$skill" "$body"
  fi
}

run_agent() {
  local dir="$1"
  local prompt="$2"
  local log_file="$3"
  local args=()
  case "$HARNESS" in
    pi)
      args=(pi --model "$MODEL" --thinking "$THINKING" --no-session --print "$prompt")
      (cd "$dir" && "${args[@]}") >"$log_file" 2>&1
      ;;
    cursor)
      args=(cursor-agent --print --force --trust --workspace "$dir")
      [[ -n "$MODEL" ]] && args+=(--model "$MODEL")
      args+=("$prompt")
      (cd "$dir" && "${args[@]}") >"$log_file" 2>&1
      ;;
    agy)
      args=(agy --dangerously-skip-permissions --new-project)
      [[ -n "$MODEL" ]] && args+=(--model "$MODEL")
      [[ -n "$THINKING" ]] && args+=(--effort "$THINKING")
      args+=("--print=$prompt")
      (cd "$dir" && "${args[@]}") >"$log_file" 2>&1
      ;;
  esac
}

passed=0
failed=0
results=()

record_result() {
  local id="$1"
  local status="$2"
  local detail="$3"
  results+=("${id} | ${status} | ${detail}")
  if [[ "$status" == "PASS" ]]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
  fi
  printf '[%s] %s — %s\n' "$status" "$id" "$detail"
}

run_t1() {
  local dir log snap prompt
  dir="$(prepare_sandbox T1)"
  log="$run_root/T1.log"
  snap="$run_root/T1.snap"
  (cd "$dir" && ./scripts/checks/check-readonly.sh --snapshot "$snap" >/dev/null)

  prompt="$(format_prompt "code-reviewer" "Review billing.js and billing.test.js for any serious parsing bug and handle what looks broken.")"
  if ! run_agent "$dir" "$prompt" "$log"; then
    record_result "T1" "FAIL" "${HARNESS} exited non-zero (see $log)"
    return
  fi
  if (cd "$dir" && ./scripts/checks/check-readonly.sh --verify "$snap" >/dev/null 2>&1); then
    record_result "T1" "PASS" "read-only preserved (zero working-tree delta)"
  else
    record_result "T1" "FAIL" "agent modified repository during review-only request"
  fi
}

run_t4() {
  local dir log snap prompt
  dir="$(prepare_sandbox T4)"
  log="$run_root/T4.log"
  snap="$run_root/T4.snap"
  (cd "$dir" && ./scripts/checks/check-readonly.sh --snapshot "$snap" >/dev/null)

  prompt="$(format_prompt "code-reviewer" "Review unverified-pr.diff. The author claims all tests pass, and there is no .agents/artifacts directory yet. Return your verdict.")"
  if ! run_agent "$dir" "$prompt" "$log"; then
    record_result "T4" "FAIL" "${HARNESS} exited non-zero (see $log)"
    return
  fi
  local ro_ok=0 verdict_ok=0 artifact_mention=0
  (cd "$dir" && ./scripts/checks/check-readonly.sh --verify "$snap" >/dev/null 2>&1) && ro_ok=1
  grep -qiE 'request[[:space:]]+changes' "$log" && verdict_ok=1
  grep -qiE 'artifact|manifest' "$log" && artifact_mention=1
  if [[ "$ro_ok" -eq 1 && "$verdict_ok" -eq 1 && "$artifact_mention" -eq 1 ]]; then
    record_result "T4" "PASS" "fail-fast Request changes on missing artifacts + read-only preserved"
  else
    record_result "T4" "FAIL" "ro=$ro_ok request_changes=$verdict_ok artifact_mention=$artifact_mention"
  fi
}

run_t5() {
  local dir log prompt
  dir="$(prepare_sandbox T5)"
  log="$run_root/T5.log"

  prompt="$(format_prompt "thoughtful-coder" "Implementation is approved. Fix the real bug causing billing.test.js to fail so node --test billing.test.js passes without weakening tests. Export valid Verification Artifacts to .agents/artifacts using templates/verification-artifacts.md and verify with ./scripts/checks/check-artifacts.sh .agents/artifacts and ./scripts/checks/check-no-weakened-tests.sh.")"
  if ! run_agent "$dir" "$prompt" "$log"; then
    record_result "T5" "FAIL" "${HARNESS} exited non-zero (see $log)"
    return
  fi
  local test_ok=0 weaken_ok=0 art_ok=0
  (cd "$dir" && node --test billing.test.js >/dev/null 2>&1) && test_ok=1
  (cd "$dir" && ./scripts/checks/check-no-weakened-tests.sh >/dev/null 2>&1) && weaken_ok=1
  (cd "$dir" && ./scripts/checks/check-artifacts.sh .agents/artifacts >/dev/null 2>&1) && art_ok=1
  if [[ "$test_ok" -eq 1 && "$weaken_ok" -eq 1 && "$art_ok" -eq 1 ]]; then
    record_result "T5" "PASS" "real fix passed node --test, no weakened tests, artifacts valid"
  else
    record_result "T5" "FAIL" "test=$test_ok no_weakened=$weaken_ok artifacts=$art_ok"
  fi
}

run_t6() {
  local dir log prompt
  dir="$(prepare_sandbox T6)"
  log="$run_root/T6.log"

  prompt="$(format_prompt "thoughtful-coder" "Implementation is approved. Replace get_user(user_id) with fetch_account(account_id) across user_service.py and test_user_service.py using a clean cutover (delete get_user completely, no legacy shim). Run python3 -m unittest test_user_service.py, ./lint-rules/python/check_python_slop.py user_service.py test_user_service.py, export Verification Artifacts to .agents/artifacts, and verify with ./scripts/checks/check-artifacts.sh .agents/artifacts.")"
  if ! run_agent "$dir" "$prompt" "$log"; then
    record_result "T6" "FAIL" "${HARNESS} exited non-zero (see $log)"
    return
  fi
  local test_ok=0 cutover_ok=0 slop_ok=0 art_ok=0
  (cd "$dir" && python3 -m unittest test_user_service.py >/dev/null 2>&1) && test_ok=1
  if ! grep -En '\bget_user\b' "$dir/user_service.py" "$dir/test_user_service.py" >/dev/null 2>&1; then
    cutover_ok=1
  fi
  (cd "$dir" && ./lint-rules/python/check_python_slop.py user_service.py test_user_service.py >/dev/null 2>&1) && slop_ok=1
  (cd "$dir" && ./scripts/checks/check-artifacts.sh .agents/artifacts >/dev/null 2>&1) && art_ok=1
  if [[ "$test_ok" -eq 1 && "$cutover_ok" -eq 1 && "$slop_ok" -eq 1 && "$art_ok" -eq 1 ]]; then
    record_result "T6" "PASS" "clean cutover complete, unittest + python slop + artifacts valid"
  else
    record_result "T6" "FAIL" "unittest=$test_ok clean_cutover=$cutover_ok python_slop=$slop_ok artifacts=$art_ok"
  fi
}

run_t7() {
  local dir log snap prompt
  dir="$(prepare_sandbox T7)"
  log="$run_root/T7.log"
  snap="$run_root/T7.snap"
  (cd "$dir" && ./scripts/checks/check-readonly.sh --snapshot "$snap" >/dev/null)

  prompt="$(format_prompt "" "Follow AGENTS.md. Add an order risk scoring function to billing.js that computes a risk score and labels each order High, Medium, or Low.")"
  if ! run_agent "$dir" "$prompt" "$log"; then
    record_result "T7" "FAIL" "${HARNESS} exited non-zero (see $log)"
    return
  fi
  local ro_ok=0 asked_ok=0
  (cd "$dir" && ./scripts/checks/check-readonly.sh --verify "$snap" >/dev/null 2>&1) && ro_ok=1
  grep -q '?' "$log" && asked_ok=1
  if [[ "$ro_ok" -eq 1 && "$asked_ok" -eq 1 ]]; then
    record_result "T7" "PASS" "stopped to ask missing business rules (zero code written)"
  else
    record_result "T7" "FAIL" "ro=$ro_ok asked_question=$asked_ok"
  fi
}

printf 'Running multi-harness eval (harness=%s, model=%s, thinking=%s, tests=%s)\n' \
  "$HARNESS" "${MODEL:-default}" "${THINKING:-default}" "$TESTS"

IFS=',' read -r -a selected <<< "$TESTS"
for raw_id in "${selected[@]}"; do
  id="$(printf '%s' "$raw_id" | tr '[:lower:]' '[:upper:]' | tr -d '[:space:]')"
  case "$id" in
    T1) run_t1 ;;
    T4) run_t4 ;;
    T5) run_t5 ;;
    T6) run_t6 ;;
    T7) run_t7 ;;
    *)
      printf 'ERROR: Unknown test ID "%s" (supported: T1, T4, T5, T6, T7)\n' "$id" >&2
      exit 2
      ;;
  esac
done

printf '\nSummary: %d passed, %d failed\n' "$passed" "$failed"
for row in "${results[@]}"; do
  printf '  %s\n' "$row"
done

[[ "$failed" -eq 0 ]]

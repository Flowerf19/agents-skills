#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  check-no-weakened-tests.sh                Check working tree diff vs HEAD.
  check-no-weakened-tests.sh --staged       Check staged diff.
  check-no-weakened-tests.sh --base <ref>   Check diff against <ref>.
EOF
}

mode="head"
base_ref=""

case "${1:-}" in
  "")
    mode="head"
    ;;
  --staged)
    mode="staged"
    ;;
  --base)
    if [[ $# -ne 2 || -z "$2" ]]; then
      usage >&2
      exit 2
    fi
    mode="base"
    base_ref="$2"
    ;;
  -h|--help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  printf 'ERROR: Not inside a Git repository.\n  Root cause: Diff inspection requires a Git repository.\n  Fix: Run check-no-weakened-tests.sh inside a Git working tree.\n' >&2
  exit 1
fi

get_diff() {
  case "$mode" in
    staged)
      git diff --cached --unified=0 --no-color
      ;;
    base)
      git diff --unified=0 --no-color "$base_ref"
      ;;
    head)
      if git rev-parse --verify HEAD >/dev/null 2>&1; then
        git diff --unified=0 --no-color HEAD
      else
        git diff --cached --unified=0 --no-color
      fi
      while IFS= read -r -d '' untracked; do
        [[ ! -f "$untracked" ]] && continue
        if [[ -s "$untracked" ]] && ! grep -Iq . "$untracked" 2>/dev/null; then
          continue
        fi
        printf '+++ b/%s\n@@ -0,0 +1 @@\n' "$untracked"
        sed 's/^/+/' "$untracked"
      done < <(git ls-files --others --exclude-standard -z)
      ;;
  esac
}

violations="$(
  get_diff | awk '
    function report(path, line_no, kind, snippet, cause, fix) {
      printf "%s:%d: %s\n  Matched: %s\n  Root cause: %s\n  Fix: %s\n", path, line_no, kind, snippet, cause, fix
      count++
    }
    function is_doc_file(path) {
      return (path ~ /\.(md|markdown|txt|rst)$/)
    }
    function has_reason(text) {
      return (text ~ /-- reason:[[:space:]]*[^[:space:]]/ || text ~ /reason[[:space:]]*=[[:space:]]*"[^"]+"/)
    }
    BEGIN {
      file = ""
      line_no = 0
      count = 0
    }
    /^\+\+\+ b\// {
      file = substr($0, 7)
      next
    }
    /^\+\+\+ \/dev\/null/ {
      file = ""
      next
    }
    /^@@ / {
      if (match($0, /\+[0-9]+/)) {
        line_no = substr($0, RSTART + 1, RLENGTH - 1) + 0
      }
      next
    }
    /^\+/ && !/^\+\+\+/ {
      if (file == "" || is_doc_file(file)) {
        next
      }
      content = substr($0, 2)
      trimmed = content
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", trimmed)

      if (content ~ /(^|[^A-Za-z0-9_])(describe|it|test|context|suite|specify|bench)\.(skip|only)\(|(^|[^A-Za-z0-9_])(xit|xdescribe|fit|fdescribe)\(|@pytest\.mark\.skip|unittest\.skip|#\[ignore\]/) {
        kind = "Weakened or skipped test introduced in diff."
        cause = "Skipping, focusing, or ignoring tests hides real regressions to manufacture a green check."
        fix = "Fix the underlying bug or update assertions only for an approved contract change; remove the skip/only/ignore directive (or use #[ignore = \"<reason>\"] in Rust if explicitly justified)."
        report(file, line_no, kind, trimmed, cause, fix)
      }

      if (content ~ /eslint-disable|@ts-ignore|@ts-expect-error|#[[:space:]]*noqa|#[[:space:]]*type:[[:space:]]*ignore|#\[!?allow\(/) {
        if (!has_reason(content)) {
          kind = "Bare lint or type suppression without an explicit reason."
          cause = "Silencing Tier 1 checks without justification defeats deterministic guardrails and hides root-cause defects."
          fix = "Fix the underlying lint/type error instead. If an exception is genuinely unavoidable, append \"-- reason: <why>\" (or reason = \"<why>\" in Rust #[allow(...)])."
          report(file, line_no, kind, trimmed, cause, fix)
        }
      }

      line_no++
    }
    END {
      if (count > 0) {
        printf "TOTAL_VIOLATIONS=%d\n", count
      }
    }
  '
)"

if [[ -n "$violations" ]]; then
  printf '%s\n' "$violations" | sed '/^TOTAL_VIOLATIONS=/d' >&2
  total="$(printf '%s\n' "$violations" | awk -F= '/^TOTAL_VIOLATIONS=/{print $2}')"
  printf 'FAILED: %s weakened-test or bare-suppression violation(s) found.\n' "$total" >&2
  exit 1
fi

printf 'OK: no weakened tests or bare suppression directives introduced in diff.\n'

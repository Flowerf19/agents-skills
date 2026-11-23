#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-file-boundaries.sh [--max-lines N] [file ...]
Checks changed files (or explicit file paths) against MAX_LINES (default: 500).
EOF
}

max_lines="${MAX_LINES:-500}"
files=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --max-lines)
      if [[ $# -lt 2 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
        printf 'ERROR: Invalid --max-lines value: %s\n  Root cause: Line ceiling must be a positive integer.\n  Fix: Pass a positive integer such as --max-lines 500.\n' "${2:-<missing>}" >&2
        exit 2
      fi
      max_lines="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      while [[ $# -gt 0 ]]; do
        files+=("$1")
        shift
      done
      ;;
    -*)
      usage >&2
      exit 2
      ;;
    *)
      files+=("$1")
      shift
      ;;
  esac
done

if [[ ${#files[@]} -eq 0 ]]; then
  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    printf 'ERROR: No files passed and not inside a Git repository.\n  Root cause: Without explicit paths, changed files are discovered from Git.\n  Fix: Pass explicit file paths or run from inside a Git repository.\n' >&2
    exit 1
  fi
  while IFS= read -r path; do
    [[ -n "$path" ]] && files+=("$path")
  done < <(
    {
      if git rev-parse --verify HEAD >/dev/null 2>&1; then
        git diff --name-only --diff-filter=ACMR HEAD
      else
        git diff --cached --name-only --diff-filter=ACMR
      fi
      git ls-files --others --exclude-standard
    } | awk '!seen[$0]++'
  )
fi

if [[ ${#files[@]} -eq 0 ]]; then
  printf 'OK: no changed files to check (max lines: %s).\n' "$max_lines"
  exit 0
fi

violations=0
checked=0

for file in "${files[@]}"; do
  [[ ! -f "$file" ]] && continue
  if [[ -s "$file" ]] && ! grep -Iq . "$file" 2>/dev/null; then
    continue
  fi
  checked=$((checked + 1))
  line_count="$(wc -l < "$file" | tr -d ' ')"
  if [[ "$line_count" -gt "$max_lines" ]]; then
    printf 'ERROR: %s has %s lines (limit: %s).\n  Root cause: Oversized files accumulate mixed responsibilities and increase context bloat for both humans and coding agents.\n  Fix: Split %s along a clear responsibility boundary (e.g., separate domain logic, adapters, and schemas into focused modules) and keep each module cohesive.\n' \
      "$file" "$line_count" "$max_lines" "$file" >&2
    violations=$((violations + 1))
  fi
done

if [[ "$violations" -gt 0 ]]; then
  printf 'FAILED: %d file(s) exceeded %s lines.\n' "$violations" "$max_lines" >&2
  exit 1
fi

printf 'OK: %d file(s) checked; all within %s lines.\n' "$checked" "$max_lines"

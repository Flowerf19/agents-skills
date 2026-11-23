#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-artifacts.sh [artifacts_dir]
Validates a Verification Artifacts bundle (default: .agents/artifacts).
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

artifacts_dir="${1:-.agents/artifacts}"
manifest="$artifacts_dir/manifest.md"
errors=0

report_error() {
  local violation="$1"
  local cause="$2"
  local fix="$3"
  printf 'ERROR: %s\n  Root cause: %s\n  Fix: %s\n' "$violation" "$cause" "$fix" >&2
  errors=$((errors + 1))
}

if [[ ! -d "$artifacts_dir" ]]; then
  report_error \
    "Artifacts directory does not exist: $artifacts_dir" \
    "Tier 2 verification requires concrete exported evidence (logs, traces, screenshots) instead of prose claims." \
    "Create $artifacts_dir, copy templates/verification-artifacts.md to $manifest, and export real command outputs."
  exit 1
fi

if [[ ! -s "$manifest" ]]; then
  report_error \
    "Missing or empty manifest: $manifest" \
    "Reviewers gate on a populated manifest linking Tier 1 checks and Tier 2 live runtime proof." \
    "Copy templates/verification-artifacts.md to $manifest and fill in every section with real verification results."
  exit 1
fi

for heading in "Tier 1" "Tier 2" "Artifacts"; do
  if ! grep -Eiq "^#{1,6}[[:space:]].*${heading}" "$manifest"; then
    report_error \
      "Missing required heading matching '${heading}' in $manifest" \
      "Incomplete manifests let agents skip deterministic checks, live runtime verification, or exported evidence." \
      "Add a Markdown heading for '${heading}' (see templates/verification-artifacts.md) and populate it with real results."
  fi
done

placeholder_hits="$(
  awk '
    {
      line = $0
      if (line ~ /TODO:/) {
        printf "%d: %s\n", NR, line
        next
      }
      tmp = line
      while (match(tmp, /(^|[^A-Za-z0-9_\/])<[a-z][a-z0-9 _\/.-]{2,}>/)) {
        token = substr(tmp, RSTART, RLENGTH)
        sub(/^[^<]*/, "", token)
        if (token !~ /^<(details|summary|code|pre|span|div|table|thead|tbody|tr|td|th|img|sub|sup|kbd)>$/) {
          printf "%d: %s\n", NR, line
          break
        }
        tmp = substr(tmp, RSTART + RLENGTH)
      }
    }
  ' "$manifest"
)"

if [[ -n "$placeholder_hits" ]]; then
  report_error \
    "Unfilled template placeholders found in $manifest" \
    "Leaving '<placeholder>' or 'TODO:' markers means verification steps were copied instead of executed." \
    "Replace every placeholder with actual commands, observed outputs, and real artifact file paths."
  printf '%s\n' "$placeholder_hits" >&2
fi

artifact_refs="$(
  awk '
    BEGIN { in_section = 0; level = 0 }
    /^#{1,6}[[:space:]]/ {
      match($0, /^#+/)
      cur_level = RLENGTH
      if (in_section && cur_level <= level) {
        in_section = 0
      }
      if (!in_section && tolower($0) ~ /^#{1,6}[[:space:]].*artifacts/) {
        in_section = 1
        level = cur_level
        next
      }
    }
    in_section {
      line = $0
      found_link = 0
      rest = line
      while (match(rest, /\[[^]]+\]\(([^)]+)\)/)) {
        chunk = substr(rest, RSTART, RLENGTH)
        sub(/^\[[^]]+\]\(/, "", chunk)
        sub(/\)$/, "", chunk)
        sub(/[[:space:]].*$/, "", chunk)
        sub(/#.*$/, "", chunk)
        if (chunk != "" && chunk !~ /^(https?:|mailto:|#|<)/) {
          print chunk
          found_link = 1
        }
        rest = substr(rest, RSTART + RLENGTH)
      }
      if (!found_link && line ~ /^[[:space:]]*([-*]|([0-9]+\.)|\|)/) {
        rest = line
        while (match(rest, /`[^`]+`/)) {
          token = substr(rest, RSTART + 1, RLENGTH - 2)
          if (token !~ /[[:space:]]/ && token !~ /^(https?:|mailto:|<)/ && (token ~ /\// || token ~ /\.[A-Za-z0-9]{1,8}$/)) {
            print token
          }
          rest = substr(rest, RSTART + RLENGTH)
        }
      }
    }
  ' "$manifest" | awk '!seen[$0]++'
)"

if [[ -z "$artifact_refs" ]]; then
  report_error \
    "No local artifact files referenced in the Artifacts section of $manifest" \
    "An empty Artifacts Index provides zero verifiable evidence for review." \
    "Export Tier 1 and Tier 2 logs/traces/screenshots into $artifacts_dir and link each file in the Artifacts section."
else
  while IFS= read -r ref; do
    [[ -z "$ref" ]] && continue
    resolved=""
    if [[ "$ref" = /* ]]; then
      resolved="$ref"
    elif [[ -e "$artifacts_dir/$ref" ]]; then
      resolved="$artifacts_dir/$ref"
    elif [[ -e "$ref" ]]; then
      resolved="$ref"
    else
      resolved="$artifacts_dir/$ref"
    fi

    if [[ ! -f "$resolved" ]]; then
      report_error \
        "Referenced artifact file does not exist: $ref (expected at $resolved)" \
        "Broken artifact links indicate missing or hallucinated verification outputs." \
        "Run the verification command, write its output to $resolved, and re-run check-artifacts.sh."
    elif [[ ! -s "$resolved" ]]; then
      report_error \
        "Referenced artifact file is empty (0 bytes): $resolved" \
        "Empty artifact files do not prove a command or runtime flow ran." \
        "Capture the real command output, trace, or screenshot into $resolved so it is non-empty."
    fi
  done <<< "$artifact_refs"
fi

if [[ "$errors" -gt 0 ]]; then
  printf 'FAILED: %d artifact validation error(s) in %s\n' "$errors" "$artifacts_dir" >&2
  exit 1
fi

ref_count="$(printf '%s\n' "$artifact_refs" | wc -l | tr -d ' ')"
printf 'OK: %s passed validation (%s non-empty artifact(s) verified).\n' "$manifest" "$ref_count"

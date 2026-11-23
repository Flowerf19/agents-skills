#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  check-readonly.sh                   Verify git working tree is clean.
  check-readonly.sh --snapshot <file> Record current working-tree fingerprint.
  check-readonly.sh --verify <file>   Verify zero working-tree delta since snapshot.
EOF
}

fail_msg() {
  local violation="$1"
  local cause="$2"
  local fix="$3"
  printf 'ERROR: %s\n  Root cause: %s\n  Fix: %s\n' "$violation" "$cause" "$fix" >&2
}

ensure_git_repo() {
  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    fail_msg \
      "Not inside a Git working tree." \
      "Read-only verification relies on Git status and diff fingerprints to detect unauthorized edits." \
      "Run this script from inside the target Git repository."
    exit 1
  fi
}

hash_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 | awk '{print $1}'
  else
    git hash-object --stdin
  fi
}

resolve_rel_exclude() {
  local snap_path="$1"
  local repo_root
  repo_root="$(git rev-parse --show-toplevel)"
  local abs_snap
  if [[ "$snap_path" = /* ]]; then
    abs_snap="$snap_path"
  else
    abs_snap="$(pwd -P)/$snap_path"
  fi
  if [[ "$abs_snap" == "$repo_root/"* ]]; then
    printf '%s\n' "${abs_snap#"$repo_root/"}"
  else
    printf '\n'
  fi
}

compute_fingerprint() {
  local exclude_rel="${1:-}"
  local repo_root
  repo_root="$(git rev-parse --show-toplevel)"

  printf 'HEAD_REF:%s\n' "$(git -C "$repo_root" symbolic-ref -q HEAD 2>/dev/null || echo detached)"
  printf 'HEAD_SHA:%s\n' "$(git -C "$repo_root" rev-parse --verify HEAD 2>/dev/null || echo unborn)"

  printf 'STATUS:\n'
  if [[ -n "$exclude_rel" ]]; then
    git -C "$repo_root" status --porcelain=v1 -uall | awk -v ex="$exclude_rel" 'substr($0, 4) != ex' | LC_ALL=C sort
  else
    git -C "$repo_root" status --porcelain=v1 -uall | LC_ALL=C sort
  fi

  printf 'DIFF_UNSTAGED:%s\n' "$(git -C "$repo_root" diff --binary | hash_stdin)"
  printf 'DIFF_STAGED:%s\n' "$(git -C "$repo_root" diff --cached --binary | hash_stdin)"

  printf 'UNTRACKED_HASHES:\n'
  while IFS= read -r -d '' rel_path; do
    if [[ -n "$exclude_rel" && "$rel_path" == "$exclude_rel" ]]; then
      continue
    fi
    local full_path="$repo_root/$rel_path"
    if [[ -L "$full_path" ]]; then
      printf 'L %s %s\n' "$rel_path" "$(readlink "$full_path")"
    elif [[ -f "$full_path" ]]; then
      printf 'F %s %s\n' "$rel_path" "$(hash_stdin < "$full_path")"
    fi
  done < <(git -C "$repo_root" ls-files --others --exclude-standard -z | LC_ALL=C sort -z)
}

mode="clean"
snap_file=""

case "${1:-}" in
  "")
    mode="clean"
    ;;
  --snapshot)
    if [[ $# -ne 2 || -z "$2" ]]; then
      usage >&2
      exit 2
    fi
    mode="snapshot"
    snap_file="$2"
    ;;
  --verify)
    if [[ $# -ne 2 || -z "$2" ]]; then
      usage >&2
      exit 2
    fi
    mode="verify"
    snap_file="$2"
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

ensure_git_repo

case "$mode" in
  clean)
    dirty="$(git status --porcelain=v1)"
    if [[ -n "$dirty" ]]; then
      fail_msg \
        "Working tree is not clean during a read-only check." \
        "Read-only skills (planning, diagnosis, code review) must never mutate tracked or untracked repository files." \
        "Revert or remove unintended edits, or capture pre-existing changes with '--snapshot <file>' before starting and verify with '--verify <file>'."
      printf 'Dirty entries:\n%s\n' "$dirty" >&2
      exit 1
    fi
    printf 'OK: working tree is clean (read-only invariant preserved).\n'
    ;;
  snapshot)
    exclude_rel="$(resolve_rel_exclude "$snap_file")"
    mkdir -p "$(dirname "$snap_file")"
    compute_fingerprint "$exclude_rel" > "$snap_file"
    printf 'OK: saved read-only snapshot to %s\n' "$snap_file"
    ;;
  verify)
    if [[ ! -f "$snap_file" ]]; then
      fail_msg \
        "Snapshot file not found: $snap_file" \
        "Cannot verify zero working-tree delta without the baseline snapshot taken before the read-only task." \
        "Run 'check-readonly.sh --snapshot <file>' before the read-only task and pass the same path to '--verify'."
      exit 1
    fi
    exclude_rel="$(resolve_rel_exclude "$snap_file")"
    current_tmp="$(mktemp)"
    trap 'rm -f "$current_tmp"' EXIT
    compute_fingerprint "$exclude_rel" > "$current_tmp"
    if ! diff -u "$snap_file" "$current_tmp" >/dev/null 2>&1; then
      fail_msg \
        "Working tree changed during a read-only skill run." \
        "A read-only skill (implementation-planner, debug-investigator, or code-reviewer) modified, added, or deleted repository state." \
        "Undo the unauthorized edits so the working tree matches the pre-task snapshot exactly."
      diff -u "$snap_file" "$current_tmp" >&2 || true
      exit 1
    fi
    printf 'OK: zero working-tree delta since snapshot %s\n' "$snap_file"
    ;;
esac

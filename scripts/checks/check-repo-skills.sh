#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
repo_root="$(cd "$script_dir/../.." && pwd -P)"
cd "$repo_root"

errors=0

report_error() {
  local violation="$1"
  local cause="$2"
  local fix="$3"
  printf 'ERROR: %s\n  Root cause: %s\n  Fix: %s\n' "$violation" "$cause" "$fix" >&2
  errors=$((errors + 1))
}

skills=(
  "architecture-docs"
  "code-reviewer"
  "debug-investigator"
  "implementation-planner"
  "thoughtful-coder"
)

for skill in "${skills[@]}"; do
  skill_file="$skill/SKILL.md"
  if [[ ! -f "$skill_file" ]]; then
    report_error \
      "Missing skill file: $skill_file" \
      "Each advertised skill directory must contain a valid SKILL.md entry file." \
      "Create $skill_file with Anthropic Agent Skills YAML frontmatter (name, description)."
    continue
  fi

  first_line="$(head -n 1 "$skill_file")"
  if [[ "$first_line" != "---" ]]; then
    report_error \
      "Missing opening YAML frontmatter delimiter in $skill_file" \
      "Skill hosts parse YAML frontmatter between '---' fences to register skills." \
      "Start $skill_file with '---', include name and description, and close with '---'."
    continue
  fi

  fm="$(awk 'NR==1 && /^---$/ { in_fm=1; next } in_fm && /^---$/ { closed=1; exit } in_fm { print } END { if (!closed) print "__UNCLOSED__" }' "$skill_file")"
  if printf '%s\n' "$fm" | grep -qx '__UNCLOSED__'; then
    report_error \
      "Unclosed YAML frontmatter in $skill_file" \
      "Missing closing '---' breaks frontmatter parsing." \
      "Close the frontmatter block in $skill_file with a '---' line."
    continue
  fi

  unknown_keys="$(printf '%s\n' "$fm" | awk '/^[A-Za-z0-9_-]+:/ { k=$0; sub(/:.*/, "", k); if (k !~ /^(name|description|license|compatibility|metadata|allowed-tools|disable-model-invocation)$/) print k }')"
  if [[ -n "$unknown_keys" ]]; then
    report_error \
      "Non-portable frontmatter key(s) in $skill_file: $(printf '%s' "$unknown_keys" | tr '\n' ' ')" \
      "The Anthropic / Agent Skills specification allows only portable keys (name, description, license, compatibility, metadata, allowed-tools, disable-model-invocation); extra keys trigger host warnings." \
      "Remove non-portable keys from $skill_file frontmatter."
  fi

  for key in name description; do
    val="$(printf '%s\n' "$fm" | awk -v k="$key" 'index($0, k ":") == 1 { sub("^" k ":[[:space:]]*", ""); print; exit }')"
    if [[ -z "$val" ]]; then
      report_error \
        "Missing or empty frontmatter key '${key}' in $skill_file" \
        "Hosts rely on name and description for Agent Skills progressive disclosure and routing." \
        "Add a non-empty '${key}: ...' entry inside the YAML frontmatter of $skill_file."
    fi
    if [[ "$key" == "name" && -n "$val" ]]; then
      if [[ "$val" != "$skill" ]]; then
        report_error \
          "Frontmatter name '${val}' does not match directory '${skill}' in $skill_file" \
          "Mismatched skill names violate the Agent Skills spec and break host discovery." \
          "Set 'name: ${skill}' in $skill_file."
      fi
      if [[ "${#val}" -gt 64 ]] || [[ ! "$val" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
        report_error \
          "Invalid skill name '${val}' in $skill_file" \
          "Agent Skills spec requires lowercase alphanumeric + single hyphens, max 64 chars." \
          "Rename '${val}' to match ^[a-z0-9]+(-[a-z0-9]+)*$ (<=64 chars)."
      fi
    fi
    if [[ "$key" == "description" && -n "$val" ]]; then
      if [[ "${#val}" -gt 1024 ]]; then
        report_error \
          "Description exceeds 1024 chars (${#val}) in $skill_file" \
          "Agent Skills spec caps description metadata at 1024 characters." \
          "Shorten the description in $skill_file to <=1024 characters."
      fi
      if [[ "$val" == *"<"* || "$val" == *">"* ]]; then
        report_error \
          "XML-like angle brackets found in description of $skill_file" \
          "Agent Skills spec requires plain-text descriptions without XML tags." \
          "Remove '<' and '>' characters from the description in $skill_file."
      fi
    fi
  done
done

if [[ ! -f "AGENTS.md" ]]; then
  report_error \
    "Missing AGENTS.md at repository root." \
    "AGENTS.md is the single Tier 3 source of truth for high-judgment agent rules." \
    "Restore AGENTS.md at the repository root."
else
  agents_words="$(wc -w < AGENTS.md | tr -d ' ')"
  agents_bytes="$(wc -c < AGENTS.md | tr -d ' ')"
  if [[ "$agents_words" -gt 1100 ]]; then
    report_error \
      "AGENTS.md has ${agents_words} words (ceiling: 1100)." \
      "Bloated instruction prose dilutes agent attention and violates the Inverted Trust Pyramid." \
      "Trim prose in AGENTS.md and push mechanical constraints into Tier 1 lint-rules/ or scripts/checks/."
  fi
  if [[ "$agents_bytes" -gt 7500 ]]; then
    report_error \
      "AGENTS.md is ${agents_bytes} bytes (ceiling: 7500)." \
      "Oversized prompt files degrade compliance across every session." \
      "Tighten AGENTS.md below 7500 bytes and keep mechanical rules in Tier 1 checks."
  fi
fi

cutover_targets=("AGENTS.md")
for skill in "${skills[@]}"; do
  [[ -f "$skill/SKILL.md" ]] && cutover_targets+=("$skill/SKILL.md")
done

for target in "${cutover_targets[@]}"; do
  for pattern in "fusion-executor" "fusion-planner-reviewer" "## \.\.\."; do
    if grep -En "$pattern" "$target" >/dev/null 2>&1; then
      hits="$(grep -En "$pattern" "$target")"
      report_error \
        "Superseded legacy rule reference matching '${pattern}' in $target" \
        "Clean cutover forbids leaving replaced multi-agent workflow names or old Python '## ...' comment rules in active instructions." \
        "Remove the legacy reference from $target so active guidance reflects only the current Inverted Trust Pyramid."
      printf '%s\n' "$hits" >&2
    fi
  done
done

while IFS= read -r md_file; do
  md_dir="$(dirname "$md_file")"
  links="$(
    awk '
      /^```/ { in_fence = !in_fence; next }
      in_fence { next }
      {
        rest = $0
        while (match(rest, /\[[^]]+\]\(([^)]+)\)/)) {
          chunk = substr(rest, RSTART, RLENGTH)
          sub(/^\[[^]]+\]\(/, "", chunk)
          sub(/\)$/, "", chunk)
          sub(/[[:space:]].*$/, "", chunk)
          sub(/#.*$/, "", chunk)
          if (chunk != "" && chunk !~ /^(https?:|mailto:|file:|#|<)/) {
            printf "%d:%s\n", NR, chunk
          }
          rest = substr(rest, RSTART + RLENGTH)
        }
      }
    ' "$md_file"
  )"
  while IFS= read -r entry; do
    [[ -z "$entry" ]] && continue
    line_no="${entry%%:*}"
    target="${entry#*:}"
    if [[ "$target" = /* ]]; then
      resolved="$target"
    else
      resolved="$md_dir/$target"
    fi
    if [[ ! -e "$resolved" ]]; then
      report_error \
        "Broken relative Markdown link in ${md_file}:${line_no} -> ${target}" \
        "Broken links mislead agents and operators about where templates, scripts, or rules live." \
        "Fix the link target in ${md_file}:${line_no} or restore the missing file at ${resolved}."
    fi
  done <<< "$links"
done < <(find . -path './.git' -prune -o -name '*.md' -type f -print | LC_ALL=C sort)

script_count=0
for sh_file in scripts/checks/*.sh; do
  [[ ! -f "$sh_file" ]] && continue
  script_count=$((script_count + 1))
  if ! bash -n "$sh_file" 2>&1; then
    report_error \
      "Bash syntax error in $sh_file" \
      "Broken shell scripts cannot serve as Tier 1/Tier 2 verification gates." \
      "Fix the syntax error reported by 'bash -n $sh_file'."
  fi
  if [[ ! -x "$sh_file" ]]; then
    report_error \
      "Script is not executable: $sh_file" \
      "Check scripts must be directly runnable as './$sh_file'." \
      "Run 'chmod +x $sh_file'."
  fi
done

if [[ "$script_count" -eq 0 ]]; then
  report_error \
    "No check scripts found under scripts/checks/*.sh" \
    "This repository requires executable verification scripts in scripts/checks/." \
    "Add the required scripts under scripts/checks/ and make them executable."
fi

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  diff_check_out="$(git diff --check 2>&1 || true)"
  if [[ -n "$diff_check_out" ]]; then
    report_error \
      "Whitespace or conflict-marker issues reported by 'git diff --check'." \
      "Trailing whitespace or conflict markers corrupt diffs and markdown rendering." \
      "Clean the reported whitespace/conflict markers before finishing."
    printf '%s\n' "$diff_check_out" >&2
  fi
fi

if [[ "$errors" -gt 0 ]]; then
  printf 'FAILED: check-repo-skills.sh found %d error(s).\n' "$errors" >&2
  exit 1
fi

printf 'OK: check-repo-skills.sh passed (5 skills valid, AGENTS.md=%s words/%s bytes, clean cutover verified, Markdown links resolved, %s check scripts executable, git diff --check clean).\n' \
  "$agents_words" "$agents_bytes" "$script_count"

#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  check-changed-expectations.sh                Compare the working tree with HEAD.
  check-changed-expectations.sh --base <ref>   Compare the working tree with <ref>.

An existing test that expects something else than before needs a decision.
Record each one in .agents/test-changes.md, one line per test file:

  - `tests/test_billing.py`: `180` -> `90` -- decision: docs/plans/billing.md#lifetimes
  - `tests/test_old.py`: `deleted` -- decision: user 2026-12-25 "drop the old export"

The line names the file, every lost value in backticks, and a decision: a file
of this repository that states the new rule, or the user's words with their date.
EOF
}

base_ref="HEAD"
case "${1:-}" in
  "") ;;
  --base)
    if [[ $# -ne 2 || -z "$2" ]]; then
      usage >&2
      exit 2
    fi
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
  printf 'ERROR: Not inside a Git repository.\n  Root cause: Changed expectations are found by comparing two versions of a test.\n  Fix: Run check-changed-expectations.sh inside a Git working tree.\n' >&2
  exit 1
fi

cd "$(git rev-parse --show-toplevel)"

if ! git rev-parse --verify --quiet "$base_ref^{commit}" >/dev/null; then
  printf 'ERROR: Unknown base: %s\n  Root cause: Without an older version there is nothing to compare with.\n  Fix: Pass an existing commit or branch (in CI, fetch its history first).\n' "$base_ref" >&2
  exit 1
fi

BASE_REF="$base_ref" python3 - <<'PY'
import os
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

BASE = os.environ["BASE_REF"]
RECORD = Path(".agents/test-changes.md")
CODE = r"\.(py|js|jsx|ts|tsx|mjs|cjs|rs|go|java|kt|rb|php|swift|cs)$"
TEST_PATH = re.compile(
    r"(^|/)(tests?|__tests__|spec|specs)/.*" + CODE
    + r"|(^|/)(test_[^/]+|[^/]+([._]test|[._]spec|_tests?|Tests?))" + CODE
)
START = re.compile(
    r"^\s*(assert\b|assert\w*!?\s*\(|(await\s+)?expect\w*\s*[(.]|(self|this|t|assert|cy|Assert|XCTAssert)\w*\.\w+\s*\("
    r"|XCTAssert\w*\s*\(|require\.\w+\s*\(|@pytest\.mark\.parametrize\s*\(|(it|test|describe)\.each\s*[(`]"
    r"|with\s+pytest\.raises\s*\(|with\s+self\.assert\w+\s*\()"
)
STRING = r"\"(?:\\.|[^\"\\])*\"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`"
LITERAL = re.compile(
    rf"{STRING}|(?<![\w.])-?\d[\d_]*(?:\.\d+)?(?:[eE][+-]?\d+)?|\b(?:True|False|None|true|false|null|undefined|nil)\b"
)
STATEMENT_MAX_LINES = 400
SHOWN_PER_FILE = 8


def git(*args: str) -> bytes:
    return subprocess.run(["git", *args], check=True, capture_output=True).stdout


def statements(text: str) -> list[str]:
    """Assertions and test tables, each with the lines that its brackets span."""
    lines = text.splitlines()
    found: list[str] = []
    index = 0
    while index < len(lines):
        if not START.match(lines[index]):
            index += 1
            continue
        depth = 0
        block: list[str] = []
        while index < len(lines) and len(block) < STATEMENT_MAX_LINES:
            line = lines[index]
            index += 1
            block.append(line.strip())
            bare = re.sub(STRING, "", line)
            depth += sum(map(bare.count, "([{")) - sum(map(bare.count, ")]}"))
            if depth <= 0 and not bare.rstrip().endswith("\\"):
                break
        found.append(" ".join(block))
    return found


def lost_values(before: str, after: str) -> list[tuple[str, str]]:
    """``(value, old statement)`` for each expected value that is gone."""
    old, new = Counter(statements(before)), Counter(statements(after))
    gone, added = old - new, new - old
    spare = Counter(value for text in added.elements() for value in LITERAL.findall(text))
    spare_total = sum(added.values())
    lost: list[tuple[str, str]] = []
    for text in gone.elements():
        values = LITERAL.findall(text)
        for value in values:
            if spare[value]:
                spare[value] -= 1
            else:
                lost.append((value, text))
        if not values:
            if spare_total:
                spare_total -= 1
            else:
                lost.append((text, text))
    return lost


def decision_error(line: str) -> str | None:
    """Why the decision of a record line does not count, or None."""
    match = re.search(r"decision:\s*(\S.*)$", line)
    if match is None:
        return "it has no 'decision:'"
    decision = match.group(1).strip()
    if re.match(r"user \d{4}-\d{2}-\d{2}\s+[\"“].{3,}[\"”]", decision):
        return None
    target = decision.split()[0].strip("`").split("#")[0]
    if TEST_PATH.search(target) or Path(target) == RECORD:
        return f"{target} is not a decision"
    if not target or not Path(target).is_file():
        return f"{target or 'the decision'} is not a file of this repository"
    return None


def main() -> int:
    raw = git("diff", "--name-status", "-z", "-M", BASE, "--").decode("utf-8", "surrogateescape")
    fields = iter(raw.split("\0"))
    changes: list[tuple[str, str | None]] = []
    for status in fields:
        if not status:
            continue
        old = next(fields)
        new = next(fields) if status[0] in "RC" else old
        if status[0] in "MRTD" and TEST_PATH.search(old):
            changes.append((old, None if status[0] == "D" else new))
    record = RECORD.read_text(encoding="utf-8").splitlines() if RECORD.is_file() else []
    try:
        known = git("show", f"{BASE}:{RECORD.as_posix()}").decode("utf-8", "replace").splitlines()
    except subprocess.CalledProcessError:
        known = []
    fresh = list((Counter(record) - Counter(known)).elements())
    failures = 0
    for old, new in changes:
        before = git("show", f"{BASE}:{old}").decode("utf-8", "replace")
        if new is None:
            lost = [("deleted", "the whole test file")] if statements(before) else []
        else:
            lost = lost_values(before, Path(new).read_text(encoding="utf-8", errors="replace"))
        if not lost:
            continue
        rows = [line for line in fresh if f"`{old}`" in line or f"`{new}`" in line]
        problems = [problem for problem in map(decision_error, rows) if problem]
        good = "\n".join(line for line in rows if decision_error(line) is None)
        open_values = [(value, text) for value, text in lost if f"`{value}`" not in good]
        if not open_values:
            continue
        failures += 1
        print(f"{old}: an existing test expects something else than before.", file=sys.stderr)
        for value, text in open_values[:SHOWN_PER_FILE]:
            print(f"  Lost: {value[:100]}   in: {text[:160]}", file=sys.stderr)
        if len(open_values) > SHOWN_PER_FILE:
            print(f"  ... and {len(open_values) - SHOWN_PER_FILE} more", file=sys.stderr)
        for problem in problems:
            print(f"  Its record does not count: {problem}.", file=sys.stderr)
        print(
            "  Root cause: a test that follows the code can no longer show that the code left the approved rule.\n"
            f"  Fix: restore the expected value and fix the code. If the rule itself changed, add a line to {RECORD}"
            " that names the file, each lost value in backticks and the decision (see --help)."
            " Without a decision, stop and ask the user.",
            file=sys.stderr,
        )
    if failures:
        print(f"FAILED: {failures} test file(s) changed what they expect without a decision.", file=sys.stderr)
        return 1
    print("OK: no existing test changed what it expects without a decision.")
    return 0


raise SystemExit(main())
PY

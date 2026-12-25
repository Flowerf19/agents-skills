#!/usr/bin/env bash
# Pass and fail cases of check-changed-expectations.sh in throwaway repositories.
set -u
set -o pipefail
C="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/check-changed-expectations.sh"; R=$(mktemp -d); trap 'rm -rf "$R"' EXIT; bad=0; n=0
start() { n=$((n+1)); cd "$R" && mkdir "$n" && cd "$n" && git init -q . && git config user.email t@t && git config user.name t && mkdir -p tests docs .agents && printf 'def test_a():\n    assert TTL[5] == 180\n    assert name(\n        1,\n    ) == "x"\n    assert ready()\n' > tests/test_a.py && echo rule > docs/rule.md && git add -A && git commit -qm a; }
want() { out=$(bash "$C" "${@:3}" 2>&1); got=$?; if [ $got = "$1" ]; then echo "ok   $2"; else echo "BAD  $2 (exit $got): $out"; bad=1; fi; }
start; want 0 "nothing changed"
start; sed -i 's/180/90/' tests/test_a.py; want 1 "a number follows the code"; echo "$out" | sed 's/^/       /'
git commit -qam b; want 0 "committed: clean against HEAD"; want 1 "committed: still seen against the base" --base HEAD~1
start; sed -i 's/180/90/' tests/test_a.py; echo '- `tests/test_a.py`: `180` -> `90` -- decision: docs/rule.md#ttl' > .agents/test-changes.md; want 0 "with a decision in a file"
start; sed -i 's/180/90/' tests/test_a.py; echo '- `tests/test_a.py`: `180` -> `90` -- decision: user 2026-12-25 "90 ngày là đủ"' > .agents/test-changes.md; want 0 "with the words of the user"
start; sed -i 's/180/90/' tests/test_a.py; echo '- `tests/test_a.py`: `180` -> `90` -- decision: docs/none.md' > .agents/test-changes.md; want 1 "decision file does not exist"
start; sed -i 's/180/90/' tests/test_a.py; echo '- `tests/test_a.py`: `180` -> `90`' > .agents/test-changes.md; want 1 "no decision"
start; sed -i 's/180/90/' tests/test_a.py; echo '- `tests/test_a.py`: `180` -- decision: tests/test_a.py' > .agents/test-changes.md; want 1 "the test itself as decision"
start; sed -i 's/180/90/; s/"x"/"y"/' tests/test_a.py; echo '- `tests/test_a.py`: `180` -> `90` -- decision: docs/rule.md' > .agents/test-changes.md; want 1 "a second value hides behind the first"
start; echo '- `tests/test_a.py`: `180` -> `90` -- decision: docs/rule.md' > .agents/test-changes.md; git add -A; git commit -qm r; sed -i 's/180/90/' tests/test_a.py; want 1 "an old record does not count again"
start; sed -i 's/"x"/"y"/' tests/test_a.py; want 1 "a value on a later line of the assertion"
start; sed -i '/ready/d' tests/test_a.py; want 1 "an assertion without a value removed"
start; git rm -q tests/test_a.py; want 1 "the test file removed"
start; git mv tests/test_a.py tests/test_b.py; want 0 "renamed only"; sed -i 's/180/90/' tests/test_b.py; want 1 "renamed and changed"
start; printf '    assert more == 7\n' >> tests/test_a.py; want 0 "an assertion added"
start; sed -i 's/TTL\[5\]/LIFE[5]/' tests/test_a.py; want 0 "code renamed, same value"
start; printf 'def helper():\n    return 180\n' > src.py; git add -A; git commit -qm s; sed -i 's/180/90/' src.py; want 0 "only code changed"
start; mkdir -p web; printf "it('a', () => {\n  expect(f(1)).toBe(180);\n});\n" > web/a.test.ts; git add -A; git commit -qm j; sed -i 's/180/90/' web/a.test.ts; want 1 "TypeScript"
start; printf '@pytest.mark.parametrize("d", [\n    (1, 3),\n    (5, 180),\n])\ndef test_p(d): ...\n' > tests/test_p.py; git add -A; git commit -qm p; sed -i 's/180/90/' tests/test_p.py; want 1 "a test table"
start; want 1 "unknown base" --base khong-co
exit $bad

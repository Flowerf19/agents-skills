#!/usr/bin/env python3
"""Tier 1 Python slop checker using stdlib ast and tokenize."""

from __future__ import annotations

import ast
import io
import re
import sys
import tokenize
from dataclasses import dataclass
from pathlib import Path

APPROVED_TAG_RE = re.compile(r"^(?:INVARIANT|SECURITY|SAFETY):\s*\S+")
APPROVED_TODO_RE = re.compile(r"^TODO\(#[0-9A-Za-z_-]+\):\s*\S+")
NOQA_WITH_REASON_RE = re.compile(
    r"^noqa:\s*[A-Za-z0-9_,-]+(?:\s*,\s*[A-Za-z0-9_-]+)*\s+--\s+reason:\s*\S+"
)
TYPE_IGNORE_WITH_REASON_RE = re.compile(
    r"^type:\s*ignore\[[A-Za-z0-9_,\s-]+\]\s+--\s+reason:\s*\S+"
)
ENCODING_RE = re.compile(r"coding[:=]\s*[-\w.]+")


@dataclass(frozen=True)
class Violation:
    path: Path
    line: int
    what: str
    root_cause: str
    fix: str

    def format(self) -> str:
        return (
            f"{self.path}:{self.line}: {self.what}\n"
            f"  Root cause: {self.root_cause}\n"
            f"  Fix: {self.fix}"
        )


def _is_swallowed_body(body: list[ast.stmt]) -> bool:
    if not body:
        return True
    for stmt in body:
        if isinstance(stmt, ast.Pass):
            continue
        if (
            isinstance(stmt, ast.Expr)
            and isinstance(stmt.value, ast.Constant)
            and stmt.value.value is Ellipsis
        ):
            continue
        return False
    return True


def _check_ast(path: Path, source: str) -> list[Violation]:
    violations: list[Violation] = []
    try:
        tree = ast.parse(source, filename=str(path))
    except SyntaxError as exc:
        violations.append(
            Violation(
                path=path,
                line=exc.lineno or 1,
                what=f"Python syntax error: {exc.msg}.",
                root_cause="Unparseable Python files cannot pass Tier 1 deterministic checks.",
                fix="Fix the syntax error before re-running check_python_slop.py.",
            )
        )
        return violations

    time_aliases: set[str] = set()
    sleep_aliases: set[str] = set()

    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            for alias in node.names:
                if alias.name == "time":
                    time_aliases.add(alias.asname or "time")
        elif isinstance(node, ast.ImportFrom) and node.module == "time":
            for alias in node.names:
                if alias.name == "sleep":
                    sleep_aliases.add(alias.asname or "sleep")

    for node in ast.walk(tree):
        if isinstance(node, ast.Call):
            is_time_sleep = False
            if (
                isinstance(node.func, ast.Attribute)
                and node.func.attr == "sleep"
                and isinstance(node.func.value, ast.Name)
                and node.func.value.id in time_aliases
            ):
                is_time_sleep = True
            elif isinstance(node.func, ast.Name) and node.func.id in sleep_aliases:
                is_time_sleep = True

            if is_time_sleep:
                violations.append(
                    Violation(
                        path=path,
                        line=node.lineno,
                        what="Banned time.sleep() call detected.",
                        root_cause="Arbitrary sleeps mask race conditions, slow down verification loops, and introduce flaky timing behavior.",
                        fix="Await a real condition, event, or injectable clock instead of sleeping.",
                    )
                )

        elif isinstance(node, ast.ExceptHandler):
            if node.type is None:
                violations.append(
                    Violation(
                        path=path,
                        line=node.lineno,
                        what="Bare 'except:' clause detected.",
                        root_cause="Bare except catches SystemExit, KeyboardInterrupt, and programming bugs, hiding real failures.",
                        fix="Catch the narrowest expected exception type and handle or re-raise it explicitly.",
                    )
                )
            elif _is_swallowed_body(node.body):
                violations.append(
                    Violation(
                        path=path,
                        line=node.lineno,
                        what="Swallowed exception ('except ...: pass' or '...') detected.",
                        root_cause="Silently ignoring exceptions hides broken state, failed I/O, and incomplete cutovers.",
                        fix="Handle the specific failure explicitly, return an error, or re-raise instead of swallowing it.",
                    )
                )

    return violations


def _is_approved_comment(text: str, line_no: int) -> bool:
    if line_no == 1 and text.startswith("#!"):
        return True
    body = text[1:].strip()
    if line_no in (1, 2) and ENCODING_RE.search(body):
        return True
    if APPROVED_TAG_RE.match(body):
        return True
    if APPROVED_TODO_RE.match(body):
        return True
    if NOQA_WITH_REASON_RE.match(body):
        return True
    if TYPE_IGNORE_WITH_REASON_RE.match(body):
        return True
    return False


def _check_comments(path: Path, source: str) -> list[Violation]:
    violations: list[Violation] = []
    try:
        tokens = tokenize.generate_tokens(io.StringIO(source).readline)
        for tok in tokens:
            if tok.type != tokenize.COMMENT:
                continue
            line_no = tok.start[0]
            if not _is_approved_comment(tok.string, line_no):
                violations.append(
                    Violation(
                        path=path,
                        line=line_no,
                        what=f"Disallowed comment: {tok.string}",
                        root_cause="Narrative comments, workaround notes, and bare suppression directives drift out of sync and defeat Tier 1 guardrails.",
                        fix=(
                            "Delete the comment and express intent with clear names/types or a docstring; "
                            "if recording a real constraint, use INVARIANT:, SECURITY:, SAFETY:, TODO(#id):, "
                            "'# noqa: CODE -- reason: <why>', or '# type: ignore[code] -- reason: <why>'."
                        ),
                    )
                )
    except tokenize.TokenError as exc:
        line_no = exc.args[1][0] if len(exc.args) > 1 and isinstance(exc.args[1], tuple) else 1
        violations.append(
            Violation(
                path=path,
                line=line_no,
                what=f"Tokenization error: {exc.args[0]}.",
                root_cause="Malformed Python tokens prevent deterministic comment inspection.",
                fix="Fix the syntax or unterminated string/bracket error in this file.",
            )
        )
    return violations


IGNORED_DIRS = frozenset(
    {".git", ".venv", "venv", "node_modules", "__pycache__", "dist", "build", "target"}
)


def _collect_python_files(args: list[str]) -> list[Path]:
    files: list[Path] = []
    for raw in args:
        target = Path(raw)
        if target.is_dir():
            for candidate in sorted(target.rglob("*.py")):
                rel_parts = candidate.relative_to(target).parts
                if any(part in IGNORED_DIRS for part in rel_parts[:-1]):
                    continue
                files.append(candidate)
        elif target.is_file():
            files.append(target)
        else:
            print(
                f"ERROR: Path not found: {raw}\n"
                "  Root cause: Requested target path does not exist.\n"
                "  Fix: Pass existing Python files or directories to check_python_slop.py.",
                file=sys.stderr,
            )
            sys.exit(2)
    return files


def check_file(path: Path) -> list[Violation]:
    source = path.read_text(encoding="utf-8")
    violations = _check_ast(path, source)
    violations.extend(_check_comments(path, source))
    violations.sort(key=lambda v: v.line)
    return violations


def main(argv: list[str]) -> int:
    if not argv or argv[0] in ("-h", "--help"):
        print("Usage: check_python_slop.py <file-or-dir> [...]")
        return 0 if argv else 2

    files = _collect_python_files(argv)
    all_violations: list[Violation] = []
    for path in files:
        all_violations.extend(check_file(path))

    if all_violations:
        for violation in all_violations:
            print(violation.format(), file=sys.stderr)
        print(
            f"FAILED: {len(all_violations)} Python slop violation(s) across {len(files)} file(s).",
            file=sys.stderr,
        )
        return 1

    print(f"OK: {len(files)} Python file(s) passed check_python_slop.py.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

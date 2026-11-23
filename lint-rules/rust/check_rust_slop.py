#!/usr/bin/env python3
"""Tier 1 Rust slop checker using Python stdlib only."""

from __future__ import annotations

import re
import sys
from dataclasses import dataclass
from pathlib import Path

APPROVED_LINE_TAG_RE = re.compile(r"^(?:SAFETY|INVARIANT|SECURITY):\s*\S+")
APPROVED_TODO_RE = re.compile(r"^TODO\(#[0-9A-Za-z_-]+\):\s*\S+")
ALLOW_ATTR_RE = re.compile(r"^\s*allow\s*\((.*)\)\s*$", re.DOTALL)
REASON_KV_RE = re.compile(r'\breason\s*=\s*(?:"(?:[^"\\]|\\.)+"|r(#*)"[^"]+"\1)')
BARE_IGNORE_RE = re.compile(r"^\s*ignore\s*$")
EMPTY_IGNORE_RE = re.compile(r'^\s*ignore\s*=\s*(?:""|r(#*)""\1)\s*$')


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


def _match_raw_string_start(src: str, pos: int) -> tuple[int, int] | None:
    """Return (content_start, hash_count) if a Rust raw string starts at pos."""
    n = len(src)
    idx = pos
    if src[idx] in ("b", "c") and idx + 1 < n and src[idx + 1] == "r":
        idx += 1
    if src[idx] != "r":
        return None
    if pos > 0 and (src[pos - 1].isalnum() or src[pos - 1] == "_"):
        return None
    idx += 1
    hashes = 0
    while idx < n and src[idx] == "#":
        hashes += 1
        idx += 1
    if idx < n and src[idx] == '"':
        return idx + 1, hashes
    return None


def _match_char_literal_end(src: str, pos: int) -> int | None:
    """Return index after closing quote if pos starts a char literal, else None."""
    n = len(src)
    if src[pos] != "'":
        return None
    idx = pos + 1
    if idx >= n or src[idx] in ("\n", "'"):
        return None
    if src[idx] == "\\":
        idx += 1
        if idx >= n:
            return None
        esc = src[idx]
        if esc == "x" and idx + 3 < n and src[idx + 3] == "'":
            return idx + 4
        if esc == "u" and idx + 1 < n and src[idx + 1] == "{":
            close = src.find("}", idx + 2)
            if close != -1 and close + 1 < n and src[close + 1] == "'":
                return close + 2
            return None
        if idx + 1 < n and src[idx + 1] == "'":
            return idx + 2
        return None
    if idx + 1 < n and src[idx + 1] == "'":
        return idx + 2
    return None


def _scan_rust(source: str) -> tuple[list[tuple[str, int, str]], list[tuple[int, str]]]:
    """Lex Rust source and return (comments, attributes) ignoring string literals."""
    comments: list[tuple[str, int, str]] = []
    attributes: list[tuple[int, str]] = []

    n = len(source)
    i = 0
    line = 1

    def skip_quoted_string(start: int) -> tuple[int, int]:
        j = start + 1
        lines_added = 0
        while j < n:
            ch = source[j]
            if ch == "\\":
                if j + 1 < n and source[j + 1] == "\n":
                    lines_added += 1
                j += 2
                continue
            if ch == "\n":
                lines_added += 1
            if ch == '"':
                return j + 1, lines_added
            j += 1
        return n, lines_added

    def skip_raw_string(content_start: int, hashes: int) -> tuple[int, int]:
        closing = '"' + ("#" * hashes)
        end_idx = source.find(closing, content_start)
        if end_idx == -1:
            return n, source.count("\n", content_start, n)
        after = end_idx + len(closing)
        return after, source.count("\n", content_start, after)

    def scan_block_comment(start: int, start_line: int) -> tuple[int, int, str]:
        j = start + 2
        depth = 1
        lines_added = 0
        while j < n and depth > 0:
            if source[j] == "/" and j + 1 < n and source[j + 1] == "*":
                depth += 1
                j += 2
            elif source[j] == "*" and j + 1 < n and source[j + 1] == "/":
                depth -= 1
                j += 2
            else:
                if source[j] == "\n":
                    lines_added += 1
                j += 1
        return j, start_line + lines_added, source[start:j]

    while i < n:
        ch = source[i]

        if ch == "\n":
            line += 1
            i += 1
            continue

        raw_match = _match_raw_string_start(source, i) if ch in ("r", "b", "c") else None
        if raw_match is not None:
            content_start, hashes = raw_match
            i, added = skip_raw_string(content_start, hashes)
            line += added
            continue

        if ch in ("b", "c") and i + 1 < n and source[i + 1] == '"':
            if i == 0 or not (source[i - 1].isalnum() or source[i - 1] == "_"):
                i, added = skip_quoted_string(i + 1)
                line += added
                continue

        if ch == '"':
            i, added = skip_quoted_string(i)
            line += added
            continue

        if ch == "b" and i + 1 < n and source[i + 1] == "'":
            if i == 0 or not (source[i - 1].isalnum() or source[i - 1] == "_"):
                char_end = _match_char_literal_end(source, i + 1)
                if char_end is not None:
                    i = char_end
                    continue

        if ch == "'":
            char_end = _match_char_literal_end(source, i)
            if char_end is not None:
                i = char_end
                continue
            i += 1
            continue

        if ch == "/" and i + 1 < n and source[i + 1] == "/":
            end = source.find("\n", i + 2)
            if end == -1:
                end = n
            comments.append(("line", line, source[i:end]))
            i = end
            continue

        if ch == "/" and i + 1 < n and source[i + 1] == "*":
            end, new_line, text = scan_block_comment(i, line)
            comments.append(("block", line, text))
            i = end
            line = new_line
            continue

        if ch == "#" and (
            (i + 1 < n and source[i + 1] == "[")
            or (i + 2 < n and source[i + 1] == "!" and source[i + 2] == "[")
        ):
            attr_line = line
            bracket_start = i + 2 if source[i + 1] == "!" else i + 1
            j = bracket_start + 1
            depth = 1
            attr_cur_line = line
            while j < n and depth > 0:
                c = source[j]
                if c == "\n":
                    attr_cur_line += 1
                    j += 1
                    continue
                rm = _match_raw_string_start(source, j) if c in ("r", "b", "c") else None
                if rm is not None:
                    j, added = skip_raw_string(rm[0], rm[1])
                    attr_cur_line += added
                    continue
                if c == '"':
                    j, added = skip_quoted_string(j)
                    attr_cur_line += added
                    continue
                if c == "/" and j + 1 < n and source[j + 1] == "/":
                    end = source.find("\n", j + 2)
                    if end == -1:
                        end = n
                    comments.append(("line", attr_cur_line, source[j:end]))
                    j = end
                    continue
                if c == "/" and j + 1 < n and source[j + 1] == "*":
                    block_start_line = attr_cur_line
                    end, attr_cur_line, text = scan_block_comment(j, attr_cur_line)
                    comments.append(("block", block_start_line, text))
                    j = end
                    continue
                if c == "[":
                    depth += 1
                elif c == "]":
                    depth -= 1
                j += 1
            inner = source[bracket_start + 1 : j - 1] if depth == 0 else source[bracket_start + 1 : j]
            attributes.append((attr_line, inner))
            i = j
            line = attr_cur_line
            continue

        i += 1

    return comments, attributes


def _is_approved_comment(kind: str, text: str) -> bool:
    if kind == "line":
        if text.startswith("///") and not text.startswith("////"):
            return True
        if text.startswith("//!"):
            return True
        body = text[2:].strip()
        if APPROVED_LINE_TAG_RE.match(body):
            return True
        if APPROVED_TODO_RE.match(body):
            return True
        return False

    if text.startswith("/**") and not text.startswith("/***") and text != "/**/":
        return True
    if text.startswith("/*!"):
        return True
    return False


def check_file(path: Path) -> list[Violation]:
    source = path.read_text(encoding="utf-8")
    comments, attributes = _scan_rust(source)
    violations: list[Violation] = []

    for kind, line_no, text in comments:
        if not _is_approved_comment(kind, text):
            preview = text.splitlines()[0]
            violations.append(
                Violation(
                    path=path,
                    line=line_no,
                    what=f"Disallowed Rust comment: {preview}",
                    root_cause="Explanatory and workaround comments drift out of sync and clutter code reviews.",
                    fix="Delete the comment and express intent via types/names or doc comments (///, //!); for real constraints, prefix with // SAFETY:, // INVARIANT:, // SECURITY:, or // TODO(#id):.",
                )
            )

    for line_no, attr in attributes:
        allow_match = ALLOW_ATTR_RE.match(attr)
        if allow_match:
            args = allow_match.group(1)
            if not REASON_KV_RE.search(args):
                violations.append(
                    Violation(
                        path=path,
                        line=line_no,
                        what=f"Bare #[allow(...)] attribute without reason: #[{attr.strip()}]",
                        root_cause="Suppressing Rust/Clippy lints without an explicit reason disables Tier 1 guardrails and hides defects.",
                        fix='Fix the underlying lint warning, or add reason = "<why>" (for example: #[allow(dead_code, reason = "FFI callback invoked by host")]).',
                    )
                )
            continue

        if BARE_IGNORE_RE.match(attr) or EMPTY_IGNORE_RE.match(attr):
            violations.append(
                Violation(
                    path=path,
                    line=line_no,
                    what=f"Bare #[ignore] attribute without a reason string: #[{attr.strip()}]",
                    root_cause="Ignoring tests without justification weakens test coverage and hides regressions.",
                    fix='Fix and re-enable the test, or document an approved external dependency with #[ignore = "<reason>"].',
                )
            )

    violations.sort(key=lambda v: v.line)
    return violations


IGNORED_DIRS = frozenset({".git", "target", "node_modules", "dist", "build"})


def _collect_rust_files(args: list[str]) -> list[Path]:
    files: list[Path] = []
    for raw in args:
        target = Path(raw)
        if target.is_dir():
            for candidate in sorted(target.rglob("*.rs")):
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
                "  Fix: Pass existing Rust files or directories to check_rust_slop.py.",
                file=sys.stderr,
            )
            sys.exit(2)
    return files


def main(argv: list[str]) -> int:
    if not argv or argv[0] in ("-h", "--help"):
        print("Usage: check_rust_slop.py <file-or-dir> [...]")
        return 0 if argv else 2

    files = _collect_rust_files(argv)
    all_violations: list[Violation] = []
    for path in files:
        all_violations.extend(check_file(path))

    if all_violations:
        for violation in all_violations:
            print(violation.format(), file=sys.stderr)
        print(
            f"FAILED: {len(all_violations)} Rust slop violation(s) across {len(files)} file(s).",
            file=sys.stderr,
        )
        return 1

    print(f"OK: {len(files)} Rust file(s) passed check_rust_slop.py.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

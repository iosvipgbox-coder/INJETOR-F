#!/usr/bin/env python3
"""Fail fast when a Swift source ends with an unclosed delimiter."""
from pathlib import Path
import sys

PAIRS = {"(": ")", "[": "]", "{": "}"}
OPEN = set(PAIRS)
CLOSE = set(PAIRS.values())

def validate(path: Path) -> list[str]:
    text = path.read_text(encoding="utf-8")
    stack: list[tuple[str, int]] = []
    i = 0
    line = 1
    in_string = False
    in_char = False
    escaped = False
    line_comment = False
    block_depth = 0
    errors: list[str] = []
    while i < len(text):
        c = text[i]
        n = text[i + 1] if i + 1 < len(text) else ""
        if c == "\n":
            line += 1
            line_comment = False
            i += 1
            continue
        if line_comment:
            i += 1
            continue
        if block_depth:
            if c == "/" and n == "*":
                block_depth += 1; i += 2; continue
            if c == "*" and n == "/":
                block_depth -= 1; i += 2; continue
            i += 1; continue
        if not in_string and not in_char and c == "/" and n == "/":
            line_comment = True; i += 2; continue
        if not in_string and not in_char and c == "/" and n == "*":
            block_depth = 1; i += 2; continue
        if in_string or in_char:
            if escaped:
                escaped = False
            elif c == "\\":
                escaped = True
            elif (in_string and c == '"') or (in_char and c == "'"):
                in_string = False; in_char = False
            i += 1; continue
        if c == '"': in_string = True; i += 1; continue
        if c == "'": in_char = True; i += 1; continue
        if c in OPEN:
            stack.append((c, line))
        elif c in CLOSE:
            if not stack or PAIRS[stack[-1][0]] != c:
                errors.append(f"{path}:{line}: unmatched {c}")
            else:
                stack.pop()
        i += 1
    if block_depth: errors.append(f"{path}:{line}: unterminated block comment")
    if in_string or in_char: errors.append(f"{path}:{line}: unterminated string/character literal")
    for opening, opening_line in reversed(stack):
        errors.append(f"{path}:{opening_line}: missing {PAIRS[opening]} for {opening}")
    return errors

files = [Path(arg) for arg in sys.argv[1:]] or sorted(Path("ThreeOneOSFive").rglob("*.swift"))
errors = [error for path in files for error in validate(path)]
if errors:
    print("\n".join(errors), file=sys.stderr)
    raise SystemExit(1)
print(f"Swift structure OK: {len(files)} file(s)")

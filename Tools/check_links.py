#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# ///

# This source file is part of the Swift open source project
#
# Copyright (c) 2026 Apple Inc. and the Swift project authors.
# Licensed under Apache License v2.0 with Runtime Library Exception
#
# See https://swift.org/LICENSE.txt for license information

"""Validate internal repo paths and DocC article links."""

import argparse
import os
import re
import sys
from pathlib import Path

SKIP_DIRS = {".git", ".build", ".swiftpm", ".worktrees", "build"}
GITHUB_RE = re.compile(
    r"https://github\.com/(?:swiftlang|apple)/swift-embedded-examples/"
    r"(tree|blob)/main/([^\s\"')\]>#?]+)"
)
DOCC_RE = re.compile(
    r"https://docs\.swift\.org/"
    r"(?:embedded/documentation/embedded|latest/documentation/embeddedswift)"
    r"/([A-Za-z0-9_-]+)"
)
MD_LINK_RE = re.compile(r"!?\[[^\]]*\]\(([^)\s#?]+)")


def scan_files(root: Path, suffixes: set[str]):
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIRS)
        for name in sorted(filenames):
            path = Path(dirpath) / name
            if path.suffix.lower() in suffixes:
                yield path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--external-dir", type=Path)
    parser.add_argument("--warn-only", action="store_true")
    args = parser.parse_args()

    repo = Path(__file__).resolve().parent.parent
    docc = repo / "Sources" / "EmbeddedSwift" / "EmbeddedSwift.docc"
    slugs = {p.stem.lower() for p in docc.rglob("*.md")}

    scan_root = args.external_dir.resolve() if args.external_dir else repo
    suffixes = {".md", ".yml", ".yaml", ".html"} if args.external_dir else {".md"}
    errors: list[str] = []

    for path in scan_files(scan_root, suffixes):
        rel = path.relative_to(scan_root)
        check_rel = args.external_dir is None and docc not in path.parents
        for i, line in enumerate(path.read_text(errors="replace").splitlines(), 1):
            for kind, raw in GITHUB_RE.findall(line):
                sub = raw.rstrip(".,;:/)")
                target = repo / sub
                if not target.exists():
                    errors.append(f"{rel}:{i}: missing '{sub}'")
                elif kind == "tree" and not target.is_dir():
                    errors.append(f"{rel}:{i}: expected directory '{sub}'")
                elif kind == "blob" and not target.is_file():
                    errors.append(f"{rel}:{i}: expected file '{sub}'")

            for slug in DOCC_RE.findall(line):
                if slug.lower() not in slugs:
                    errors.append(f"{rel}:{i}: unknown DocC article '{slug}'")

            if check_rel:
                for raw in MD_LINK_RE.findall(line):
                    if raw.startswith(("http://", "https://", "mailto:")):
                        continue
                    target = (
                        repo / raw.lstrip("/")
                        if raw.startswith("/")
                        else (path.parent / raw).resolve()
                    )
                    if not target.exists():
                        errors.append(f"{rel}:{i}: missing relative path '{raw}'")

    prefix = "::warning::" if args.warn_only else "error: "
    for err in errors:
        print(f"{prefix}{err}", file=sys.stdout if args.warn_only else sys.stderr)
    return 0 if (args.warn_only or not errors) else 1


if __name__ == "__main__":
    raise SystemExit(main())

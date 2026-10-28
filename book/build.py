"""Build and validate the Phocon Cookbook PDF.

Steps:
1. Find every src("<rev>", "<path>") listing used by the chapters.
2. Export each file from git (`git show <rev>:<path>`) into _listings/<rev>/<path>,
   so the book always shows code that really exists at that commit.
3. Refuse to build if a HEAD listing differs from the working tree
   (the book would otherwise show code you have not committed yet).
4. Compile with Typst and run basic checks on the resulting PDF.

Usage:  book/.venv/bin/python book/build.py
"""

import re
import subprocess
import sys
from pathlib import Path

import typst
from pypdf import PdfReader

BOOK = Path(__file__).resolve().parent
REPO = BOOK.parent
LISTINGS = BOOK / "_listings"
OUT = BOOK / "out" / "phocon-cookbook.pdf"
MAX_LINE = 92  # wider lines would wrap inside code blocks

SRC_CALL = re.compile(r'src\(\s*"([^"]+)"\s*,\s*"([^"]+)"')


def git(*args: str) -> str:
    return subprocess.run(
        ["git", "-C", str(REPO), *args], check=True, capture_output=True, text=True
    ).stdout


def collect_listings() -> set[tuple[str, str]]:
    found = set()
    for typ in BOOK.rglob("*.typ"):
        if ".venv" in typ.parts:
            continue
        found.update(SRC_CALL.findall(typ.read_text()))
    return found


def export(listings: set[tuple[str, str]]) -> list[str]:
    problems = []
    for rev, path in sorted(listings):
        try:
            content = git("show", f"{rev}:{path}")
        except subprocess.CalledProcessError:
            problems.append(f"{path} does not exist at {rev}")
            continue
        if rev == "HEAD" and (REPO / path).read_text() != content:
            problems.append(f"{path} has uncommitted changes (book would show stale code)")
        for n, line in enumerate(content.splitlines(), 1):
            if len(line) > MAX_LINE:
                problems.append(f"{rev}:{path}:{n} is {len(line)} chars (max {MAX_LINE})")
        target = LISTINGS / rev / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content)
    return problems


def chapter_titles() -> list[str]:
    main = (BOOK / "phocon-cookbook.typ").read_text()
    titles = []
    for inc in re.findall(r'#include "([^"]+)"', main):
        text = (BOOK / inc).read_text()
        m = re.search(r"^= (.+)$", text, re.MULTILINE)
        if m:
            title = re.sub(r"\s*<[^>]+>$", "", m.group(1)).strip()
            titles.append(title.replace("`", ""))  # bookmarks drop markup
    return titles


def validate(pdf: Path) -> list[str]:
    problems = []
    reader = PdfReader(pdf)
    bookmarks = []

    def walk(items):
        for item in items:
            if isinstance(item, list):
                walk(item)
            else:
                bookmarks.append(item.title)

    walk(reader.outline)
    for title in chapter_titles():
        if not any(title in b for b in bookmarks):
            problems.append(f"chapter missing from PDF bookmarks: {title}")
    text = "".join(page.extract_text() or "" for page in reader.pages)
    if "Contents" not in text:
        problems.append("table of contents not found")
    print(f"PDF: {len(reader.pages)} pages, {len(bookmarks)} bookmarks")
    return problems


def main() -> int:
    listings = collect_listings()
    problems = export(listings)
    if problems:
        print("Listing problems:\n  " + "\n  ".join(problems))
        return 1
    print(f"exported {len(listings)} listings")

    OUT.parent.mkdir(exist_ok=True)
    typst.compile(str(BOOK / "phocon-cookbook.typ"), output=str(OUT), root=str(BOOK))
    problems = validate(OUT)
    if problems:
        print("PDF problems:\n  " + "\n  ".join(problems))
        return 1
    print(f"OK: {OUT.relative_to(REPO)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

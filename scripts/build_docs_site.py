#!/usr/bin/env python3
"""Assemble the source tree for the unified Orinex documentation site.

The core docs live in ``docs/``. The sibling repositories keep their user
    documentation in their README files. This script copies the core docs into a
MkDocs source tree and fetches each sibling README, rewriting links that point
at files in that repository to GitHub URLs so the published page works on its
own. It also normalizes the README headers so headings, taglines and badges
render cleanly and consistently.
"""

from __future__ import annotations

import argparse
import os
import posixpath
import re
import shutil
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ORG = "Orinex-Soroban"
SIBLING_REPOS = ("orinex-client", "orinex-relay", "orinex-console")
EXCLUDED_CORE_FILES = {"SUMMARY.md", ".gitbook.yaml"}

MD_LINK_RE = re.compile(r"(\]\()([^)\s]+)((?:\s+[\"'][^)]*[\"'])?\))")
REFERENCE_LINK_RE = re.compile(r"^(\s*\[[^\]]+\]:\s*)(\S+)(.*)$", re.MULTILINE)
HTML_ATTR_RE = re.compile(r"(\b(href|src)=[\"'])([^\"']+)([\"'])")
IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".gif", ".svg", ".webp", ".avif", ".ico", ".bmp"}
LEADING_COMMENT_RE = re.compile(r"\A(?:\s*<!--.*?-->\s*)+", re.DOTALL)
CENTERED_DIV_RE = re.compile(
    r"\A\s*<div\s+align=[\"']center[\"']\s*>\s*(.*?)\s*</div>\s*",
    re.DOTALL | re.IGNORECASE,
)
CENTERED_TITLE_RE = re.compile(
    r"\A\s*<p\s+align=[\"']center[\"']\s*>\s*"
    r"<strong>[^<]*</strong>\s*<br\s*/?>\s*"
    r"<sub>(.*?)</sub>\s*</p>\s*",
    re.DOTALL | re.IGNORECASE,
)
BOLD_LINE_RE = re.compile(r"\*\*(.+)\*\*")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out",
        default=str(ROOT / ".docs-site"),
        help="output directory for the MkDocs source tree (default: .docs-site)",
    )
    parser.add_argument(
        "--repos-dir",
        default=os.environ.get("ORINEX_REPOS_DIR", str(ROOT / ".repos")),
        help="optional directory with local checkouts of sibling repositories",
    )
    parser.add_argument(
        "--ref",
        default=os.environ.get("ORINEX_DOCS_REF", "main"),
        help="git ref used when fetching sibling README files (default: main)",
    )
    return parser.parse_args()


def read_readme(repo: str, repos_dir: Path, ref: str) -> tuple[str, str]:
    local = repos_dir / repo / "README.md"
    if local.is_file():
        return local.read_text(encoding="utf-8"), str(local)

    url = f"https://raw.githubusercontent.com/{ORG}/{repo}/{ref}/README.md"
    request = urllib.request.Request(url, headers={"User-Agent": "orinex-docs-builder"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.read().decode("utf-8"), url
    except (urllib.error.URLError, OSError) as exc:
        raise SystemExit(f"error: cannot read README for {repo} from {url}: {exc}") from exc


def rewrite_target(target: str, repo: str, ref: str, is_image: bool) -> str:
    if not target:
        return target
    lowered = target.lower()
    if lowered.startswith(("http://", "https://", "mailto:", "tel:", "data:", "#", "<")):
        return target
    if target.startswith("/"):
        raw_path = target.lstrip("/")
    else:
        raw_path = target[2:] if target.startswith("./") else target

    path, _, fragment = raw_path.partition("#")
    path, _, query = path.partition("?")
    if not path:
        return target

    normalized = posixpath.normpath(path)
    if normalized == ".." or normalized.startswith("../"):
        return target

    if is_image:
        base = f"https://raw.githubusercontent.com/{ORG}/{repo}/{ref}/"
    else:
        base = f"https://github.com/{ORG}/{repo}/blob/{ref}/"

    url = base + normalized
    if query:
        url += f"?{query}"
    if fragment:
        url += f"#{fragment}"
    return url


def rewrite_links(markdown: str, repo: str, ref: str) -> str:
    def markdown_link(match: re.Match[str]) -> str:
        prefix, target, suffix = match.group(1), match.group(2), match.group(3)
        path = target.split("#", 1)[0].split("?", 1)[0]
        is_image = posixpath.splitext(path)[1].lower() in IMAGE_EXTENSIONS
        return prefix + rewrite_target(target, repo, ref, is_image) + suffix

    def reference_link(match: re.Match[str]) -> str:
        prefix, target, suffix = match.group(1), match.group(2), match.group(3)
        return prefix + rewrite_target(target, repo, ref, False) + suffix

    def html_attr(match: re.Match[str]) -> str:
        prefix, attr, target, suffix = match.group(1), match.group(2), match.group(3), match.group(4)
        return prefix + rewrite_target(target, repo, ref, attr == "src") + suffix

    markdown = MD_LINK_RE.sub(markdown_link, markdown)
    markdown = REFERENCE_LINK_RE.sub(reference_link, markdown)
    markdown = HTML_ATTR_RE.sub(html_attr, markdown)
    return markdown


def normalize_readme(markdown: str) -> str:
    """Make a sibling README header render as a normal docs page."""
    text = markdown.lstrip("\ufeff").replace("\r\n", "\n").replace("\r", "\n")
    text = LEADING_COMMENT_RE.sub("", text).lstrip()

    # Python-Markdown does not parse Markdown inside raw HTML blocks. If a
    # README wraps its Markdown header in a centered div, unwrap the div.
    centered = CENTERED_DIV_RE.match(text)
    if centered:
        rest = text[centered.end():]
        text = centered.group(1).strip()
        if rest.strip():
            text += "\n\n" + rest.lstrip()
    else:
        # Other READMEs repeat the repository name in a centered HTML title
        # block above the Markdown H1. Keep its tagline and drop the duplicate.
        title = CENTERED_TITLE_RE.match(text)
        if title:
            tagline = " ".join(title.group(1).split())
            rest = text[title.end():].lstrip()
            lines = rest.splitlines()
            if lines and lines[0].startswith("# "):
                lines[1:1] = ["", f"*{tagline}*"]
                rest = "\n".join(lines)
                if not rest.endswith("\n"):
                    rest += "\n"
            text = rest

    lines = text.splitlines()
    if lines and lines[0].startswith("# "):
        index = 1
        while index < len(lines) and not lines[index].strip():
            index += 1
        bold = BOLD_LINE_RE.fullmatch(lines[index].strip()) if index < len(lines) else None
        if bold:
            lines[index] = f"*{bold.group(1)}*"
        text = "\n".join(lines)

    # Drop the horizontal rule that READMEs place under the header.
    header_end = text.find("\n## ")
    if header_end != -1:
        header = re.sub(r"(?m)^---\s*$\n?", "", text[:header_end], count=1)
        text = header + text[header_end:]
    else:
        text = re.sub(r"(?m)^---\s*$\n?", "", text, count=1)

    return text.strip() + "\n"


def ignore_core_files(directory: str, names: list[str]) -> set[str]:
    return {name for name in names if name in EXCLUDED_CORE_FILES}


def main() -> int:
    args = parse_args()
    out = Path(args.out)
    repos_dir = Path(args.repos_dir)

    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)

    shutil.copytree(ROOT / "docs", out / "core", ignore=ignore_core_files)
    shutil.copy2(ROOT / "docs-site" / "index.md", out / "index.md")

    repos_out = out / "repos"
    repos_out.mkdir()
    for repo in SIBLING_REPOS:
        readme, source = read_readme(repo, repos_dir, args.ref)
        page = normalize_readme(rewrite_links(readme, repo, args.ref))
        (repos_out / f"{repo}.md").write_text(page, encoding="utf-8")
        print(f"docs: {repo}/README.md <- {source}")

    print(f"docs: core docs and index -> {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

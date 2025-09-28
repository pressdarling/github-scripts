#!/usr/bin/env python3
"""
Renders a GitHub Pull Request into a Markdown document.

This script fetches PR details, including the description, full diff, and review
comments, and formats them into a single Markdown output. It requires the
GitHub CLI ('gh') to be installed and authenticated.

Usage:
    python pr2md.py <pr_number> <repo> [--reviewer <login>]

Example:
    python pr2md.py 123 facebook/react
    python pr2md.py 456 my-org/my-repo --reviewer "user-login"
"""
import argparse
import json
import shutil
import subprocess
import sys
from collections import defaultdict
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Tuple


def _run(cmd: List[str]) -> Tuple[int, str, str]:
    """Executes a shell command and captures its output.

    Args:
        cmd: A list of strings representing the command and its arguments.

    Returns:
        A tuple containing the return code, stdout, and stderr.
    """
    proc = subprocess.run(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=False,
    )
    return proc.returncode, proc.stdout, proc.stderr


def require_gh():
    """Checks for the presence of the GitHub CLI 'gh' and exits if not found.

    This function ensures that the necessary dependency for interacting with the
    GitHub API is available in the system's PATH.
    """
    if shutil.which("gh") is None:
        print("Error: GitHub CLI 'gh' not found. Please install and authenticate.", file=sys.stderr)
        sys.exit(1)


def iso_to_utc_str(iso: Optional[str]) -> str:
    """Converts an ISO 8601 timestamp to a human-readable UTC string.

    Handles both 'Z' (Zulu) and offset formats.

    Args:
        iso: The ISO 8601 formatted timestamp string.

    Returns:
        A string in "YYYY-MM-DD HH:MM:SS UTC" format, or the original
        string if conversion fails.
    """
    if not iso:
        return ""
    try:
        # Handle both Z and offset formats
        if iso.endswith("Z"):
            dt = datetime.fromisoformat(iso.replace("Z", "+00:00"))
        else:
            dt = datetime.fromisoformat(iso)
        dt_utc = dt.astimezone(timezone.utc)
        return dt_utc.strftime("%Y-%m-%d %H:%M:%S UTC")
    except Exception:
        return iso


def pr_view(repo: str, pr_number: int) -> Dict[str, Any]:
    """Fetches main details of a pull request using the 'gh' CLI.

    Args:
        repo: The repository in 'owner/repo' format.
        pr_number: The pull request number.

    Returns:
        A dictionary containing the PR's details. Exits if the fetch fails.
    """
    fields = [
        "number",
        "title",
        "body",
        "url",
        "author",
        "createdAt",
        "updatedAt",
        "additions",
        "deletions",
        "changedFiles",
        "commits",
    ]
    cmd = ["gh", "pr", "view", str(pr_number), "-R", repo, "--json", ",".join(fields)]
    code, out, err = _run(cmd)
    if code != 0:
        print(f"Error: failed to fetch PR via gh: {err.strip()}", file=sys.stderr)
        sys.exit(1)
    try:
        return json.loads(out)
    except json.JSONDecodeError as e:
        print(f"Error: failed to parse gh JSON output: {e}", file=sys.stderr)
        sys.exit(1)


def pr_diff(repo: str, pr_number: int) -> str:
    """Fetches the unified diff (patch) for a pull request.

    Args:
        repo: The repository in 'owner/repo' format.
        pr_number: The pull request number.

    Returns:
        A string containing the full diff. Exits if the fetch fails.
    """
    # --patch to include unified diff patch format; color never for clean markdown
    cmd = ["gh", "pr", "diff", str(pr_number), "-R", repo, "--patch", "--color=never"]
    code, out, err = _run(cmd)
    if code != 0:
        print(f"Error: failed to fetch PR diff: {err.strip()}", file=sys.stderr)
        sys.exit(1)
    return out.rstrip()


def pr_review_comments(repo: str, pr_number: int) -> List[Dict[str, Any]]:
    """Fetches all review comments from a pull request.

    Paginates through the GitHub API to retrieve all code review comments.

    Args:
        repo: The repository in 'owner/repo' format.
        pr_number: The pull request number.

    Returns:
        A list of dictionaries, where each dictionary represents a comment.
    """
    all_comments: List[Dict[str, Any]] = []
    page = 1
    while True:
        path = f"/repos/{repo}/pulls/{pr_number}/comments?per_page=100&page={page}"
        code, out, err = _run(["gh", "api", path])
        if code != 0:
            print(f"Error: failed to fetch review comments: {err.strip()}", file=sys.stderr)
            sys.exit(1)
        try:
            batch = json.loads(out)
        except json.JSONDecodeError:
            print("Error: could not parse review comments JSON.", file=sys.stderr)
            sys.exit(1)
        if not batch:
            break
        all_comments.extend(batch)
        if len(batch) < 100:
            break
        page += 1
        if page > 10:  # safety cap
            print("Warning: Hit safety cap of 10 pages for review comments.", file=sys.stderr)
            break
    return all_comments


def blockquote(text: str) -> str:
    """Formats text as a Markdown blockquote.

    Args:
        text: The string to format.

    Returns:
        A new string with each line prefixed by '> '.
    """
    lines = text.splitlines() or [""]
    return "\n".join("> " + ln for ln in lines)


def format_header(pr: Dict[str, Any]) -> str:
    """Formats the main header section of the Markdown output.

    Args:
        pr: A dictionary containing the PR's details.

    Returns:
        A string containing the formatted Markdown header.
    """
    number = pr.get("number")
    title = pr.get("title", "")
    url = pr.get("url", "")
    author_login = (pr.get("author") or {}).get("login", "")
    created = iso_to_utc_str(pr.get("createdAt"))
    updated = iso_to_utc_str(pr.get("updatedAt"))
    additions = pr.get("additions", 0)
    deletions = pr.get("deletions", 0)
    changed_files = pr.get("changedFiles", 0)

    # Handle both list-based and totalCount-based commit info
    commits_obj = pr.get("commits")
    commits_count: Optional[int] = None
    if isinstance(commits_obj, dict):
        if "totalCount" in commits_obj and isinstance(commits_obj["totalCount"], (int, float)):
            commits_count = int(commits_obj["totalCount"])  # GraphQL connection
        elif "nodes" in commits_obj and isinstance(commits_obj["nodes"], list):
            commits_count = len(commits_obj["nodes"])  # Fallback
    elif isinstance(commits_obj, list):
        commits_count = len(commits_obj)
    elif isinstance(commits_obj, (int, float)):
        commits_count = int(commits_obj)

    commits_str = str(commits_count) if commits_count is not None else "?"

    lines = [
        f"# PR #{number}: {title}",
        "",
        f"- URL: {url}",
        f"- Author: {author_login}",
        f"- Created: {created}",
        f"- Updated: {updated}",
        f"- Changes: +{additions}/-{deletions}, Files changed: {changed_files}, Commits: {commits_str}",
    ]
    return "\n".join(lines)


def format_description(body: Optional[str]) -> str:
    """Formats the PR description section.

    Args:
        body: The raw text of the PR description.

    Returns:
        A formatted Markdown section.
    """
    desc = (body or "").strip()
    if not desc:
        desc = "(No description.)"
    return f"\n## Description\n\n{desc}\n"


def format_diff(diff_text: str) -> str:
    """Formats the diff text into a Markdown code block.

    Args:
        diff_text: The unified diff string.

    Returns:
        A formatted Markdown section with a 'diff' language identifier.
    """
    return f"\n## Full Diff\n\n```diff\n{diff_text}\n```\n"


def format_review_comments(comments: List[Dict[str, Any]], reviewer: Optional[str]) -> str:
    """Formats review comments, grouped by file path.

    Args:
        comments: A list of comment dictionaries from the GitHub API.
        reviewer: An optional reviewer login to filter comments by.

    Returns:
        A formatted Markdown section for review comments.
    """
if reviewer:
        reviewer_lc = reviewer.lower()
        comments = [
            c for c in comments
            if (c.get("user") or {}).get("login", "").lower() == reviewer_lc
        ]

    if not comments:
        return "\n## Review Comments\n\n(No review comments.)\n"

    # Group by file path, preserving PR order but sort paths for stable output
    by_path: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    for c in comments:
        by_path[c.get("path", "(unknown)")].append(c)

    out_lines: List[str] = ["\n## Review Comments\n"]
    for path in sorted(by_path.keys()):
        out_lines.append(f"### {path}\n")
        for c in by_path[path]:
            created = iso_to_utc_str(c.get("created_at"))
            url = c.get("html_url", "")
            diff_hunk = c.get("diff_hunk", "").rstrip()
            body = c.get("body", "")
            out_lines.append(f"- Created: {created} | Link: {url}")
            out_lines.append("")
            if diff_hunk:
                out_lines.append("```diff")
                out_lines.append(diff_hunk)
                out_lines.append("```")
                out_lines.append("")
            if body:
                out_lines.append(blockquote(body))
                out_lines.append("")
    return "\n".join(out_lines).rstrip() + "\n"


def main():
    """Main entry point for the script."""
    parser = argparse.ArgumentParser(
        prog="pr2md",
        description=(
            "Render a GitHub PR into Markdown including description, full diff, and review comments.\n"
            "Requires GitHub CLI (gh) to be installed and authenticated."
        ),
    )
    parser.add_argument("pr_number", type=int, help="Pull request number")
    parser.add_argument("repo", help="Repository in 'owner/repo' form")
    parser.add_argument("--reviewer", help="Only include comments from this reviewer (login)")

    args = parser.parse_args()

    require_gh()

    pr = pr_view(args.repo, args.pr_number)
    diff_text = pr_diff(args.repo, args.pr_number)
    comments = pr_review_comments(args.repo, args.pr_number)

    parts = [
        format_header(pr),
        format_description(pr.get("body")),
        format_diff(diff_text),
        format_review_comments(comments, args.reviewer),
    ]
    sys.stdout.write("\n".join(p.rstrip() for p in parts if p))


if __name__ == "__main__":
    main()

#!/usr/bin/env bash
#
# Quick GitHub Issue Overview
#
# Description:
#   This script provides a quick, high-level overview of issues within the
#   current GitHub repository context. It displays recent issues, allows for
#   searching, shows overall statistics, and cross-references issue mentions
#   in a local `backlog/` directory.
#
# Usage:
#   ./fetch-issues-quick.sh [search-term1] [search-term2] ...
#
# Arguments:
#   search-term: Optional. One or more terms to search for in the issues.
#
# Dependencies:
#   - GitHub CLI (gh): For all interactions with the GitHub API.
#   - ripgrep (rg): Used for searching the `backlog/` directory.
#

echo "GitHub Issues Quick Overview"
echo ""
# Display the current repository being analyzed.
echo "Current repo: $(gh repo view --json nameWithOwner --jq '.nameWithOwner')"

# --- Section: Recent Issues ---
echo ""
echo "🏷️  Recent Issues:"
# Fetch the 5 most recently updated open issues.
# The `jq` command formats the output for readability.
gh issue list --state open --limit 5 --json number,title,state,labels,assignees,updatedAt,comments \
  --jq '.[] | "🔶 #\(.number): \(.title)\n   📅 \(.updatedAt[:10]) | 💬 \(.comments) comments | 🏷️ \([.labels[].name] | join(", "))"' \
  || echo "Error: Failed to retrieve recent issues."

# --- Section: Search Results ---
# If command-line arguments are provided, use them as search terms.
if [ "$#" -gt 0 ]; then
  echo ""
  echo "🔍 Search Results for: $@"
  # Search for issues matching the provided terms.
  # The `jq` filter formats the output, showing an open (🔶) or closed (✅) icon.
  gh issue list --search "$*" --limit 10 --json number,title,state,labels,updatedAt,url \
    --jq '.[] | "[\(.state == "open" | if . then "🔶" else "✅" end)] #\(.number): \(.title)\n   🔗 \(.url)\n   📅 \(.updatedAt[:10]) | 🏷️ \([.labels[].name] | join(", "))"' \
    || echo "Error: Failed to retrieve search results."
fi

# --- Section: Quick Stats ---
echo ""
echo "📊 Issue Statistics:"
# Fetch up to 1000 issues to calculate statistics on their states (open/closed).
gh issue list --state all --limit 1000 --json state \
  --jq 'group_by(.state) | map({state: .[0].state, count: length}) | .[] | "   \(.state | ascii_upcase): \(.count)"' \
  || echo "Error: Failed to retrieve issue statistics."

# --- Section: Backlog Cross-Reference ---
echo ""
echo "🔗 Backlog References:"
# Check if a 'backlog/' directory exists to cross-reference issues.
if ls backlog/ &>/dev/null; then
  # Use ripgrep to find all occurrences of issue numbers (e.g., #123).
  # Then, count, sort, and display the top 10 most mentioned issues.
  rg -o '#\d+' backlog/ | sort | uniq -c | sort -nr | head -10 | while read -r count issue; do
    echo "   $issue mentioned $count times in backlog"
  done || echo "Error: Failed to process backlog references."
else
  echo "   (No 'backlog/' directory found for cross-referencing.)"
fi
echo ""
echo "Done."
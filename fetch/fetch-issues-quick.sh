#!/usr/bin/env bash
# Retrieve and analyse GitHub issues with filtering and search capabilities

echo "GitHub Issues script"
echo ""
echo "Current repo: $(gh repo view --json nameWithOwner --jq '.nameWithOwner')"

## Recent Issues
echo "Recent Issues:"
gh issue list --state open --limit 5 --json number,title,state,labels,assignees,updatedAt,comments \
  --jq '.[] | "🔶 #\(.number): \(.title)\n   📅 \(.updatedAt[:10]) | 💬 \(.comments) comments | 🏷️ \([.labels[].name] | join(", "))"' \
  || echo "Error retrieving recent issues."

## Parse "$@" for terms and search the results
if [ "$#" -gt 0 ]; then
  echo ""
  echo "Search Results for: $@"
  gh issue list --search "$*" --limit 10 --json number,title,state,labels,updatedAt,url \
    --jq '.[] | "[\(.state == "open" | if . then "🔶" else "✅" end)] #\(.number): \(.title)\n   🔗 \(.url)\n   📅 \(.updatedAt[:10]) | 🏷️ \([.labels[].name] | join(", "))"' \
    || echo "Error retrieving search results."
fi

## Quick stats
echo ""
echo "📊 Issue Statistics:"
gh issue list --state all --limit 1000 --json state \
  --jq 'group_by(.state) | map({state: .[0].state, count: length}) | .[] | "   \(.state | ascii_upcase): \(.count)"' \
  || echo "Error retrieving issue statistics."

## Cross-Reference with Backlog
echo ""
echo "🔗 Backlog References:"
if ls backlog/ &>/dev/null; then
  rg -o '#\d+' backlog/ | sort | uniq -c | sort -nr | head -10 | while read -r count issue; do
    echo "   $issue mentioned $count times in backlog"
  done || echo "Error processing backlog references."
else
  echo "   No backlog directory found."
fi
echo ""
echo "Done."
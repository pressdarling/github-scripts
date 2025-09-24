#!/bin/bash
# analyse GitHub Repository Activity
# Provides insights into repository health, contributor activity, and trends
# Usage: ./analyse-activity.sh <owner/repo> [period]

set -euo pipefail

# Parse arguments
REPO="${1:-}"
PERIOD="${2:-30}"  # Days to analyse (default: 30)

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m'

# Help function
show_help() {
    cat << EOF
Usage: $0 <owner/repo> [period]

Arguments:
  owner/repo    GitHub repository (e.g., microsoft/vscode)
  period        Days to analyse (default: 30)

Examples:
  $0 facebook/react          # analyse last 30 days
  $0 nodejs/node 90          # analyse last 90 days
  $0 torvalds/linux 7        # analyse last week

The script provides:
  - Repository overview and stats
  - Recent activity summary
  - Contributor insights
  - Issue and PR velocity
  - Response time metrics
  - Activity trends

EOF
    exit 0
}

# Validate arguments
if [ -z "$REPO" ] || [ "$REPO" = "--help" ] || [ "$REPO" = "-h" ]; then
    show_help
fi

if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo -e "${RED}Error: Repository must be in format 'owner/repo'${NC}"
    exit 1
fi

# Check GitHub CLI
if ! command -v gh &> /dev/null; then
    echo -e "${RED}Error: GitHub CLI (gh) is not installed${NC}"
    exit 1
fi

# Calculate date range
if [[ "$OSTYPE" == "darwin"* ]]; then
    # macOS
    SINCE_DATE=$(date -v-${PERIOD}d '+%Y-%m-%d')
else
    # Linux
    SINCE_DATE=$(date -d "$PERIOD days ago" '+%Y-%m-%d')
fi

# Header
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}     GitHub Repository Activity Analysis${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${YELLOW}Repository:${NC} $REPO"
echo -e "${YELLOW}Period:${NC} Last $PERIOD days (since $SINCE_DATE)"
echo ""

# Repository Overview
echo -e "${GREEN}📊 Repository Overview${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

gh api "repos/$REPO" --jq '
  "  Stars: \(.stargazers_count | tostring | gsub("(?<a>[0-9])(?=([0-9]{3})+$)"; "\(.a),"))\n" +
  "  Forks: \(.forks_count)\n" +
  "  Open Issues: \(.open_issues_count)\n" +
  "  Language: \(.language // "Not specified")\n" +
  "  Default Branch: \(.default_branch)\n" +
  "  Created: \(.created_at[:10])\n" +
  "  Last Push: \(.pushed_at[:10])"
' 2>/dev/null || echo "  Unable to fetch repository info"

echo ""

# Recent Activity
echo -e "${GREEN}📈 Recent Activity (Last $PERIOD Days)${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Issues opened and closed
echo -e "${BLUE}Issues:${NC}"
ISSUES_OPENED=$(gh api "repos/$REPO/issues?state=all&since=$SINCE_DATE" --jq '[.[] | select(.created_at >= "'$SINCE_DATE'")] | length' 2>/dev/null || echo "0")
ISSUES_CLOSED=$(gh api "repos/$REPO/issues?state=closed&since=$SINCE_DATE" --jq '[.[] | select(.closed_at >= "'$SINCE_DATE'")] | length' 2>/dev/null || echo "0")
echo "  Opened: $ISSUES_OPENED"
echo "  Closed: $ISSUES_CLOSED"

# PRs opened and merged
echo -e "${BLUE}Pull Requests:${NC}"
PRS_OPENED=$(gh api "repos/$REPO/pulls?state=all&sort=created&direction=desc&per_page=100" --jq '[.[] | select(.created_at >= "'$SINCE_DATE'")] | length' 2>/dev/null || echo "0")
PRS_MERGED=$(gh api "repos/$REPO/pulls?state=closed&sort=updated&direction=desc&per_page=100" --jq '[.[] | select(.merged_at != null and .merged_at >= "'$SINCE_DATE'")] | length' 2>/dev/null || echo "0")
echo "  Opened: $PRS_OPENED"
echo "  Merged: $PRS_MERGED"

echo ""

# Top Contributors
echo -e "${GREEN}👥 Top Contributors (By Recent Commits)${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

gh api "repos/$REPO/commits?since=$SINCE_DATE&per_page=100" --jq '
  [.[] | .author.login // .commit.author.name] |
  group_by(.) |
  map({contributor: .[0], commits: length}) |
  sort_by(.commits) |
  reverse |
  .[:5] |
  .[] |
  "  \(.contributor): \(.commits) commits"
' 2>/dev/null || echo "  Unable to fetch contributor data"

echo ""

# Issue Response Times
echo -e "${GREEN}⏱️  Response Metrics${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Average time to first response on issues
echo -e "${BLUE}Issues with comments:${NC}"
gh api "repos/$REPO/issues?state=all&since=$SINCE_DATE&per_page=30" --jq '
  [.[] | select(.comments > 0)] |
  "  Issues with responses: \(length)\n" +
  "  Issues without responses: \([.[] | select(.comments == 0)] | length)"
' 2>/dev/null || echo "  Unable to calculate response metrics"

echo ""

# Hot Topics (Most commented issues/PRs)
echo -e "${GREEN}🔥 Hot Topics (Most Discussed)${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

echo -e "${BLUE}Most Commented Issues:${NC}"
gh api "repos/$REPO/issues?state=all&sort=comments&direction=desc&per_page=5" --jq '
  .[:3] |
  .[] |
  "  #\(.number): \(.title[0:50])... (\(.comments) comments)"
' 2>/dev/null || echo "  No recent issues"

echo -e "${BLUE}Most Commented PRs:${NC}"
gh api "repos/$REPO/pulls?state=all&sort=comments&direction=desc&per_page=5" --jq '
  .[:3] |
  .[] |
  "  #\(.number): \(.title[0:50])... (\(.comments) comments)"
' 2>/dev/null || echo "  No recent PRs"

echo ""

# Activity Trends
echo -e "${GREEN}📅 Activity Patterns${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Day of week analysis
echo -e "${BLUE}Commits by Day (Last 100 commits):${NC}"
gh api "repos/$REPO/commits?per_page=100" --jq '
  [.[] | .commit.author.date[0:10]] |
  group_by(.) |
  map({date: .[0], count: length}) |
  .[-7:] |
  .[] |
  "  \(.date): \("*" * (.count / 2))"
' 2>/dev/null || echo "  Unable to fetch commit patterns"

echo ""

# Labels Analysis
echo -e "${GREEN}🏷️  Label Usage${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

gh api "repos/$REPO/labels?per_page=100" --jq '
  sort_by(.name) |
  .[:10] |
  .[] |
  "  \(.name): \(.description // "No description")"
' 2>/dev/null || echo "  No labels found"

echo ""

# Health Score (custom metric)
echo -e "${GREEN}🏥 Repository Health Score${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Calculate a simple health score
HEALTH_SCORE=0
HEALTH_FACTORS=""

# Factor 1: Issue resolution rate
if [ "$ISSUES_OPENED" -gt 0 ]; then
    ISSUE_RESOLUTION_RATE=$((ISSUES_CLOSED * 100 / ISSUES_OPENED))
    if [ $ISSUE_RESOLUTION_RATE -gt 70 ]; then
        HEALTH_SCORE=$((HEALTH_SCORE + 25))
        HEALTH_FACTORS="${HEALTH_FACTORS}✓ Good issue resolution rate ($ISSUE_RESOLUTION_RATE%)\n"
    else
        HEALTH_FACTORS="${HEALTH_FACTORS}⚠ Low issue resolution rate ($ISSUE_RESOLUTION_RATE%)\n"
    fi
fi

# Factor 2: PR merge rate
if [ "$PRS_OPENED" -gt 0 ]; then
    PR_MERGE_RATE=$((PRS_MERGED * 100 / PRS_OPENED))
    if [ $PR_MERGE_RATE -gt 60 ]; then
        HEALTH_SCORE=$((HEALTH_SCORE + 25))
        HEALTH_FACTORS="${HEALTH_FACTORS}✓ Good PR merge rate ($PR_MERGE_RATE%)\n"
    else
        HEALTH_FACTORS="${HEALTH_FACTORS}⚠ Low PR merge rate ($PR_MERGE_RATE%)\n"
    fi
fi

# Factor 3: Recent activity
if [ "$ISSUES_OPENED" -gt 0 ] || [ "$PRS_OPENED" -gt 0 ]; then
    HEALTH_SCORE=$((HEALTH_SCORE + 25))
    HEALTH_FACTORS="${HEALTH_FACTORS}✓ Active development\n"
else
    HEALTH_FACTORS="${HEALTH_FACTORS}⚠ Low recent activity\n"
fi

# Factor 4: Community engagement (simplified)
RECENT_STARS=$(gh api "repos/$REPO" --jq '.stargazers_count' 2>/dev/null || echo "0")
if [ "$RECENT_STARS" -gt 100 ]; then
    HEALTH_SCORE=$((HEALTH_SCORE + 25))
    HEALTH_FACTORS="${HEALTH_FACTORS}✓ Strong community interest\n"
fi

echo -e "$HEALTH_FACTORS"
echo -e "${YELLOW}Overall Health Score: $HEALTH_SCORE/100${NC}"

if [ $HEALTH_SCORE -gt 75 ]; then
    echo -e "${GREEN}Status: Healthy and Active ✅${NC}"
elif [ $HEALTH_SCORE -gt 50 ]; then
    echo -e "${YELLOW}Status: Moderately Active ⚠️${NC}"
else
    echo -e "${RED}Status: Low Activity ⚠️${NC}"
fi

echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}     Analysis Complete${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
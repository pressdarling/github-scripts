#!/bin/bash
#
# GitHub Repository Activity Analyzer
#
# Description:
#   This script provides a comprehensive analysis of a GitHub repository's
#   activity over a specified period. It fetches data using the GitHub CLI (`gh`)
#   and presents insights into repository health, contributor activity, issue
#   and pull request trends, and overall community engagement.
#
# Usage:
#   ./analyse-activity.sh <owner/repo> [period]
#
# Arguments:
#   owner/repo: The target repository in the format "owner/name".
#   period:     The number of days to look back for the analysis (default: 30).
#
# Examples:
#   ./analyse-activity.sh microsoft/vscode 30
#   ./analyse-activity.sh torvalds/linux 7
#
# Dependencies:
#   - GitHub CLI (gh): Must be installed and authenticated.
#   - jq: Used for parsing JSON responses from the GitHub API.
#

set -euo pipefail

# --- Configuration and Argument Parsing ---

# The repository to analyze (e.g., "facebook/react").
REPO="${1:-}"
# The time period in days for the analysis.
PERIOD="${2:-30}"

# --- UI and Messaging ---

# Color codes for styled output.
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Displays help information and exits.
show_help() {
    cat << EOF
Usage: $0 <owner/repo> [period]

Analyzes GitHub repository activity, providing insights into health, contributions, and trends.

Arguments:
  owner/repo    The repository to analyze (e.g., "microsoft/vscode").
  period        The number of days to analyze (default: 30).

Examples:
  $0 facebook/react          # Analyze the last 30 days.
  $0 nodejs/node 90          # Analyze the last 90 days.
  $0 torvalds/linux 7        # Analyze the last week.

The script provides:
  - Repository overview and core statistics.
  - Summary of recent issues and pull requests.
  - Top contributors by commit count.
  - Issue and PR response time metrics.
  - Hot topics (most discussed issues/PRs).
  - Activity patterns and trends.

EOF
    exit 0
}

# --- Pre-flight Checks ---

# Validate that a repository has been provided.
if [ -z "$REPO" ] || [ "$REPO" = "--help" ] || [ "$REPO" = "-h" ]; then
    show_help
fi

# Ensure the repository is in the correct 'owner/repo' format.
if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo -e "${RED}Error: Repository must be in the format 'owner/repo'.${NC}"
    exit 1
fi

# Check for the GitHub CLI dependency.
if ! command -v gh &> /dev/null; then
    echo -e "${RED}Error: GitHub CLI (gh) is not installed. Please visit https://cli.github.com/ to install.${NC}"
    exit 1
fi

# Check for the jq dependency.
if ! command -v jq &> /dev/null; then
    echo -e "${RED}Error: 'jq' is not installed. Please install it to parse API responses.${NC}"
    exit 1
fi

# Calculate the start date for the analysis period.
# This handles differences between macOS and Linux date commands.
if [[ "$OSTYPE" == "darwin"* ]]; then
    # macOS-compatible date command.
    SINCE_DATE=$(date -v-${PERIOD}d '+%Y-%m-%d')
else
    # Standard Linux date command.
    SINCE_DATE=$(date -d "$PERIOD days ago" '+%Y-%m-%d')
fi

# --- Main Analysis Output ---

# Print a formatted header for the analysis report.
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}     GitHub Repository Activity Analysis${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${YELLOW}Repository:${NC} $REPO"
echo -e "${YELLOW}Period:${NC} Last $PERIOD days (since $SINCE_DATE)"
echo ""

# --- Section: Repository Overview ---
echo -e "${GREEN}📊 Repository Overview${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Fetch and display core repository statistics like stars, forks, and language.
# The `gsub` filter adds commas to the star count for readability.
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

# --- Section: Recent Activity ---
echo -e "${GREEN}📈 Recent Activity (Last $PERIOD Days)${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Fetch and display the number of issues opened and closed during the period.
echo -e "${BLUE}Issues:${NC}"
ISSUES_OPENED=$(gh api "repos/$REPO/issues?state=all&since=$SINCE_DATE" --jq '[.[] | select(.created_at >= "'$SINCE_DATE'")] | length' 2>/dev/null || echo "0")
ISSUES_CLOSED=$(gh api "repos/$REPO/issues?state=closed&since=$SINCE_DATE" --jq '[.[] | select(.closed_at >= "'$SINCE_DATE'")] | length' 2>/dev/null || echo "0")
echo "  Opened: $ISSUES_OPENED"
echo "  Closed: $ISSUES_CLOSED"

# Fetch and display the number of pull requests opened and merged.
echo -e "${BLUE}Pull Requests:${NC}"
PRS_OPENED=$(gh api "repos/$REPO/pulls?state=all&sort=created&direction=desc&per_page=100" --jq '[.[] | select(.created_at >= "'$SINCE_DATE'")] | length' 2>/dev/null || echo "0")
PRS_MERGED=$(gh api "repos/$REPO/pulls?state=closed&sort=updated&direction=desc&per_page=100" --jq '[.[] | select(.merged_at != null and .merged_at >= "'$SINCE_DATE'")] | length' 2>/dev/null || echo "0")
echo "  Opened: $PRS_OPENED"
echo "  Merged: $PRS_MERGED"

echo ""

# --- Section: Top Contributors ---
echo -e "${GREEN}👥 Top Contributors (By Recent Commits)${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Fetch recent commits and list the top 5 contributors by commit count.
# It groups commits by author and sorts them.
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

# --- Section: Response Metrics ---
echo -e "${GREEN}⏱️  Response Metrics${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Analyze the response rate for recent issues.
echo -e "${BLUE}Issues with comments:${NC}"
gh api "repos/$REPO/issues?state=all&since=$SINCE_DATE&per_page=30" --jq '
  "  Issues with responses: \([.[] | select(.comments > 0)] | length)\n" +
  "  Issues without responses: \([.[] | select(.comments == 0)] | length)"
' 2>/dev/null || echo "  Unable to calculate response metrics"

echo ""

# --- Section: Hot Topics ---
echo -e "${GREEN}🔥 Hot Topics (Most Discussed)${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Display the most commented issues in the repository.
echo -e "${BLUE}Most Commented Issues:${NC}"
gh api "repos/$REPO/issues?state=all&sort=comments&direction=desc&per_page=5" --jq '
  .[:3] |
  .[] |
  "  #\(.number): \(.title[0:50])... (\(.comments) comments)"
' 2>/dev/null || echo "  No recent issues"

# Display the most commented pull requests.
echo -e "${BLUE}Most Commented PRs:${NC}"
gh api "repos/$REPO/pulls?state=all&sort=comments&direction=desc&per_page=5" --jq '
  .[:3] |
  .[] |
  "  #\(.number): \(.title[0:50])... (\(.comments) comments)"
' 2>/dev/null || echo "  No recent PRs"

echo ""

# --- Section: Activity Patterns ---
echo -e "${GREEN}📅 Activity Patterns${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Analyze commit activity by day of the week for the last 100 commits.
# This provides a simple visualization of development patterns.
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

# --- Section: Label Usage ---
echo -e "${GREEN}🏷️  Label Usage${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Display the top 10 most used labels to understand issue/PR categorization.
gh api "repos/$REPO/labels?per_page=100" --jq '
  sort_by(.name) |
  .[:10] |
  .[] |
  "  \(.name): \(.description // "No description")"
' 2>/dev/null || echo "  No labels found"

echo ""

# --- Section: Repository Health Score ---
echo -e "${GREEN}🏥 Repository Health Score${NC}"
echo -e "${CYAN}────────────────────────────────────────────${NC}"

# Calculate a simple health score based on several key metrics.
# This provides a quick, at-a-glance assessment of repository vitality.
HEALTH_SCORE=0
HEALTH_FACTORS=""

# Factor 1: Issue Resolution Rate. A high rate suggests effective issue management.
if [ "$ISSUES_OPENED" -gt 0 ]; then
    ISSUE_RESOLUTION_RATE=$((ISSUES_CLOSED * 100 / ISSUES_OPENED))
    if [ $ISSUE_RESOLUTION_RATE -gt 70 ]; then
        HEALTH_SCORE=$((HEALTH_SCORE + 25))
        HEALTH_FACTORS="${HEALTH_FACTORS}✓ Good issue resolution rate ($ISSUE_RESOLUTION_RATE%)\n"
    else
        HEALTH_FACTORS="${HEALTH_FACTORS}⚠ Low issue resolution rate ($ISSUE_RESOLUTION_RATE%)\n"
    fi
fi

# Factor 2: PR Merge Rate. A healthy rate indicates efficient code review and integration.
if [ "$PRS_OPENED" -gt 0 ]; then
    PR_MERGE_RATE=$((PRS_MERGED * 100 / PRS_OPENED))
    if [ $PR_MERGE_RATE -gt 60 ]; then
        HEALTH_SCORE=$((HEALTH_SCORE + 25))
        HEALTH_FACTORS="${HEALTH_FACTORS}✓ Good PR merge rate ($PR_MERGE_RATE%)\n"
    else
        HEALTH_FACTORS="${HEALTH_FACTORS}⚠ Low PR merge rate ($PR_MERGE_RATE%)\n"
    fi
fi

# Factor 3: Recent Activity. Checks if there is active development.
if [ "$ISSUES_OPENED" -gt 0 ] || [ "$PRS_OPENED" -gt 0 ]; then
    HEALTH_SCORE=$((HEALTH_SCORE + 25))
    HEALTH_FACTORS="${HEALTH_FACTORS}✓ Active development\n"
else
    HEALTH_FACTORS="${HEALTH_FACTORS}⚠ Low recent activity\n"
fi

# Factor 4: Community Engagement. A high star count can indicate strong interest.
RECENT_STARS=$(gh api "repos/$REPO" --jq '.stargazers_count' 2>/dev/null || echo "0")
if [ "$RECENT_STARS" -gt 100 ]; then
    HEALTH_SCORE=$((HEALTH_SCORE + 25))
    HEALTH_FACTORS="${HEALTH_FACTORS}✓ Strong community interest\n"
fi

# Display the health score and contributing factors.
echo -e "$HEALTH_FACTORS"
echo -e "${YELLOW}Overall Health Score: $HEALTH_SCORE/100${NC}"

# Provide a final status based on the score.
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
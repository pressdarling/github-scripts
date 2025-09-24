#!/usr/bin/env bash
# AI Review Extraction Script for GitHub Pull Requests
# Usage: ./get-ai-pr-reviews.sh [REPO] [PR_NUMBER]
# Example: ./get-ai-pr-reviews.sh facebook/react 81

set -euo pipefail

# Default values
DEFAULT_REPO="facebook/react"
DEFAULT_PR="81"

# Parse command line arguments
REPO="${1:-$DEFAULT_REPO}"
PR_NUMBER="${2:-$DEFAULT_PR}"

# Validate inputs
if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo "❌ Error: Repository must be in format 'owner/repo'"
    echo "Usage: $0 [REPO] [PR_NUMBER]"
    exit 1
fi

if [[ ! "$PR_NUMBER" =~ ^[0-9]+$ ]]; then
    echo "❌ Error: PR number must be a positive integer"
    echo "Usage: $0 [REPO] [PR_NUMBER]"
    exit 1
fi

# Temporary files
TEMP_DIR=$(mktemp -d)
PR_REVIEWS_FILE="$TEMP_DIR/pr_reviews.json"
PR_COMMENTS_FILE="$TEMP_DIR/pr_comments.json"
ISSUE_COMMENTS_FILE="$TEMP_DIR/issue_comments.json"

# Cleanup function
cleanup() {
    rm -rf "$TEMP_DIR"
}
trap cleanup EXIT

echo "🤖 Extracting AI Reviews for PR #${PR_NUMBER} from ${REPO}"
echo "============================================="

# Check if GitHub CLI is available
if ! command -v gh &> /dev/null; then
    echo "❌ Error: GitHub CLI (gh) is required but not installed"
    echo "Install it from: https://cli.github.com/"
    exit 1
fi

# Fetch PR data with pagination
echo "📥 Fetching PR data from GitHub API..."
if ! gh api "repos/${REPO}/pulls/${PR_NUMBER}/reviews" --paginate > "$PR_REVIEWS_FILE"; then
    echo "❌ Error: Failed to fetch PR reviews. Check repository access and PR number."
    exit 1
fi

if ! gh api "repos/${REPO}/pulls/${PR_NUMBER}/comments" --paginate > "$PR_COMMENTS_FILE"; then
    echo "❌ Error: Failed to fetch PR comments. Check repository access and PR number."
    exit 1
fi

if ! gh api "repos/${REPO}/issues/${PR_NUMBER}/comments" --paginate > "$ISSUE_COMMENTS_FILE"; then
    echo "❌ Error: Failed to fetch issue comments. Check repository access and PR number."
    exit 1
fi

# Extract Gemini reviews
echo "🔍 GEMINI CODE ASSIST REVIEWS:"
jq -r '.[] | select(.user.login == "gemini-code-assist[bot]") | 
{
  submitted_at: .submitted_at,
  state: .state,
  body: .body
}' "$PR_REVIEWS_FILE" | jq -s 'sort_by(.submitted_at)'

echo -e "\n🔍 COPILOT REVIEWS:"
jq -r '.[] | select(.user.login == "copilot-pull-request-reviewer[bot]") | 
{
  submitted_at: .submitted_at,
  state: .state,
  body: .body
}' "$PR_REVIEWS_FILE" | jq -s 'sort_by(.submitted_at)'

echo -e "\n🔍 CLAUDE REVIEWS:"
jq -r '.[] | select(.user.login == "claude[bot]") | 
{
  created_at: .created_at,
  body: .body
}' "$ISSUE_COMMENTS_FILE" | jq -s 'sort_by(.created_at)'

echo -e "\n📊 SUMMARY COUNTS:"
GEMINI_COUNT=$(jq '[.[] | select(.user.login == "gemini-code-assist[bot]")] | length' "$PR_REVIEWS_FILE")
COPILOT_COUNT=$(jq '[.[] | select(.user.login == "copilot-pull-request-reviewer[bot]")] | length' "$PR_REVIEWS_FILE")
CLAUDE_COUNT=$(jq '[.[] | select(.user.login == "claude[bot]")] | length' "$ISSUE_COMMENTS_FILE")

echo "Gemini reviews: $GEMINI_COUNT"
echo "Copilot reviews: $COPILOT_COUNT"
echo "Claude reviews: $CLAUDE_COUNT"

echo -e "\n⏰ MOST RECENT AI ACTIVITY:"
if [[ "$GEMINI_COUNT" -gt 0 ]]; then
    LATEST_GEMINI=$(jq -r '[.[] | select(.user.login == "gemini-code-assist[bot]")] | sort_by(.submitted_at) | last.submitted_at' "$PR_REVIEWS_FILE")
    echo "Most recent Gemini: $LATEST_GEMINI"
else
    echo "Most recent Gemini: No reviews found"
fi

if [[ "$COPILOT_COUNT" -gt 0 ]]; then
    LATEST_COPILOT=$(jq -r '[.[] | select(.user.login == "copilot-pull-request-reviewer[bot]")] | sort_by(.submitted_at) | last.submitted_at' "$PR_REVIEWS_FILE")
    echo "Most recent Copilot: $LATEST_COPILOT"
else
    echo "Most recent Copilot: No reviews found"
fi

if [[ "$CLAUDE_COUNT" -gt 0 ]]; then
    LATEST_CLAUDE=$(jq -r '[.[] | select(.user.login == "claude[bot]")] | sort_by(.created_at) | last.created_at' "$ISSUE_COMMENTS_FILE")
    echo "Most recent Claude: $LATEST_CLAUDE"
else
    echo "Most recent Claude: No reviews found"
fi

echo -e "\n✅ AI review extraction completed successfully!"
echo "Repository: $REPO"
echo "PR Number: $PR_NUMBER"
echo "Total AI reviews: $((GEMINI_COUNT + COPILOT_COUNT + CLAUDE_COUNT))"

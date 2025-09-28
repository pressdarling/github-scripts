#!/usr/bin/env bash
#
# AI-Powered Pull Request Review Extractor
#
# Description:
#   This script fetches and extracts AI-generated reviews and comments from a
#   specific GitHub pull request. It identifies reviews from common AI assistants
#   like Gemini, GitHub Copilot, and Claude, then presents them in a
#   structured format. It also provides a summary of AI activity.
#
# Usage:
#   ./extract-ai-reviews.sh [owner/repo] [pr_number]
#
# Arguments:
#   owner/repo: The repository to query, e.g., "facebook/react".
#               (Default: "facebook/react")
#   pr_number:  The pull request number to analyze.
#               (Default: 81)
#
# Examples:
#   ./extract-ai-reviews.sh microsoft/vscode 12345
#   ./extract-ai-reviews.sh # (uses default repo and PR)
#
# Dependencies:
#   - GitHub CLI (gh): For authenticating and interacting with the GitHub API.
#   - jq: For parsing and filtering the JSON API responses.
#

set -euo pipefail

# --- Configuration and Argument Parsing ---

# Set default values for the repository and PR number.
DEFAULT_REPO="facebook/react"
DEFAULT_PR="81"

# Assign command-line arguments or use defaults if not provided.
REPO="${1:-$DEFAULT_REPO}"
PR_NUMBER="${2:-$DEFAULT_PR}"

# --- Input Validation ---

# Ensure the repository is in the 'owner/repo' format.
if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo "❌ Error: Repository must be in the format 'owner/repo'."
    echo "Usage: $0 [owner/repo] [pr_number]"
    exit 1
fi

# Validate that the PR number is a positive integer.
if [[ ! "$PR_NUMBER" =~ ^[0-9]+$ ]]; then
    echo "❌ Error: PR number must be a positive integer."
    echo "Usage: $0 [owner/repo] [pr_number]"
    exit 1
fi

# --- Temporary File Management ---

# Create a temporary directory to store API responses.
TEMP_DIR=$(mktemp -d)
PR_REVIEWS_FILE="$TEMP_DIR/pr_reviews.json"
PR_COMMENTS_FILE="$TEMP_DIR/pr_comments.json"
ISSUE_COMMENTS_FILE="$TEMP_DIR/issue_comments.json"

# Define a cleanup function to remove the temporary directory on script exit.
cleanup() {
    rm -rf "$TEMP_DIR"
}
trap cleanup EXIT

# --- Main Execution ---

echo "🤖 Extracting AI Reviews for PR #${PR_NUMBER} from ${REPO}"
echo "============================================="

# Check for the GitHub CLI dependency.
if ! command -v gh &> /dev/null; then
    echo "❌ Error: GitHub CLI (gh) is required but not installed."
    echo "Install it from: https://cli.github.com/"
    exit 1
fi

# Fetch all relevant PR data from the GitHub API, handling pagination.
# This includes reviews, inline review comments, and general issue comments.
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

# --- AI Review Extraction and Display ---

# Filter and display reviews from the Gemini bot.
echo "🔍 GEMINI CODE ASSIST REVIEWS:"
jq -r '.[] | select(.user.login == "gemini-code-assist[bot]") |
{
  submitted_at: .submitted_at,
  state: .state,
  body: .body
}' "$PR_REVIEWS_FILE" | jq -s 'sort_by(.submitted_at)'

# Filter and display reviews from the GitHub Copilot bot.
echo -e "\n🔍 COPILOT REVIEWS:"
jq -r '.[] | select(.user.login == "copilot-pull-request-reviewer[bot]") |
{
  submitted_at: .submitted_at,
  state: .state,
  body: .body
}' "$PR_REVIEWS_FILE" | jq -s 'sort_by(.submitted_at)'

# Filter and display comments from the Claude bot (often posts as issue comments).
echo -e "\n🔍 CLAUDE REVIEWS:"
jq -r '.[] | select(.user.login == "claude[bot]") |
{
  created_at: .created_at,
  body: .body
}' "$ISSUE_COMMENTS_FILE" | jq -s 'sort_by(.created_at)'

# --- Summary and Statistics ---

# Calculate and display the total count for each AI reviewer.
echo -e "\n📊 SUMMARY COUNTS:"
GEMINI_COUNT=$(jq '[.[] | select(.user.login == "gemini-code-assist[bot]")] | length' "$PR_REVIEWS_FILE")
COPILOT_COUNT=$(jq '[.[] | select(.user.login == "copilot-pull-request-reviewer[bot]")] | length' "$PR_REVIEWS_FILE")
CLAUDE_COUNT=$(jq '[.[] | select(.user.login == "claude[bot]")] | length' "$ISSUE_COMMENTS_FILE")

echo "Gemini reviews: $GEMINI_COUNT"
echo "Copilot reviews: $COPILOT_COUNT"
echo "Claude reviews: $CLAUDE_COUNT"

# Find and display the timestamp of the most recent activity for each AI.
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

# --- Final Summary ---

# Print a final summary of the extraction process.
echo -e "\n✅ AI review extraction completed successfully!"
echo "Repository: $REPO"
echo "PR Number: $PR_NUMBER"
echo "Total AI reviews: $((GEMINI_COUNT + COPILOT_COUNT + CLAUDE_COUNT))"

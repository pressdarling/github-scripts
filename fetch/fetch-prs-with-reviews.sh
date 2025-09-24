#!/bin/bash
# Fetch GitHub Pull Requests with Reviews and Comments
# Retrieves complete PR data including reviews, review comments, and discussion
# Usage: ./fetch-prs-with-reviews.sh <owner/repo> [options]

set -euo pipefail

# Default values
OUTPUT_FORMAT="json"
STATE="all"
LIMIT=1000

# Parse arguments
REPO="${1:-}"
shift || true

# Parse optional arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --output|-o)
            OUTPUT_FILE="$2"
            shift 2
            ;;
        --format|-f)
            OUTPUT_FORMAT="$2"
            shift 2
            ;;
        --state|-s)
            STATE="$2"
            shift 2
            ;;
        --merged|-m)
            MERGED_ONLY="true"
            shift
            ;;
        --draft|-d)
            INCLUDE_DRAFT="true"
            shift
            ;;
        --limit|-l)
            LIMIT="$2"
            shift 2
            ;;
        --help|-h)
            cat << EOF
Usage: $0 <owner/repo> [options]

Options:
  -o, --output FILE     Output file (default: prs_with_reviews_YYYYMMDD.json)
  -f, --format FORMAT   Output format: json, csv, markdown, summary (default: json)
  -s, --state STATE     PR state: open, closed, merged, all (default: all)
  -m, --merged          Only fetch merged PRs
  -d, --draft           Include draft PRs
  -l, --limit NUMBER    Maximum number of PRs to fetch (default: 1000)
  -h, --help           Show this help message

Examples:
  $0 facebook/react
  $0 microsoft/vscode --state open --format summary
  $0 nodejs/node --merged --output merged_prs.json

EOF
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Validate repository
if [ -z "$REPO" ]; then
    echo "Error: Repository argument is required"
    exit 1
fi

if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo "Error: Repository must be in format 'owner/repo'"
    exit 1
fi

# Check GitHub CLI
if ! command -v gh &> /dev/null; then
    echo "Error: GitHub CLI (gh) is not installed"
    exit 1
fi

# Split repository
IFS='/' read -r OWNER REPO_NAME <<< "$REPO"

# Set default output file
if [ -z "${OUTPUT_FILE:-}" ]; then
    case "$OUTPUT_FORMAT" in
        json) OUTPUT_FILE="prs_with_reviews_$(date +%Y%m%d).json" ;;
        csv) OUTPUT_FILE="prs_$(date +%Y%m%d).csv" ;;
        markdown) OUTPUT_FILE="prs_$(date +%Y%m%d).md" ;;
        summary) OUTPUT_FILE="" ;;  # No file for summary
    esac
fi

# Build state filter
STATE_FILTER=""
if [ "$STATE" = "open" ]; then
    STATE_FILTER="states: [OPEN]"
elif [ "$STATE" = "closed" ]; then
    STATE_FILTER="states: [CLOSED]"
elif [ "$STATE" = "merged" ]; then
    STATE_FILTER="states: [MERGED]"
fi

echo "Fetching PRs from $REPO..."
echo "State: $STATE | Format: $OUTPUT_FORMAT"

# Main GraphQL query for full PR data
FULL_QUERY="
query(\$endCursor: String) {
  repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
    pullRequests(first: 50, after: \$endCursor, $STATE_FILTER) {
      pageInfo {
        hasNextPage
        endCursor
      }
      totalCount
      nodes {
        number
        title
        state
        body
        isDraft
        createdAt
        updatedAt
        closedAt
        mergedAt
        author {
          login
        }
        mergedBy {
          login
        }
        baseRefName
        headRefName
        additions
        deletions
        changedFiles
        labels(first: 10) {
          nodes {
            name
            color
          }
        }
        assignees(first: 10) {
          nodes {
            login
          }
        }
        comments(first: 50) {
          totalCount
          nodes {
            body
            createdAt
            author {
              login
            }
          }
        }
        reviews(first: 30) {
          totalCount
          nodes {
            body
            state
            createdAt
            author {
              login
            }
            comments(first: 30) {
              nodes {
                body
                path
                line
                createdAt
                author {
                  login
                }
              }
            }
          }
        }
        commits(first: 1) {
          totalCount
        }
      }
    }
  }
}"

# Fetch based on format
case "$OUTPUT_FORMAT" in
    json)
        gh api graphql --paginate -f query="$FULL_QUERY" | \
            jq --slurp '.[].data.repository.pullRequests.nodes | add' > "$OUTPUT_FILE"

        echo "✓ Saved $(jq 'length' "$OUTPUT_FILE") PRs to $OUTPUT_FILE"

        # Show summary
        echo ""
        echo "Summary:"
        jq -r 'group_by(.state) | map({state: .[0].state, count: length}) | .[] | "  \(.state): \(.count) PRs"' "$OUTPUT_FILE"
        echo "  Total reviews: $(jq '[.[].reviews.totalCount] | add' "$OUTPUT_FILE")"
        echo "  Total comments: $(jq '[.[].comments.totalCount] | add' "$OUTPUT_FILE")"
        ;;

    csv)
        # Simplified query for CSV
        TEMP_JSON=$(mktemp)
        gh api graphql --paginate -f query="
        query(\$endCursor: String) {
          repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
            pullRequests(first: 100, after: \$endCursor, $STATE_FILTER) {
              pageInfo { hasNextPage, endCursor }
              nodes {
                number
                title
                state
                author { login }
                createdAt
                mergedAt
                additions
                deletions
                changedFiles
                reviews { totalCount }
                comments { totalCount }
                commits { totalCount }
              }
            }
          }
        }" | jq --slurp '.[].data.repository.pullRequests.nodes | add' > "$TEMP_JSON"

        # Convert to CSV
        {
            echo "number,title,state,author,created,merged,additions,deletions,files,commits,reviews,comments"
            jq -r '.[] | [
                .number,
                .title | gsub(","; ";"),
                .state,
                .author.login,
                .createdAt,
                .mergedAt // "N/A",
                .additions,
                .deletions,
                .changedFiles,
                .commits.totalCount,
                .reviews.totalCount,
                .comments.totalCount
            ] | @csv' "$TEMP_JSON"
        } > "$OUTPUT_FILE"

        rm "$TEMP_JSON"
        echo "✓ Saved PRs to CSV: $OUTPUT_FILE"
        ;;

    markdown)
        TEMP_JSON=$(mktemp)
        gh api graphql --paginate -f query="$FULL_QUERY" | \
            jq --slurp '.[].data.repository.pullRequests.nodes | add' > "$TEMP_JSON"

        # Generate Markdown report
        {
            echo "# Pull Requests for $REPO"
            echo ""
            echo "Generated: $(date)"
            echo ""
            echo "## Statistics"
            echo ""
            jq -r 'group_by(.state) | map("- **\(.[0].state)**: \(length) PRs") | .[]' "$TEMP_JSON"
            echo ""
            echo "## Pull Requests"
            echo ""

            jq -r '.[] | "### PR #\(.number): \(.title)\n\n**State:** \(.state)\n**Author:** @\(.author.login)\n**Created:** \(.createdAt)\n**Changes:** +\(.additions) -\(.deletions) in \(.changedFiles) files\n\n#### Description\n\n\(.body // "No description")\n\n#### Reviews (\(.reviews.totalCount))\n\n\(.reviews.nodes | map("- **\(.state)** by @\(.author.login) - \(.createdAt[:10])\n  \(.body // "No comment")") | join("\n"))\n\n---\n"' "$TEMP_JSON"
        } > "$OUTPUT_FILE"

        rm "$TEMP_JSON"
        echo "✓ Saved PRs to Markdown: $OUTPUT_FILE"
        ;;

    summary)
        # Quick summary without saving to file
        gh api graphql -f query="
        {
          repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
            pullRequests { totalCount }
            openPRs: pullRequests(states: [OPEN]) { totalCount }
            mergedPRs: pullRequests(states: [MERGED]) { totalCount }
          }
        }" | jq -r '.data.repository | "
=== PR Summary for '$REPO' ===

Total PRs: \(.pullRequests.totalCount)
Open PRs: \(.openPRs.totalCount)
Merged PRs: \(.mergedPRs.totalCount)
"'

        # Recent PR activity
        echo "Recent PRs:"
        gh pr list --repo "$REPO" --limit 5 --json number,title,state,author | \
            jq -r '.[] | "  #\(.number): \(.title) [\(.state)] by @\(.author.login)"'

        # PR review stats
        echo ""
        echo "PRs awaiting review:"
        gh pr list --repo "$REPO" --limit 5 --search "review:required" --json number,title | \
            jq -r '.[] | "  #\(.number): \(.title)"' 2>/dev/null || echo "  None or not accessible"
        ;;

    *)
        echo "Error: Unknown format '$OUTPUT_FORMAT'"
        exit 1
        ;;
esac
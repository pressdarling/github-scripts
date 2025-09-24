#!/bin/bash
# Fetch GitHub Issues with Comments
# Retrieves complete issue data including all comments
# Usage: ./fetch-issues-with-comments.sh <owner/repo> [options]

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
        --limit|-l)
            LIMIT="$2"
            shift 2
            ;;
        --help|-h)
            cat << EOF
Usage: $0 <owner/repo> [options]

Options:
  -o, --output FILE     Output file (default: issues_with_comments_YYYYMMDD.json)
  -f, --format FORMAT   Output format: json, csv, markdown (default: json)
  -s, --state STATE     Issue state: open, closed, all (default: all)
  -l, --limit NUMBER    Maximum number of issues to fetch (default: 1000)
  -h, --help           Show this help message

Examples:
  $0 facebook/react
  $0 microsoft/vscode --state open --format markdown
  $0 nodejs/node --output node_issues.json --limit 100

EOF
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Validate repository format
if [ -z "$REPO" ]; then
    echo "Error: Repository argument is required"
    echo "Usage: $0 <owner/repo> [options]"
    exit 1
fi

if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo "Error: Repository must be in format 'owner/repo'"
    exit 1
fi

# Check GitHub CLI
if ! command -v gh &> /dev/null; then
    echo "Error: GitHub CLI (gh) is not installed"
    echo "Install from: https://cli.github.com/"
    exit 1
fi

# Split repository
IFS='/' read -r OWNER REPO_NAME <<< "$REPO"

# Set default output file if not specified
if [ -z "${OUTPUT_FILE:-}" ]; then
    OUTPUT_FILE="issues_with_comments_$(date +%Y%m%d).${OUTPUT_FORMAT}"
fi

# Build GraphQL query with state filter
STATE_FILTER=""
if [ "$STATE" != "all" ]; then
    STATE_FILTER="states: [$(echo "$STATE" | tr '[:lower:]' '[:upper:]')]"
fi

echo "Fetching issues from $REPO..."
echo "State: $STATE | Format: $OUTPUT_FORMAT | Output: $OUTPUT_FILE"

# Fetch data based on format
case "$OUTPUT_FORMAT" in
    json)
        gh api graphql --paginate -f query="
        query(\$endCursor: String) {
          repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
            issues(first: 100, after: \$endCursor, $STATE_FILTER) {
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
                createdAt
                updatedAt
                closedAt
                author {
                  login
                }
                assignees(first: 10) {
                  nodes {
                    login
                  }
                }
                labels(first: 10) {
                  nodes {
                    name
                    color
                  }
                }
                milestone {
                  title
                  state
                }
                comments(first: 100) {
                  totalCount
                  nodes {
                    body
                    createdAt
                    updatedAt
                    author {
                      login
                    }
                  }
                }
              }
            }
          }
        }" | jq --slurp '.[].data.repository.issues.nodes | add' > "$OUTPUT_FILE"

        echo "✓ Saved $(jq 'length' "$OUTPUT_FILE") issues to $OUTPUT_FILE"
        ;;

    csv)
        # Fetch and convert to CSV
        TEMP_JSON=$(mktemp)
        gh api graphql --paginate -f query="
        query(\$endCursor: String) {
          repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
            issues(first: 100, after: \$endCursor, $STATE_FILTER) {
              pageInfo {
                hasNextPage
                endCursor
              }
              nodes {
                number
                title
                state
                createdAt
                updatedAt
                author { login }
                labels(first: 10) { nodes { name } }
                comments { totalCount }
              }
            }
          }
        }" | jq --slurp '.[].data.repository.issues.nodes | add' > "$TEMP_JSON"

        # Convert to CSV
        echo "number,title,state,author,created,updated,labels,comment_count" > "$OUTPUT_FILE"
        jq -r '.[] | [
            .number,
            .title | gsub(","; ";"),
            .state,
            .author.login,
            .createdAt,
            .updatedAt,
            ([.labels.nodes[].name] | join(";")),
            .comments.totalCount
        ] | @csv' "$TEMP_JSON" >> "$OUTPUT_FILE"

        rm "$TEMP_JSON"
        echo "✓ Saved issues to CSV: $OUTPUT_FILE"
        ;;

    markdown)
        # Fetch and convert to Markdown
        TEMP_JSON=$(mktemp)
        gh api graphql --paginate -f query="
        query(\$endCursor: String) {
          repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
            issues(first: 100, after: \$endCursor, $STATE_FILTER) {
              pageInfo {
                hasNextPage
                endCursor
              }
              nodes {
                number
                title
                state
                body
                createdAt
                author { login }
                labels(first: 10) { nodes { name } }
                comments(first: 10) {
                  totalCount
                  nodes {
                    body
                    author { login }
                    createdAt
                  }
                }
              }
            }
          }
        }" | jq --slurp '.[].data.repository.issues.nodes | add' > "$TEMP_JSON"

        # Convert to Markdown
        {
            echo "# Issues for $REPO"
            echo ""
            echo "Generated: $(date)"
            echo ""

            jq -r '.[] | "## Issue #\(.number): \(.title)\n\n**State:** \(.state)\n**Author:** @\(.author.login)\n**Created:** \(.createdAt)\n**Labels:** \([.labels.nodes[].name] | join(", "))\n\n### Description\n\n\(.body // "No description")\n\n### Comments (\(.comments.totalCount))\n\n\(.comments.nodes | map("**@\(.author.login)** - \(.createdAt)\n\n\(.body)\n") | join("\n---\n\n"))\n\n---\n"' "$TEMP_JSON"
        } > "$OUTPUT_FILE"

        rm "$TEMP_JSON"
        echo "✓ Saved issues to Markdown: $OUTPUT_FILE"
        ;;

    *)
        echo "Error: Unknown format '$OUTPUT_FORMAT'"
        exit 1
        ;;
esac

# Show summary statistics
echo ""
echo "Summary:"
case "$OUTPUT_FORMAT" in
    json)
        jq -r 'group_by(.state) | map({state: .[0].state, count: length}) | .[] | "  \(.state): \(.count) issues"' "$OUTPUT_FILE"
        echo "  Total comments: $(jq '[.[].comments.totalCount] | add' "$OUTPUT_FILE")"
        ;;
    csv)
        echo "  Total issues: $(tail -n +2 "$OUTPUT_FILE" | wc -l)"
        ;;
    markdown)
        echo "  Check $OUTPUT_FILE for formatted output"
        ;;
esac
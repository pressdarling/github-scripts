#!/bin/bash
#
# GitHub Issue Fetcher with Comments
#
# Description:
#   This script retrieves comprehensive data for issues from a specified GitHub
#   repository, including their full comment threads. It supports filtering by
#   state and can output the data in multiple formats (JSON, CSV, Markdown).
#
# Usage:
#   ./fetch-issues-with-comments.sh <owner/repo> [options]
#
# Options:
#   -o, --output FILE     The file to save the output to.
#                         (Default: issues_with_comments_YYYYMMDD.<format>)
#   -f, --format FORMAT   The output format: json, csv, or markdown. (Default: json)
#   -s, --state STATE     The issue state to filter by: open, closed, or all. (Default: all)
#   -l, --limit NUMBER    The maximum number of issues to fetch. (Default: 1000)
#   -h, --help            Show this help message.
#
# Dependencies:
#   - GitHub CLI (gh): For authenticating and making API requests.
#   - jq: For processing the JSON data from the API.
#

set -euo pipefail

# --- Configuration and Argument Parsing ---

# Set default values for script options.
OUTPUT_FORMAT="json"
STATE="all"
LIMIT=1000

# The first argument is the repository.
REPO="${1:-}"
shift || true # Shift arguments to parse options, ignore error if no args exist.

# Parse optional command-line arguments.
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
            # Display the help message and exit.
            cat << EOF
Usage: $0 <owner/repo> [options]

Fetches detailed issue data, including comments, from a GitHub repository.

Options:
  -o, --output FILE     Output file (default: issues_with_comments_YYYYMMDD.<format>).
  -f, --format FORMAT   Output format: json, csv, markdown (default: json).
  -s, --state STATE     Issue state to filter by: open, closed, all (default: all).
  -l, --limit NUMBER    Maximum number of issues to fetch (default: 1000).
  -h, --help            Show this help message.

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

# --- Pre-flight Checks ---

# Validate that a repository was provided.
if [ -z "$REPO" ]; then
    echo "Error: Repository argument is required."
    echo "Usage: $0 <owner/repo> [options]"
    exit 1
fi

# Ensure the repository is in the 'owner/repo' format.
if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo "Error: Repository must be in the format 'owner/repo'."
    exit 1
fi

# Check for the GitHub CLI dependency.
if ! command -v gh &> /dev/null; then
    echo "Error: GitHub CLI (gh) is not installed. Please visit https://cli.github.com/ to install."
    exit 1
fi

# Split the repository string into owner and name for GraphQL queries.
IFS='/' read -r OWNER REPO_NAME <<< "$REPO"

# --- Main Execution ---

# Set a default output filename if one was not provided.
if [ -z "${OUTPUT_FILE:-}" ]; then
    OUTPUT_FILE="issues_with_comments_$(date +%Y%m%d).${OUTPUT_FORMAT}"
fi

# Build the state filter for the GraphQL query if not 'all'.
STATE_FILTER=""
if [ "$STATE" != "all" ]; then
    STATE_FILTER="states: [$(echo "$STATE" | tr '[:lower:]' '[:upper:]')]"
fi

echo "Fetching issues from $REPO..."
echo "State: $STATE | Format: $OUTPUT_FORMAT | Output: $OUTPUT_FILE"

# Use a case statement to handle the requested output format.
case "$OUTPUT_FORMAT" in
    json)
        # Fetch data and save it directly as JSON.
        # This GraphQL query fetches a comprehensive set of fields for each issue.
        gh api graphql --paginate -f query="
        query(\$endCursor: String) {
          repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
            issues(first: 100, after: \$endCursor, $STATE_FILTER, first: $LIMIT) {
              pageInfo { hasNextPage, endCursor }
              totalCount
              nodes {
                number, title, state, body, createdAt, updatedAt, closedAt,
                author { login },
                assignees(first: 10) { nodes { login } },
                labels(first: 10) { nodes { name, color } },
                milestone { title, state },
                comments(first: 100) {
                  totalCount
                  nodes { body, createdAt, updatedAt, author { login } }
                }
              }
            }
          }
        }" | jq --slurp '.[].data.repository.issues.nodes | add' > "$OUTPUT_FILE"

        echo "✓ Saved $(jq 'length' "$OUTPUT_FILE") issues to $OUTPUT_FILE"
        ;;

    csv)
        # Fetch the data as JSON first, then convert it to CSV.
        TEMP_JSON=$(mktemp)
        # Note: This query fetches a subset of fields suitable for a flat CSV structure.
        gh api graphql --paginate -f query="
        query(\$endCursor: String) {
          repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
            issues(first: 100, after: \$endCursor, $STATE_FILTER, first: $LIMIT) {
              pageInfo { hasNextPage, endCursor }
              nodes {
                number, title, state, createdAt, updatedAt,
                author { login },
                labels(first: 10) { nodes { name } },
                comments { totalCount }
              }
            }
          }
        }" | jq --slurp '.[].data.repository.issues.nodes | add' > "$TEMP_JSON"

        # Define the CSV header.
        echo "number,title,state,author,created,updated,labels,comment_count" > "$OUTPUT_FILE"
        # Use jq to format each JSON object into a CSV row.
        jq -r '.[] | [
            .number,
            .title | gsub(","; ";"), # Replace commas in title to avoid breaking CSV.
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
        # Fetch data as JSON, then format it into a Markdown document.
        TEMP_JSON=$(mktemp)
        gh api graphql --paginate -f query="
        query(\$endCursor: String) {
          repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
            issues(first: 100, after: \$endCursor, $STATE_FILTER, first: $LIMIT) {
              pageInfo { hasNextPage, endCursor }
              nodes {
                number, title, state, body, createdAt,
                author { login },
                labels(first: 10) { nodes { name } },
                comments(first: 10) {
                  totalCount
                  nodes { body, author { login }, createdAt }
                }
              }
            }
          }
        }" | jq --slurp '.[].data.repository.issues.nodes | add' > "$TEMP_JSON"

        # Generate the Markdown file structure.
        {
            echo "# Issues for $REPO"
            echo ""
            echo "Generated: $(date)"
            echo ""

            # Use jq to transform each issue into a Markdown section.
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

# --- Summary Statistics ---

# Display a summary based on the output format.
echo ""
echo "Summary:"
case "$OUTPUT_FORMAT" in
    json)
        # For JSON, count issues by state and sum total comments.
        jq -r 'group_by(.state) | map({state: .[0].state, count: length}) | .[] | "  \(.state): \(.count) issues"' "$OUTPUT_FILE"
        echo "  Total comments: $(jq '[.[].comments.totalCount] | add' "$OUTPUT_FILE")"
        ;;
    csv)
        # For CSV, count the number of lines (minus the header).
        echo "  Total issues: $(tail -n +2 "$OUTPUT_FILE" | wc -l)"
        ;;
    markdown)
        # For Markdown, no simple summary is available.
        echo "  Check $OUTPUT_FILE for formatted output"
        ;;
esac
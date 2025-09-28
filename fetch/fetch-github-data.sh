#!/bin/bash
#
# Generic GitHub Data Fetcher
#
# Description:
#   This script serves as a general-purpose tool to fetch various types of data
#   from a GitHub repository. It can retrieve issues, pull requests, and
#   discussions, saving the output in timestamped JSON files. It also offers
#   a "quick" mode for a fast, high-level statistical overview.
#
# Usage:
#   ./fetch-github-data.sh <owner/repo> <data-type> [output-dir]
#
# Arguments:
#   owner/repo: The target repository (e.g., "microsoft/vscode").
#   data-type:  The type of data to fetch. Options include:
#               - issues: Basic issue data.
#               - issues-full: Issues with all associated comments.
#               - pulls: Basic pull request data.
#               - pulls-full: Pull requests with reviews and comments.
#               - discussions: Repository discussions and their comments.
#               - all: Fetches all available data types.
#               - quick: Displays a quick summary without creating files.
#   output-dir: The directory to save the output files.
#               (Default: ./.github-data)
#
# Dependencies:
#   - GitHub CLI (gh): Required for all API interactions.
#   - jq: Recommended for parsing the resulting JSON files.
#

set -euo pipefail

# --- Configuration and Argument Parsing ---

# Color codes for styled terminal output.
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Parse command-line arguments.
REPO="${1:-}"
DATA_TYPE="${2:-all}"
OUTPUT_DIR="${3:-.github-data}"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

# Displays detailed usage instructions and exits.
usage() {
    cat << EOF
Usage: $0 <owner/repo> <data-type> [output-dir]

Fetches data from a GitHub repository and saves it to JSON files.

Arguments:
  owner/repo    The repository to query (e.g., "microsoft/vscode").
  data-type     The type of data to fetch:
                  - issues: Basic issue information.
                  - issues-full: Issues with full comment threads.
                  - pulls: Basic pull request information.
                  - pulls-full: Pull requests with reviews and comments.
                  - discussions: Repository discussions.
                  - all: Fetch all of the above data types.
                  - quick: Display quick stats without creating files.
  output-dir    Directory to save output files (default: ./.github-data).

Examples:
  $0 facebook/react all
  $0 nodejs/node issues-full ./data
  $0 torvalds/linux quick

EOF
    exit 1
}

# --- Pre-flight Checks ---

# Validate that the repository argument has been provided.
if [ -z "$REPO" ]; then
    echo -e "${RED}Error: Repository argument is required.${NC}"
    usage
fi

# Ensure the repository is in the correct 'owner/repo' format.
if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo -e "${RED}Error: Repository must be in the format 'owner/repo'.${NC}"
    usage
fi

# Check for the GitHub CLI dependency.
if ! command -v gh &> /dev/null; then
    echo -e "${RED}Error: GitHub CLI (gh) is not installed. Please visit https://cli.github.com/ to install.${NC}"
    exit 1
fi

# Split the repository string into owner and name for use in GraphQL queries.
IFS='/' read -r OWNER REPO_NAME <<< "$REPO"

# Create the output directory if it doesn't exist, unless in "quick" mode.
if [ "$DATA_TYPE" != "quick" ]; then
    mkdir -p "$OUTPUT_DIR"
    echo -e "${GREEN}Output directory: $OUTPUT_DIR${NC}"
fi

# --- Data Fetching Functions ---

# Fetches basic information for all issues using the GitHub REST API.
fetch_issues() {
    local output_file="$OUTPUT_DIR/issues_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching issues...${NC}"

    # Use 'gh api' with pagination to retrieve all issues.
    gh api "repos/$REPO/issues" --paginate --jq '.' > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ Issues saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch issues${NC}"
}

# Fetches issues along with their full comment threads using the GraphQL API.
fetch_issues_full() {
    local output_file="$OUTPUT_DIR/issues_with_comments_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching issues with comments...${NC}"

    # Use a GraphQL query to fetch issues and their nested comments efficiently.
    gh api graphql --paginate -f query="
    query(\$endCursor: String) {
      repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
        issues(first: 100, after: \$endCursor) {
          pageInfo { hasNextPage, endCursor }
          nodes {
            number, title, state, body, createdAt, updatedAt,
            author { login },
            labels(first: 10) { nodes { name } },
            comments(first: 100) {
              nodes { body, createdAt, author { login } }
            }
          }
        }
      }
    }" > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ Issues with comments saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch issues with comments${NC}"
}

# Fetches basic information for all pull requests using the REST API.
fetch_pulls() {
    local output_file="$OUTPUT_DIR/pulls_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching pull requests...${NC}"
    gh api "repos/$REPO/pulls" --paginate --jq '.' > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ Pull requests saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch pull requests${NC}"
}

# Fetches pull requests with their reviews and comments using the GraphQL API.
fetch_pulls_full() {
    local output_file="$OUTPUT_DIR/prs_with_reviews_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching PRs with reviews and comments...${NC}"

    # This GraphQL query retrieves PRs with nested reviews and comments.
    gh api graphql --paginate -f query="
    query(\$endCursor: String) {
      repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
        pullRequests(first: 100, after: \$endCursor) {
          pageInfo { hasNextPage, endCursor }
          nodes {
            number, title, state, body, createdAt, updatedAt, merged, mergedAt,
            author { login },
            labels(first: 10) { nodes { name } },
            comments(first: 100) {
              nodes { body, createdAt, author { login } }
            },
            reviews(first: 50) {
              nodes {
                body, state, createdAt, author { login },
                comments(first: 50) { nodes { body, createdAt } }
              }
            }
          }
        }
      }
    }" > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ PRs with reviews saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch PRs with reviews${NC}"
}

# Fetches repository discussions using the GraphQL API.
fetch_discussions() {
    local output_file="$OUTPUT_DIR/discussions_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching discussions...${NC}"

    gh api graphql -f query="
    {
      repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
        discussions(first: 100) {
          nodes {
            id, title, body, createdAt, updatedAt,
            author { login },
            category { name },
            comments(first: 50) {
              nodes { body, createdAt, author { login } }
            }
          }
        }
      }
    }" > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ Discussions saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch discussions${NC}"
}

# Displays a high-level summary of repository statistics without creating files.
show_quick_stats() {
    echo -e "${YELLOW}=== Repository Statistics for $REPO ===${NC}"
    echo ""
    echo -e "${GREEN}Issues:${NC}"
    gh api "repos/$REPO" --jq '.open_issues_count' | xargs printf "  Open: %s\n"
    echo -e "${GREEN}Pull Requests:${NC}"
    gh api "repos/$REPO/pulls?state=open" --jq 'length' | xargs printf "  Open: %s\n"
    gh api "repos/$REPO/pulls?state=closed&per_page=100" --jq 'length' | xargs printf "  Recently Closed: %s (last 100)\n"
    echo -e "${GREEN}Recent Activity:${NC}"
    echo "  Last 5 issues:"
    gh api "repos/$REPO/issues?per_page=5" --jq '.[] | "    #\(.number): \(.title)"' 2>/dev/null || echo "    No recent issues"
    echo "  Last 5 PRs:"
    gh api "repos/$REPO/pulls?per_page=5" --jq '.[] | "    #\(.number): \(.title)"' 2>/dev/null || echo "    No recent PRs"
}

# --- Main Execution Logic ---

# Print header for the main execution block.
echo -e "${GREEN}GitHub Data Fetcher${NC}"
echo -e "Repository: ${YELLOW}$REPO${NC}"
echo -e "Data Type: ${YELLOW}$DATA_TYPE${NC}"
echo ""

# Use a case statement to call the appropriate function based on the data type.
case "$DATA_TYPE" in
    issues)
        fetch_issues
        ;;
    issues-full)
        fetch_issues_full
        ;;
    pulls)
        fetch_pulls
        ;;
    pulls-full)
        fetch_pulls_full
        ;;
    discussions)
        fetch_discussions
        ;;
    all)
        # Fetch all data types sequentially.
        fetch_issues
        fetch_issues_full
        fetch_pulls
        fetch_pulls_full
        fetch_discussions
        ;;
    quick)
        show_quick_stats
        ;;
    *)
        # Handle invalid data types.
        echo -e "${RED}Error: Invalid data type '$DATA_TYPE'${NC}"
        usage
        ;;
esac

# --- Final Output ---

# If not in "quick" mode, print a confirmation message with usage hints.
if [ "$DATA_TYPE" != "quick" ]; then
    echo ""
    echo -e "${GREEN}Data fetching complete!${NC}"
    echo -e "Files saved in: ${YELLOW}$OUTPUT_DIR${NC}"
    echo ""
    echo "To analyze the data, run:"
    echo "  jq '.[].title' $OUTPUT_DIR/issues_*.json    # List issue titles"
    echo "  jq '.[].state' $OUTPUT_DIR/pulls_*.json | sort | uniq -c    # Count PR states"
fi
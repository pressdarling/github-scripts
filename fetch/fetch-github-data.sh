#!/bin/bash
# Generic GitHub Data Fetcher
# Fetches issues, PRs, and discussions from any GitHub repository
# Usage: ./fetch-github-data.sh <owner/repo> <data-type> [output-dir]
# Example: ./fetch-github-data.sh microsoft/vscode all ./data

set -euo pipefail

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Parse arguments
REPO="${1:-}"
DATA_TYPE="${2:-all}"
OUTPUT_DIR="${3:-.github-data}"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

# Function to display usage
usage() {
    cat << EOF
Usage: $0 <owner/repo> <data-type> [output-dir]

Arguments:
  owner/repo    GitHub repository (e.g., microsoft/vscode)
  data-type     Type of data to fetch:
                  - issues: Issues with basic info
                  - issues-full: Issues with comments
                  - pulls: Pull requests with basic info
                  - pulls-full: Pull requests with reviews and comments
                  - discussions: Discussions with comments
                  - all: Fetch everything
                  - quick: Quick stats only (no files created)
  output-dir    Directory to save files (default: .github-data)

Examples:
  $0 facebook/react all
  $0 nodejs/node issues-full ./data
  $0 torvalds/linux quick

EOF
    exit 1
}

# Validate arguments
if [ -z "$REPO" ]; then
    echo -e "${RED}Error: Repository argument is required${NC}"
    usage
fi

if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo -e "${RED}Error: Repository must be in format 'owner/repo'${NC}"
    usage
fi

# Check if GitHub CLI is installed
if ! command -v gh &> /dev/null; then
    echo -e "${RED}Error: GitHub CLI (gh) is not installed${NC}"
    echo "Install it from: https://cli.github.com/"
    exit 1
fi

# Split repo into owner and name for GraphQL queries
IFS='/' read -r OWNER REPO_NAME <<< "$REPO"

# Create output directory if not quick mode
if [ "$DATA_TYPE" != "quick" ]; then
    mkdir -p "$OUTPUT_DIR"
    echo -e "${GREEN}Output directory: $OUTPUT_DIR${NC}"
fi

# Function to fetch basic issues
fetch_issues() {
    local output_file="$OUTPUT_DIR/issues_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching issues...${NC}"

    gh api "repos/$REPO/issues" --paginate --jq '.' > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ Issues saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch issues${NC}"
}

# Function to fetch issues with comments
fetch_issues_full() {
    local output_file="$OUTPUT_DIR/issues_with_comments_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching issues with comments...${NC}"

    gh api graphql --paginate -f query="
    query(\$endCursor: String) {
      repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
        issues(first: 100, after: \$endCursor) {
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
            updatedAt
            author {
              login
            }
            labels(first: 10) {
              nodes {
                name
              }
            }
            comments(first: 100) {
              nodes {
                body
                createdAt
                author {
                  login
                }
              }
            }
          }
        }
      }
    }" > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ Issues with comments saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch issues with comments${NC}"
}

# Function to fetch basic PRs
fetch_pulls() {
    local output_file="$OUTPUT_DIR/pulls_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching pull requests...${NC}"

    gh api "repos/$REPO/pulls" --paginate --jq '.' > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ Pull requests saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch pull requests${NC}"
}

# Function to fetch PRs with reviews and comments
fetch_pulls_full() {
    local output_file="$OUTPUT_DIR/prs_with_reviews_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching PRs with reviews and comments...${NC}"

    gh api graphql --paginate -f query="
    query(\$endCursor: String) {
      repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
        pullRequests(first: 100, after: \$endCursor) {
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
            updatedAt
            merged
            mergedAt
            author {
              login
            }
            labels(first: 10) {
              nodes {
                name
              }
            }
            comments(first: 100) {
              nodes {
                body
                createdAt
                author {
                  login
                }
              }
            }
            reviews(first: 50) {
              nodes {
                body
                state
                createdAt
                author {
                  login
                }
                comments(first: 50) {
                  nodes {
                    body
                    createdAt
                  }
                }
              }
            }
          }
        }
      }
    }" > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ PRs with reviews saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch PRs with reviews${NC}"
}

# Function to fetch discussions
fetch_discussions() {
    local output_file="$OUTPUT_DIR/discussions_${TIMESTAMP}.json"
    echo -e "${YELLOW}Fetching discussions...${NC}"

    gh api graphql -f query="
    {
      repository(owner: \"$OWNER\", name: \"$REPO_NAME\") {
        discussions(first: 100) {
          nodes {
            id
            title
            body
            createdAt
            updatedAt
            author {
              login
            }
            category {
              name
            }
            comments(first: 50) {
              nodes {
                body
                createdAt
                author {
                  login
                }
              }
            }
          }
        }
      }
    }" > "$output_file" 2>&1 && \
        echo -e "${GREEN}✓ Discussions saved to $output_file${NC}" || \
        echo -e "${RED}✗ Failed to fetch discussions${NC}"
}

# Function to show quick stats
show_quick_stats() {
    echo -e "${YELLOW}=== Repository Statistics for $REPO ===${NC}"
    echo ""

    # Issue stats
    echo -e "${GREEN}Issues:${NC}"
    gh api "repos/$REPO" --jq '.open_issues_count' | xargs printf "  Open: %s\n"

    # PR stats
    echo -e "${GREEN}Pull Requests:${NC}"
    gh api "repos/$REPO/pulls?state=open" --jq 'length' | xargs printf "  Open: %s\n"
    gh api "repos/$REPO/pulls?state=closed&per_page=100" --jq 'length' | xargs printf "  Recently Closed: %s (last 100)\n"

    # Recent activity
    echo -e "${GREEN}Recent Activity:${NC}"
    echo "  Last 5 issues:"
    gh api "repos/$REPO/issues?per_page=5" --jq '.[] | "    #\(.number): \(.title)"' 2>/dev/null || echo "    No recent issues"

    echo "  Last 5 PRs:"
    gh api "repos/$REPO/pulls?per_page=5" --jq '.[] | "    #\(.number): \(.title)"' 2>/dev/null || echo "    No recent PRs"
}

# Main execution
echo -e "${GREEN}GitHub Data Fetcher${NC}"
echo -e "Repository: ${YELLOW}$REPO${NC}"
echo -e "Data Type: ${YELLOW}$DATA_TYPE${NC}"
echo ""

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
        echo -e "${RED}Error: Invalid data type '$DATA_TYPE'${NC}"
        usage
        ;;
esac

if [ "$DATA_TYPE" != "quick" ]; then
    echo ""
    echo -e "${GREEN}Data fetching complete!${NC}"
    echo -e "Files saved in: ${YELLOW}$OUTPUT_DIR${NC}"
    echo ""
    echo "To analyse the data, run:"
    echo "  jq '.[].title' $OUTPUT_DIR/issues_*.json    # List issue titles"
    echo "  jq '.[].state' $OUTPUT_DIR/pulls_*.json | sort | uniq -c    # Count PR states"
fi
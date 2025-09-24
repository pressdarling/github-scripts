# GitHub Scripts Collection

A comprehensive collection of reusable scripts for GitHub repository management, data fetching, and analysis. These scripts work with any GitHub repository and provide powerful insights into project health, activity, and trends.

## Quick Start

```bash
# Clone or copy scripts to your preferred location
cd ~/tmp/github-scripts

# Make scripts executable
chmod +x fetch/*.sh analyse/*.sh utilities/*.sh

# Fetch all data for a repository
./fetch/fetch-github-data.sh facebook/react all

# analyse repository activity
./analyse/analyse-activity.sh microsoft/vscode 30

# Get quick stats
./fetch/fetch-github-data.sh nodejs/node quick
```

## Prerequisites

- **GitHub CLI (`gh`)**: Install from https://cli.github.com/
- **jq**: JSON processor for parsing API responses
  - macOS: `brew install jq`
  - Linux: `apt-get install jq` or `yum install jq`
  - Windows: Download from https://stedolan.github.io/jq/download/
- **Python 3**: For analysis scripts (optional)
- **Git**: For utility scripts

## Directory Structure

```
github-scripts/
├── fetch/                    # Data fetching scripts
│   ├── fetch-github-data.sh         # Main fetcher with all options
│   ├── fetch-issues-with-comments.sh # Detailed issue data
│   ├── fetch-prs-with-reviews.sh    # PR data with reviews
│   ├── fetch-issues-quick.sh        # Quick issue browser
│   └── fetch-discussions.sh         # Discussions (if created)
├── analyse/                  # Analysis and reporting
│   ├── analyse-activity.sh          # Repository activity analysis
│   └── extract-ai-reviews.sh        # Extract AI review comments
└── utilities/                # Git and PR management
    ├── fork-as-submodule.sh          # Fork a repo and add it as a submodule
    └── rebase-branches.sh            # Rebase multiple branches
```

## Scripts Documentation

### Data Fetching Scripts

#### `fetch/fetch-github-data.sh`
Main script for fetching GitHub data with multiple options.

```bash
Usage: ./fetch-github-data.sh <owner/repo> <data-type> [output-dir]

Data types:
  - issues: Basic issue information
  - issues-full: Issues with all comments
  - pulls: Basic PR information
  - pulls-full: PRs with reviews and comments
  - discussions: Discussions with comments
  - all: Fetch everything
  - quick: Show quick stats without saving files

Examples:
  ./fetch-github-data.sh torvalds/linux quick
  ./fetch-github-data.sh facebook/react all ./data
  ./fetch-github-data.sh nodejs/node issues-full
```

#### `fetch/fetch-issues-with-comments.sh`
Fetch complete issue data with advanced filtering.

```bash
Usage: ./fetch-issues-with-comments.sh <owner/repo> [options]

Options:
  -o, --output FILE     Output file
  -f, --format FORMAT   json, csv, or markdown
  -s, --state STATE     open, closed, or all
  -l, --limit NUMBER    Maximum issues to fetch

Examples:
  ./fetch-issues-with-comments.sh rust-lang/rust --state open
  ./fetch-issues-with-comments.sh golang/go --format csv
```

#### `fetch/fetch-prs-with-reviews.sh`
Fetch pull requests with complete review data.

```bash
Usage: ./fetch-prs-with-reviews.sh <owner/repo> [options]

Options:
  -o, --output FILE     Output file
  -f, --format FORMAT   json, csv, markdown, or summary
  -s, --state STATE     open, closed, merged, or all
  -m, --merged          Only merged PRs
  -d, --draft           Include draft PRs

Examples:
  ./fetch-prs-with-reviews.sh kubernetes/kubernetes --merged
  ./fetch-prs-with-reviews.sh docker/docker --format summary
```

### Analysis Scripts

#### `analyse/analyse-activity.sh`
Comprehensive repository activity analysis with health scoring.

```bash
Usage: ./analyse-activity.sh <owner/repo> [days]

Provides:
  - Repository statistics
  - Recent activity summary
  - Top contributors
  - Response time metrics
  - Hot topics (most discussed)
  - Activity patterns
  - Health score calculation

Examples:
  ./analyse-activity.sh apache/spark 30      # Last 30 days
  ./analyse-activity.sh elastic/elasticsearch 90  # Last quarter
  ./analyse-activity.sh tensorflow/tensorflow 7   # Last week
```

#### `analyse/extract-ai-reviews.sh`
Extract AI-generated reviews from pull requests.

```bash
Usage: ./extract-ai-reviews.sh [repo] [pr-number]

Default: facebook/react PR #81

Examples:
  ./extract-ai-reviews.sh microsoft/vscode 12345
  ./extract-ai-reviews.sh facebook/react 9876
```

### Utility Scripts

#### `utilities/rebase-branches.sh`
Rebase multiple branches onto the latest main/master.

```bash
Usage: ./rebase-branches.sh

Features:
  - Fetches latest from upstream
  - Rebases all feature branches
  - Reports conflicts
  - Returns to original branch

Example:
  cd your-repo && ./rebase-branches.sh
```

## Common Workflows

### 1. Complete Repository Analysis
```bash
# Fetch all data
./fetch/fetch-github-data.sh owner/repo all ./data

# analyse activity
./analyse/analyse-activity.sh owner/repo 30

# Check specific issues
./fetch/fetch-issues-with-comments.sh owner/repo --state open --format markdown
```

### 2. PR Review Workflow
```bash
# Get PR summary
./fetch/fetch-prs-with-reviews.sh owner/repo --format summary

# Fetch specific PR data
./fetch/fetch-prs-with-reviews.sh owner/repo --state open --output prs.json

# Extract AI reviews if present
./analyse/extract-ai-reviews.sh owner/repo 123
```

### 3. Quick Health Check
```bash
# Quick stats
./fetch/fetch-github-data.sh owner/repo quick

# Activity analysis
./analyse/analyse-activity.sh owner/repo 7
```

### 4. Data Export for Reporting
```bash
# Export issues to CSV
./fetch/fetch-issues-with-comments.sh owner/repo --format csv --output issues.csv

# Export PRs to Markdown
./fetch/fetch-prs-with-reviews.sh owner/repo --format markdown --output prs.md

# Create JSON dataset
./fetch/fetch-github-data.sh owner/repo all ./dataset
```

## Output Files

Scripts create timestamped files by default:
- JSON files: `*_YYYYMMDD_HHMMSS.json`
- CSV files: `*_YYYYMMDD.csv`
- Markdown files: `*_YYYYMMDD.md`

Default output directory: `.github-data/` (configurable)

## Tips and Best Practices

1. **API Rate Limits**: GitHub API has rate limits. Use `gh api rate_limit` to check status.

2. **Large Repositories**: For repos with many issues/PRs, use `--limit` to restrict data.

3. **Caching**: Fetched data is timestamped. Reuse files when possible to avoid API calls.

4. **Authentication**: Ensure `gh auth login` is configured for private repositories.

5. **Parallel Fetching**: Run multiple fetch scripts in parallel for different data types:
   ```bash
   ./fetch/fetch-issues-with-comments.sh repo &
   ./fetch/fetch-prs-with-reviews.sh repo &
   wait
   ```

## Environment Variables

Optional environment variables for customization:

```bash
export GITHUB_TOKEN="your-token"     # Alternative to gh auth
export GITHUB_API_URL="..."          # For GitHub Enterprise
export OUTPUT_DIR="/custom/path"     # Default output directory
```

## Troubleshooting

### "gh: command not found"
Install GitHub CLI from https://cli.github.com/

### "jq: command not found"
Install jq for your platform (see Prerequisites)

### "API rate limit exceeded"
Wait for rate limit reset or authenticate with `gh auth login`

### "Repository not found"
Check repository format (owner/repo) and permissions

## Contributing

To add new scripts:
1. Follow the existing naming convention
2. Include usage documentation in script header
3. Support common options (--help, --output, --format)
4. Use consistent error handling and colors
5. Update this README with examples

## License

These scripts are provided as-is for educational and productivity purposes. Adapt them freely for your needs.

## Credits

Created from patterns observed in GitHub API usage and repository management workflows. Based on real-world needs for repository analysis and PR management.
# GitHub Scripts Collection

A comprehensive collection of reusable scripts for GitHub repository management, data fetching, and analysis. These scripts work with any GitHub repository and provide powerful insights into project health, activity, and trends.

## Quick Start

```bash
# Clone or copy scripts to your preferred location
cd ~/tmp/github-scripts

# Make scripts executable
chmod +x fetch/*.sh analyse/*.sh utilities/*.sh pr2md.py

# Fetch all data for a repository
./fetch/fetch-github-data.sh facebook/react all

# Analyse repository activity
./analyse/analyse-activity.sh microsoft/vscode 30

# Get quick stats
./fetch/fetch-github-data.sh nodejs/node quick

# Render a PR to Markdown
./pr2md.py 123 facebook/react > pr-123.md
```

## Prerequisites

- **GitHub CLI (`gh`)**: Install from https://cli.github.com/
- **jq**: JSON processor for parsing API responses
  - macOS: `brew install jq`
  - Linux: `apt-get install jq` or `yum install jq`
  - Windows: Download from https://stedolan.github.io/jq/download/
- **Python 3**: For `pr2md.py` and other Python-based scripts.
- **Git**: For utility scripts.
- **ripgrep (rg)**: Optional, for `fetch-issues-quick.sh`.

## Directory Structure

```
github-scripts/
├── analyse/                  # Analysis and reporting scripts
│   ├── analyse-activity.sh          # Analyzes repository activity and health
│   └── extract-ai-reviews.sh        # Extracts AI-generated review comments
├── fetch/                    # Data fetching scripts
│   ├── fetch-github-data.sh         # Main fetcher for issues, PRs, etc.
│   ├── fetch-issues-quick.sh        # Provides a quick issue overview
│   ├── fetch-issues-with-comments.sh # Fetches detailed issue data with comments
│   └── fetch-prs-with-reviews.sh    # Fetches detailed PR data with reviews
├── utilities/                # Git and PR management utilities
│   ├── fork-as-submodule.sh         # Forks a repo and adds it as a submodule
│   └── rebase-branches.sh           # Automates a multi-branch rebase workflow
└── pr2md.py                  # Converts a PR to a Markdown document
```

## Scripts Documentation

### Python Utility Scripts

#### `pr2md.py`
Renders a GitHub Pull Request into a clean and readable Markdown document. It fetches the PR description, full diff, and all review comments, making it ideal for offline review or archival.

```bash
Usage: python pr2md.py <pr_number> <repo> [--reviewer <login>]

Examples:
  # Get a full Markdown representation of PR #123
  python pr2md.py 123 facebook/react > pr-123.md

  # Only include comments from a specific reviewer
  python pr2md.py 456 my-org/my-repo --reviewer "github-actions[bot]"
```

### Data Fetching Scripts

#### `fetch/fetch-github-data.sh`
A general-purpose tool to fetch various types of data from a GitHub repository, including issues, pull requests, and discussions. It saves the output as timestamped JSON files and offers a "quick" mode for a fast, high-level statistical overview.

```bash
Usage: ./fetch-github-data.sh <owner/repo> <data-type> [output-dir]

Examples:
  ./fetch-github-data.sh torvalds/linux quick
  ./fetch-github-data.sh facebook/react all ./data
```

#### `fetch/fetch-issues-with-comments.sh`
Retrieves comprehensive data for issues, including their full comment threads. It supports filtering by state and can output the data in multiple formats (JSON, CSV, Markdown).

```bash
Usage: ./fetch-issues-with-comments.sh <owner/repo> [options]

Options:
  -f, --format FORMAT   json, csv, or markdown
  -s, --state STATE     open, closed, or all
```

#### `fetch/fetch-prs-with-reviews.sh`
Retrieves detailed information about pull requests, including reviews and comments. It supports filtering by state and can output in various formats like JSON, CSV, Markdown, or a quick summary.

```bash
Usage: ./fetch-prs-with-reviews.sh <owner/repo> [options]

Options:
  -f, --format FORMAT   json, csv, markdown, or summary
  -s, --state STATE     open, closed, merged, or all
```

#### `fetch/fetch-issues-quick.sh`
Provides a quick, high-level overview of issues within the current repository context. It displays recent issues, allows for searching, and shows overall statistics.

```bash
Usage: ./fetch-issues-quick.sh [search-term1] ...

Example:
  ./fetch-issues-quick.sh "bug" "refactor"
```

### Analysis Scripts

#### `analyse/analyse-activity.sh`
Provides a comprehensive analysis of a repository's activity over a specified period. It presents insights into repository health, contributor activity, and issue/PR trends.

```bash
Usage: ./analyse-activity.sh <owner/repo> [days]

Example:
  ./analyse-activity.sh apache/spark 30
```

#### `analyse/extract-ai-reviews.sh`
Fetches and extracts AI-generated reviews and comments from a pull request. It identifies reviews from common AI assistants like Gemini, Copilot, and Claude.

```bash
Usage: ./extract-ai-reviews.sh [repo] [pr-number]

Example:
  ./extract-ai-reviews.sh microsoft/vscode 12345
```

### Utility Scripts

#### `utilities/fork-as-submodule.sh`
Automates the process of forking a GitHub repository and adding that fork as a git submodule to the current project. It intelligently handles URL types and provides robust cleanup.

```bash
Usage: ./fork-as-submodule.sh [OPTIONS] ORIGINAL_REPO [PATH_PREFIX] [FORK_DEST]

Example:
  # Fork torvalds/linux and add it to the `vendor/` directory
  ./fork-as-submodule.sh torvalds/linux vendor
```

#### `utilities/rebase-branches.sh`
Automates a complex, multi-stage rebase process for a specific, hardcoded set of branches. It is designed for a workflow where feature branches are built upon corresponding initialization branches.

```bash
Usage: ./rebase-branches.sh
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
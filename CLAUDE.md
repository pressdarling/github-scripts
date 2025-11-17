# CLAUDE.md - AI Assistant Guide for github-scripts

## Project Overview

This repository contains a comprehensive collection of reusable Bash and Python scripts for GitHub repository management, data fetching, and analysis. The scripts are designed to work with any GitHub repository and provide powerful insights into project health, activity, and trends.

**Primary Purpose**: Provide a toolkit for GitHub data extraction, analysis, and automation that can be used across any repository.

**Key Capabilities**:
- Fetch issues, PRs, and discussions with full metadata
- Analyze repository health and contributor activity
- Extract review comments and AI-generated reviews
- Manage git workflows (rebasing, forking)
- Convert PR data to readable markdown format

## Repository Structure

```
github-scripts/
├── fetch/                          # Data fetching scripts (Bash + GitHub CLI)
│   ├── fetch-github-data.sh        # Main unified fetcher
│   ├── fetch-issues-with-comments.sh
│   ├── fetch-issues-quick.sh
│   └── fetch-prs-with-reviews.sh
├── analyse/                        # Analysis and reporting scripts
│   ├── analyse-activity.sh         # Repository health analysis
│   └── extract-ai-reviews.sh       # AI review comment extraction
├── utilities/                      # Git workflow utilities
│   ├── fork-as-submodule.sh
│   └── rebase-branches.sh
├── pr2md.py                        # Python tool: PR to Markdown converter
├── README.md                       # User-facing documentation
└── CLAUDE.md                       # This file - AI assistant guide
```

### Directory Conventions

- **fetch/**: All scripts that retrieve data from GitHub API
- **analyse/**: All scripts that process and analyze GitHub data
- **utilities/**: Git and workflow automation scripts
- **Root level**: Standalone tools that don't fit the above categories

## Technology Stack

### Core Dependencies

1. **GitHub CLI (`gh`)** - PRIMARY tool for GitHub API interaction
   - Must be installed and authenticated (`gh auth login`)
   - Used for all API calls, GraphQL queries
   - Check availability: `command -v gh &> /dev/null`

2. **jq** - JSON parsing and processing
   - Required for data manipulation
   - Used extensively in analysis scripts

3. **Bash 4.0+** - Shell scripting
   - All scripts use `set -euo pipefail` for strict error handling
   - POSIX-compatible where possible

4. **Python 3.7+** - For pr2md.py
   - Standard library only (no external dependencies)
   - Uses subprocess to call `gh` CLI

### Optional Tools

- **Git**: For utility scripts
- **Date utilities**: macOS vs Linux compatibility handled

## Coding Conventions and Standards

### Bash Scripts

#### Script Header Format

Every Bash script MUST include:

```bash
#!/bin/bash
# <Brief Description>
# <Detailed purpose explanation>
# Usage: <command with args>
# Example: <concrete example>

set -euo pipefail
```

**Explanation of `set -euo pipefail`**:
- `-e`: Exit immediately if any command fails
- `-u`: Treat undefined variables as errors
- `-o pipefail`: Fail pipeline if any command in pipe fails

#### Color Coding Standards

All scripts use consistent ANSI color codes:

```bash
RED='\033[0;31m'      # Errors
GREEN='\033[0;32m'    # Success messages
YELLOW='\033[1;33m'   # Warnings, info
BLUE='\033[0;34m'     # Section headers
MAGENTA='\033[0;35m'  # Special highlights
CYAN='\033[0;36m'     # Decorative elements
NC='\033[0m'          # No Color (reset)
```

#### Argument Parsing Pattern

Standard pattern used across all scripts:

```bash
# Parse positional arguments
REPO="${1:-}"           # Default to empty if not provided
DATA_TYPE="${2:-all}"   # Default to 'all'
OUTPUT_DIR="${3:-.github-data}"  # Default to .github-data

# Validation
if [ -z "$REPO" ]; then
    echo -e "${RED}Error: Repository argument is required${NC}"
    usage
fi

# Repository format validation
if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo -e "${RED}Error: Repository must be in format 'owner/repo'${NC}"
    exit 1
fi
```

#### Help/Usage Function Pattern

```bash
usage() {
    cat << EOF
Usage: $0 <owner/repo> <data-type> [output-dir]

Arguments:
  owner/repo    GitHub repository (e.g., microsoft/vscode)
  data-type     Type of data to fetch...

Examples:
  $0 facebook/react all
  $0 nodejs/node issues-full ./data

EOF
    exit 1
}
```

#### Error Handling Pattern

```bash
# Check for required tools
if ! command -v gh &> /dev/null; then
    echo -e "${RED}Error: GitHub CLI (gh) is not installed${NC}"
    echo "Install it from: https://cli.github.com/"
    exit 1
fi

# API call with error handling
gh api "repos/$REPO/issues" --paginate --jq '.' > "$output_file" 2>&1 && \
    echo -e "${GREEN}✓ Issues saved to $output_file${NC}" || \
    echo -e "${RED}✗ Failed to fetch issues${NC}"
```

#### Date Handling (Cross-platform)

Handle macOS vs Linux differences:

```bash
if [[ "$OSTYPE" == "darwin"* ]]; then
    # macOS
    SINCE_DATE=$(date -v-${PERIOD}d '+%Y-%m-%d')
else
    # Linux
    SINCE_DATE=$(date -d "$PERIOD days ago" '+%Y-%m-%d')
fi
```

### Python Scripts (pr2md.py)

#### Python Conventions

1. **Shebang**: `#!/usr/bin/env python3`
2. **Type hints**: Use typing module for function signatures
3. **Error handling**: Proper try/except with specific messages
4. **Subprocess usage**: Always use `subprocess.run()` with proper parameters

```python
def _run(cmd: List[str]) -> Tuple[int, str, str]:
    proc = subprocess.run(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=False,
    )
    return proc.returncode, proc.stdout, proc.stderr
```

5. **Exit codes**: Use `sys.exit(1)` for errors
6. **Argument parsing**: Use `argparse` module

## GitHub API Interaction Patterns

### Using GitHub CLI

#### REST API Calls

```bash
# Simple GET request
gh api "repos/$REPO/issues"

# With pagination
gh api "repos/$REPO/issues" --paginate

# With jq filtering
gh api "repos/$REPO/issues" --jq '.[] | .title'

# Specific API endpoint with parameters
gh api "repos/$REPO/pulls?state=open&per_page=100"
```

#### GraphQL Queries

```bash
# GraphQL with pagination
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
      }
    }
  }
}"
```

#### Multi-page Fetching Pattern

```bash
# Manual pagination for REST API
all_comments=()
page=1
while true; do
    path="/repos/$REPO/pulls/$PR_NUMBER/comments?per_page=100&page=$page"
    code, out, err = _run(["gh", "api", path])
    batch=$(echo "$out" | jq '.')
    if [ -z "$batch" ] || [ "$batch" = "[]" ]; then
        break
    fi
    all_comments+=("$batch")
    page=$((page + 1))
    if [ $page -gt 10 ]; then  # Safety cap
        break
    fi
done
```

## Output File Conventions

### Naming Patterns

All generated files follow these conventions:

- **JSON files**: `<type>_YYYYMMDD_HHMMSS.json` (e.g., `issues_20231215_143022.json`)
- **CSV files**: `<type>_YYYYMMDD.csv` (e.g., `issues_20231215.csv`)
- **Markdown files**: `<type>_YYYYMMDD.md` (e.g., `prs_20231215.md`)

### Default Output Directory

- Default: `.github-data/` (in current working directory)
- Configurable via arguments or `OUTPUT_DIR` environment variable
- Created automatically if it doesn't exist

### Data Formats

#### JSON Structure

```json
{
  "number": 123,
  "title": "Fix bug in parser",
  "state": "open",
  "author": {
    "login": "username"
  },
  "comments": [
    {
      "body": "Comment text",
      "createdAt": "2023-12-15T14:30:22Z",
      "author": {
        "login": "reviewer"
      }
    }
  ]
}
```

## Common Development Tasks

### Adding a New Fetch Script

1. **Choose the correct directory**: `fetch/`
2. **Follow naming convention**: `fetch-<resource>-<detail-level>.sh`
3. **Include standard header**: See "Script Header Format" above
4. **Implement standard argument parsing**: See "Argument Parsing Pattern"
5. **Add help function**: See "Help/Usage Function Pattern"
6. **Use consistent color coding**: See "Color Coding Standards"
7. **Handle errors gracefully**: See "Error Handling Pattern"
8. **Update README.md**: Add documentation with examples
9. **Make executable**: `chmod +x fetch/<script-name>.sh`

### Adding a New Analysis Script

1. **Directory**: `analyse/`
2. **Naming**: `analyse-<analysis-type>.sh`
3. **Input**: Either fetch data or use existing JSON files
4. **Output**: Human-readable reports with color-coded sections
5. **Structure**: Use decorative headers (CYAN lines, section titles)

### Modifying Existing Scripts

When modifying scripts:

1. **Test with multiple repositories**: Small and large repos
2. **Check error handling**: Test failure cases (invalid repo, network issues)
3. **Validate output format**: Ensure backward compatibility
4. **Update usage/help text**: Keep documentation current
5. **Test cross-platform**: Check macOS/Linux compatibility if using date/find/etc.

## Important Patterns and Conventions

### Repository Format Validation

Always validate `owner/repo` format:

```bash
if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo -e "${RED}Error: Repository must be in format 'owner/repo'${NC}"
    exit 1
fi
```

### Splitting Repository String

```bash
IFS='/' read -r OWNER REPO_NAME <<< "$REPO"
```

### Safe File Writing

```bash
# Create directory first
mkdir -p "$OUTPUT_DIR"

# Write with error handling
gh api "repos/$REPO/issues" > "$output_file" 2>&1 && \
    echo -e "${GREEN}✓ Success${NC}" || \
    echo -e "${RED}✗ Failed${NC}"
```

### Timestamps

```bash
# For filenames
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

# For date comparisons
SINCE_DATE=$(date -d "30 days ago" '+%Y-%m-%d')
```

### Section Headers in Output

```bash
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}     Section Title${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
```

## Git Workflow

### Branch Naming

The repository uses feature branches for development:
- Pattern: `claude/claude-md-<session-id>`
- Always develop on designated feature branches
- Never push directly to main unless explicitly instructed

### Commit Messages

Standard commit message format:
- Clear, concise description of changes
- Start with verb in imperative mood (Add, Fix, Update, Remove)
- Examples:
  - "Add fetch script for discussions"
  - "Fix date parsing for macOS compatibility"
  - "Update README with new script examples"

### Push Protocol

```bash
# Always use -u flag for new branches
git push -u origin <branch-name>

# Branch must start with 'claude/' and match session ID
# Network failures: retry up to 4 times with exponential backoff (2s, 4s, 8s, 16s)
```

## Testing and Validation

### Manual Testing Checklist

When creating or modifying scripts:

- [ ] Test with valid repository (e.g., `facebook/react`)
- [ ] Test with invalid repository format (should fail gracefully)
- [ ] Test with non-existent repository (should show error)
- [ ] Test help flag (`--help`, `-h`)
- [ ] Test all output formats (json, csv, markdown if applicable)
- [ ] Test with different states (open, closed, all)
- [ ] Test pagination with large datasets
- [ ] Verify output file naming and timestamps
- [ ] Check color output renders correctly
- [ ] Verify cross-platform compatibility (if using date/find/grep)

### Rate Limit Awareness

GitHub API has rate limits:

```bash
# Check current rate limit
gh api rate_limit

# For large repos, use --limit flag to restrict data
./fetch-issues-with-comments.sh owner/repo --limit 100
```

## Common Pitfalls to Avoid

### 1. Missing Error Handling

❌ **Bad**:
```bash
gh api "repos/$REPO/issues" > output.json
```

✅ **Good**:
```bash
gh api "repos/$REPO/issues" > output.json 2>&1 && \
    echo -e "${GREEN}✓ Success${NC}" || \
    echo -e "${RED}✗ Failed${NC}"
```

### 2. Hardcoded Values

❌ **Bad**:
```bash
OUTPUT_DIR="./data"
```

✅ **Good**:
```bash
OUTPUT_DIR="${3:-.github-data}"  # Configurable with default
```

### 3. Missing Input Validation

❌ **Bad**:
```bash
REPO="$1"
gh api "repos/$REPO/issues"
```

✅ **Good**:
```bash
REPO="${1:-}"
if [ -z "$REPO" ] || [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
    echo -e "${RED}Error: Invalid repository format${NC}"
    exit 1
fi
```

### 4. Platform-Specific Commands

❌ **Bad**:
```bash
SINCE_DATE=$(date -d "30 days ago" '+%Y-%m-%d')  # Linux only
```

✅ **Good**:
```bash
if [[ "$OSTYPE" == "darwin"* ]]; then
    SINCE_DATE=$(date -v-30d '+%Y-%m-%d')
else
    SINCE_DATE=$(date -d "30 days ago" '+%Y-%m-%d')
fi
```

### 5. Unquoted Variables

❌ **Bad**:
```bash
if [ -z $REPO ]; then
```

✅ **Good**:
```bash
if [ -z "$REPO" ]; then
```

## AI Assistant Guidelines

### When Adding New Features

1. **Understand the pattern**: Review similar existing scripts first
2. **Follow conventions**: Use established patterns for argument parsing, error handling, colors
3. **Be consistent**: Match the style of existing code exactly
4. **Document thoroughly**: Update README.md with usage examples
5. **Test comprehensively**: Verify with multiple scenarios

### When Debugging

1. **Check dependencies first**: Verify `gh` is installed and authenticated
2. **Validate input format**: Ensure repository is in `owner/repo` format
3. **Test API connectivity**: Try simple `gh api` calls manually
4. **Review error messages**: Look for specific GitHub API errors
5. **Check rate limits**: Use `gh api rate_limit`

### When Refactoring

1. **Preserve backward compatibility**: Don't break existing usage patterns
2. **Update all documentation**: README.md, script help text, this file
3. **Test all affected scripts**: Changes may impact multiple files
4. **Maintain color consistency**: Keep the same color coding
5. **Keep error handling robust**: Don't remove safety checks

### Best Practices for AI Assistants

1. **Read existing code first**: Always examine similar scripts before creating new ones
2. **Follow patterns exactly**: This codebase has established conventions - use them
3. **Provide complete solutions**: Include error handling, help text, examples
4. **Test mentally**: Think through edge cases and error scenarios
5. **Document clearly**: Explain what the code does and why
6. **Be explicit**: Don't assume defaults, specify all parameters clearly

## Environment Variables

Optional environment variables that can be set:

```bash
export GITHUB_TOKEN="ghp_..."      # Alternative to gh auth (rarely needed)
export GITHUB_API_URL="..."        # For GitHub Enterprise
export OUTPUT_DIR="/custom/path"   # Override default output directory
```

## Quick Reference

### Script Usage Examples

```bash
# Fetch all data
./fetch/fetch-github-data.sh facebook/react all

# Quick stats
./fetch/fetch-github-data.sh nodejs/node quick

# Analyze activity
./analyse/analyse-activity.sh microsoft/vscode 30

# Convert PR to markdown
python3 pr2md.py 12345 owner/repo > pr.md

# With reviewer filter
python3 pr2md.py 12345 owner/repo --reviewer username > pr.md
```

### Common jq Patterns

```bash
# List all issue titles
jq '.[].title' issues.json

# Count issues by state
jq '.[].state' issues.json | sort | uniq -c

# Filter open issues
jq '[.[] | select(.state == "open")]' issues.json

# Extract specific fields
jq '.[] | {number, title, author: .author.login}' issues.json
```

## Maintenance Notes

### Regular Updates Needed

1. **README.md**: When adding new scripts or changing usage
2. **This file (CLAUDE.md)**: When patterns or conventions change
3. **Script help text**: When modifying arguments or behavior
4. **Examples**: Keep them current and tested

### Compatibility Considerations

- **GitHub API changes**: Monitor GitHub CLI changelog for breaking changes
- **Bash version**: Maintain compatibility with Bash 4.0+
- **Python version**: Keep compatible with Python 3.7+
- **Cross-platform**: Always test macOS and Linux when using system commands

## File Permissions

All shell scripts should be executable:

```bash
chmod +x fetch/*.sh
chmod +x analyse/*.sh
chmod +x utilities/*.sh
```

Python scripts should also be executable:

```bash
chmod +x pr2md.py
```

## Summary

This repository is a toolkit for GitHub data extraction and analysis. The codebase follows strict conventions:

- **Bash scripts**: Use `set -euo pipefail`, consistent colors, standard argument parsing
- **Error handling**: Always check for required tools and validate inputs
- **Output files**: Timestamped, organized, multiple formats supported
- **Documentation**: Every script includes usage examples and help text
- **GitHub API**: Exclusively use `gh` CLI for all API interactions
- **Compatibility**: Handle macOS/Linux differences where needed

When working with this codebase, always prioritize consistency, error handling, and user experience. Follow the established patterns exactly, and the code will integrate seamlessly.

---

**Last Updated**: 2025-11-17
**For Questions**: Review existing scripts, README.md, or this guide

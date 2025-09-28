#!/usr/bin/env bash
#
# Fork and Add as Git Submodule
#
# Description:
#   This script automates the process of forking a GitHub repository and then
#   adding that fork as a git submodule to the current project. It is designed
#   to be robust, with features like automatic URL type detection (SSH/HTTPS),
#   cleanup on failure, and smart argument parsing.
#
#   The script also configures an "upstream" remote in the new submodule,
#   pointing to the original repository to make fetching future updates easy.
#
# Usage:
#   ./fork-as-submodule.sh [OPTIONS] ORIGINAL_REPO [PATH_PREFIX|FORK_DEST] [FORK_DEST]
#
# Arguments:
#   ORIGINAL_REPO: The repository to fork, in 'owner/repo' format.
#   PATH_PREFIX:   Optional. A directory prefix where the submodule will be placed.
#                  The script automatically detects this if the argument does not contain '/'.
#   FORK_DEST:     Optional. The destination for the fork, in 'user/repo' format.
#                  If not provided, it defaults to the current authenticated user.
#                  Detected automatically if the argument contains '/'.
#
# Options:
#   -h, --help          Show this help message and exit.
#   -v, --verbose       Enable verbose logging for detailed output.
#   -n, --dry-run       Show the commands that would be executed without running them.
#   -f, --force         Force the operation, removing an existing submodule at the target path.
#   -c, --check         Perform environment checks (dependencies, auth) and exit.
#   -p, --path PREFIX   Explicitly set the submodule path prefix. Overrides auto-detection.
#   -t, --fork-to REPO  Explicitly set the fork destination. Overrides auto-detection.
#   -w, --wait          Wait for the fork to become available on GitHub's backend before proceeding.
#   -s, --shallow       Perform a shallow clone (--depth 1) of the submodule.
#   -b, --branch NAME   Check out a specific branch for the submodule.
#
# Dependencies:
#   - git: The version control system.
#   - gh: The GitHub CLI, must be installed and authenticated.
#   - jq: A command-line JSON processor.
#

# --- Script Setup ---

# Exit immediately if a command exits with a non-zero status.
# Treat unset variables as an error.
# The return value of a pipeline is the status of the last command to exit with a non-zero status.
set -euo pipefail

# Script metadata for version and name.
SCRIPT_NAME="${0##*/}"
VERSION="2.0.0"

# --- Global State and Configuration ---

# Global flags to track the script's progress for robust cleanup.
FORK_CREATED=false
SUBMODULE_ADDED=false
SUBMODULE_PATH_CREATED=""
OPERATION_IN_PROGRESS=""

# Caching for expensive or repeated operations to improve performance.
CURRENT_USER_CACHE=""
URL_TYPE_CACHE=""
GIT_DIR_CACHE=""

# Configuration flags, set by command-line options.
VERBOSE=false
DRY_RUN=false
FORCE=false
CHECK_ONLY=false
WAIT_FOR_FORK=false
SHALLOW_CLONE=false
BRANCH=""

# Variables to be populated by argument parsing.
ORIGINAL_REPO=""
NEW_REPO=""
SUBMODULE_PATH=""
PATH_PREFIX=""
FORK_TO=""

# --- Logging and UI ---

# Set color codes for output, detecting terminal capabilities first.
if [[ -t 2 ]] && command -v tput >/dev/null 2>&1; then
  RED="$(tput setaf 1 2>/dev/null)" || RED='\033[0;31m'
  GREEN="$(tput setaf 2 2>/dev/null)" || GREEN='\033[0;32m'
  YELLOW="$(tput setaf 3 2>/dev/null)" || YELLOW='\033[1;33m'
  BLUE="$(tput setaf 4 2>/dev/null)" || BLUE='\033[0;34m'
  NC="$(tput sgr0 2>/dev/null)" || NC='\033[0m'
else
  RED='\033[0;31m'
  GREEN='\033[0;32m'
  YELLOW='\033[1;33m'
  BLUE='\033[0;34m'
  NC='\033[0m'
fi

# A unified logging function for consistent message formatting.
# Usage: log_msg LEVEL "Your message here"
log_msg() {
  local level="$1"
  shift
  local color=""

  case "$level" in
  INFO)
    [[ "$VERBOSE" == true ]] || return 0
    color="$BLUE"
    ;;
  WARN) color="$YELLOW" ;;
  ERROR) color="$RED" ;;
  SUCCESS) color="$GREEN" ;;
  DEBUG)
    [[ "${DEBUG:-false}" == true ]] || return 0
    color="$BLUE"
    ;;
  esac

  # Use printf for better portability and to handle special characters.
  printf "%b[%s]%b %s\n" "${color}" "${level}" "${NC}" "$*" >&2
}

# --- Cleanup and Signal Handling ---

# This function is triggered on script exit, interrupt, or termination.
# It cleans up any partially completed operations to leave the git repo in a clean state.
cleanup_on_exit() {
  local exit_code=$?

  if [[ $exit_code -ne 0 && -n "$OPERATION_IN_PROGRESS" ]]; then
    log_msg WARN "Operation interrupted: $OPERATION_IN_PROGRESS"

    # If a submodule was partially added, attempt to remove it cleanly.
    if [[ "$SUBMODULE_ADDED" == true && -n "$SUBMODULE_PATH_CREATED" ]]; then
      log_msg INFO "Cleaning up partially added submodule..."
      git submodule deinit -f "$SUBMODULE_PATH_CREATED" 2>/dev/null || true
      git rm -f "$SUBMODULE_PATH_CREATED" 2>/dev/null || true
      rm -rf "$SUBMODULE_PATH_CREATED" 2>/dev/null || true
    fi
  fi

  return $exit_code
}

# Register the cleanup function to be called on EXIT, INT, and TERM signals.
trap cleanup_on_exit EXIT INT TERM

# --- Helper Functions ---

# Displays the detailed usage information for the script.
show_usage() {
echo "Script name: $SCRIPT_NAME"
echo "Version: $VERSION"
  cat <<'EOF'
Usage: fork-submodule-robust.sh [OPTIONS] ORIGINAL_REPO [PATH_PREFIX|FORK_DEST] [FORK_DEST]

Fork a GitHub repository and add it as a git submodule.
Smart argument detection automatically determines whether arguments are path prefixes or fork destinations.

ARGUMENTS:
    ORIGINAL_REPO        Original repository in format 'owner/repo'
    PATH_PREFIX          Directory prefix for submodule (detected if no '/')
    FORK_DEST           Fork destination 'user/repo' (detected if contains '/')

OPTIONS:
    -h, --help          Show this help message
    -v, --verbose       Enable verbose output
    -n, --dry-run       Show what would be done without executing
    -f, --force         Force operation even if submodule exists
    -c, --check         Check environment only, don't execute
    -p, --path PREFIX   Explicitly set path prefix
    -t, --fork-to REPO  Explicitly set fork destination
    -w, --wait          Wait for fork to propagate before adding submodule
    -s, --shallow       Use shallow clone for submodule
    -b, --branch NAME   Specify branch for submodule

SMART DETECTION:
    The script intelligently detects argument types:
    - Arguments with '/' are treated as fork destinations (user/repo)
    - Arguments without '/' are treated as path prefixes
    - Explicit flags (--path, --fork-to) override detection

EXAMPLES:
    # Simple case - fork to your account
    fork-submodule-robust.sh kubernetes/kubernetes

    # With path prefix - auto-detected
    fork-submodule-robust.sh google/go-github google

    # With custom fork destination - auto-detected
    fork-submodule-robust.sh torvalds/linux myuser/linux-fork

    # Both path and fork - position matters
    fork-submodule-robust.sh golang/go google myuser/go-fork

    # Using explicit flags
    fork-submodule-robust.sh golang/go --path google --fork-to myuser/go

REQUIREMENTS:
    - gh CLI tool (GitHub CLI) authenticated
    - git
    - Current directory must be a git repository

EOF
}

# Checks for all required command-line tools and environment conditions.
check_dependencies() {
  local missing=()

  # Check for required commands.
  command -v gh >/dev/null 2>&1 || missing+=("gh (GitHub CLI)")
  command -v git >/dev/null 2>&1 || missing+=("git")
  command -v jq >/dev/null 2>&1 || missing+=("jq")

  if [[ ${#missing[@]} -gt 0 ]]; then
    log_msg ERROR "Missing required tools: ${missing[*]}"
    log_msg ERROR "Install missing tools and try again"
    return 1
  fi

  # Check if the current directory is a git repository.
  if [[ -z "$GIT_DIR_CACHE" ]]; then
    GIT_DIR_CACHE=$(git rev-parse --git-dir 2>/dev/null) || {
      log_msg ERROR "Not in a git repository"
      return 1
    }
  fi

  # Check if the GitHub CLI is authenticated.
  if ! gh auth status >/dev/null 2>&1; then
    log_msg ERROR "GitHub CLI not authenticated. Run 'gh auth login' first"
    return 1
  fi

  return 0
}

# Retrieves the current GitHub user's login, using a cache to avoid repeated API calls.
get_current_github_user() {
  if [[ -n "$CURRENT_USER_CACHE" ]]; then
    echo "$CURRENT_USER_CACHE"
    return 0
  fi

  CURRENT_USER_CACHE=$(gh api user --jq .login 2>/dev/null) || {
    log_msg ERROR "Failed to get current GitHub user"
    return 1
  }
  echo "$CURRENT_USER_CACHE"
}

# Detects whether the current repository uses SSH or HTTPS URLs for its origin remote.
# This helps in adding the submodule with a consistent URL type.
detect_url_preference() {
  if [[ -n "$URL_TYPE_CACHE" ]]; then
    echo "$URL_TYPE_CACHE"
    return 0
  fi

  local origin_url
  origin_url=$(git config --get remote.origin.url 2>/dev/null) || {
    log_msg INFO "No origin remote found, defaulting to SSH"
    URL_TYPE_CACHE="ssh"
    echo "ssh"
    return 0
  }

  case "$origin_url" in
  git@github.com:* | ssh://git@github.com*)
    URL_TYPE_CACHE="ssh"
    echo "ssh"
    ;;
  *)
    URL_TYPE_CACHE="https"
    echo "https"
    ;;
  esac
}

# Formats a repository 'owner/repo' string into a full git URL (SSH or HTTPS).
format_repo_url() {
  local repo="$1"
  local url_type="$2"

  if [[ "$url_type" == "ssh" ]]; then
    echo "git@github.com:${repo}.git"
  else
    echo "https://github.com/${repo}.git"
  fi
}

# Validates that a string matches the 'owner/repo' format.
validate_repo_format() {
  local repo="$1"

  if [[ ! "$repo" =~ ^[a-zA-Z0-9._-]+/[a-zA-Z0-9._-]+$ ]]; then
    log_msg ERROR "Invalid repository format: '$repo'"
    log_msg ERROR "Expected format: 'owner/repo'"
    return 1
  fi
  return 0
}

# Checks if a fork of a repository exists using the 'gh' CLI.
fork_exists() {
  local repo="$1"
  gh repo view "$repo" >/dev/null 2>&1
}

# Checks if a given path is already a git submodule.
is_submodule() {
  local path="$1"
  [[ -d "$path/.git" ]] || git submodule status "$path" >/dev/null 2>&1
}

# Checks if a file or directory exists at the given path.
path_exists() {
  local path="$1"
  [[ -e "$path" ]]
}

# --- Argument Parsing and Logic ---

# Intelligently determines if a string is a repository ('owner/repo') or a path.
detect_argument_type() {
  local arg="$1"

  # If it contains a slash, it's likely a repository.
  if [[ "$arg" == */* ]]; then
    echo "repo"
  else
    echo "path"
  fi
}

# Parses all command-line arguments, handling both flags and positional arguments.
# This function uses smart detection for positional args but gives precedence to explicit flags.
parse_arguments() {
  local positional_args=()

  # First, parse all options (flags).
  while [[ $# -gt 0 ]]; do
    case $1 in
    -h | --help)
      show_usage
      exit 0
      ;;
    -v | --verbose)
      VERBOSE=true
      shift
      ;;
    -n | --dry-run)
      DRY_RUN=true
      shift
      ;;
    -f | --force)
      FORCE=true
      shift
      ;;
    -c | --check)
      CHECK_ONLY=true
      shift
      ;;
    -w | --wait)
      WAIT_FOR_FORK=true
      shift
      ;;
    -s | --shallow)
      SHALLOW_CLONE=true
      shift
      ;;
    -p | --path)
      if [[ $# -lt 2 ]]; then log_msg ERROR "Option --path requires an argument"; exit 1; fi
      PATH_PREFIX="$2"
      shift 2
      ;;
    -t | --fork-to)
      if [[ $# -lt 2 ]]; then log_msg ERROR "Option --fork-to requires an argument"; exit 1; fi
      FORK_TO="$2"
      shift 2
      ;;
    -b | --branch)
      if [[ $# -lt 2 ]]; then log_msg ERROR "Option --branch requires an argument"; exit 1; fi
      BRANCH="$2"
      shift 2
      ;;
    -*)
      log_msg ERROR "Unknown option: $1"
      show_usage
      exit 1
      ;;
    *)
      # Collect all non-option arguments as positional arguments.
      positional_args+=("$1")
      shift
      ;;
    esac
  done

  # Second, process the collected positional arguments.
  if [[ ${#positional_args[@]} -lt 1 ]]; then
    log_msg ERROR "Missing required argument: ORIGINAL_REPO"
    show_usage
    exit 1
  fi

  ORIGINAL_REPO="${positional_args[0]}"
  validate_repo_format "$ORIGINAL_REPO" || exit 1

  # Use smart detection to assign the remaining positional arguments.
  # This logic handles cases with 1, 2, or 3 positional args.
  if [[ ${#positional_args[@]} -eq 2 ]]; then
    local arg_type
    arg_type=$(detect_argument_type "${positional_args[1]}")
    if [[ "$arg_type" == "repo" ]]; then
      [[ -z "$FORK_TO" ]] && FORK_TO="${positional_args[1]}"
    else
      [[ -z "$PATH_PREFIX" ]] && PATH_PREFIX="${positional_args[1]}"
    fi
  elif [[ ${#positional_args[@]} -eq 3 ]]; then
    local arg1_type arg2_type
    arg1_type=$(detect_argument_type "${positional_args[1]}")
    arg2_type=$(detect_argument_type "${positional_args[2]}")
    if [[ "$arg1_type" == "repo" && "$arg2_type" == "path" ]]; then
      [[ -z "$FORK_TO" ]] && FORK_TO="${positional_args[1]}"
      [[ -z "$PATH_PREFIX" ]] && PATH_PREFIX="${positional_args[2]}"
    else # Default to path first, then fork destination.
      [[ -z "$PATH_PREFIX" ]] && PATH_PREFIX="${positional_args[1]}"
      [[ -z "$FORK_TO" ]] && FORK_TO="${positional_args[2]}"
    fi
  elif [[ ${#positional_args[@]} -gt 3 ]]; then
    log_msg ERROR "Too many positional arguments"
    show_usage
    exit 1
  fi

  # Set default for the fork destination if not provided.
  if [[ -z "$FORK_TO" ]]; then
    local current_user repo_name
    current_user=$(get_current_github_user) || exit 1
    repo_name="${ORIGINAL_REPO##*/}"
    NEW_REPO="${current_user}/${repo_name}"
  else
    NEW_REPO="$FORK_TO"
    validate_repo_format "$NEW_REPO" || exit 1
  fi

  # Determine the final submodule path based on prefix and repo name.
  local repo_name="${ORIGINAL_REPO##*/}"
  if [[ -n "$PATH_PREFIX" ]]; then
    # Strip any trailing slashes from the prefix.
    PATH_PREFIX="${PATH_PREFIX%/}"
    SUBMODULE_PATH="${PATH_PREFIX}/${repo_name}"
  else
    SUBMODULE_PATH="${repo_name}"
  fi

  log_msg DEBUG "ORIGINAL_REPO: $ORIGINAL_REPO"
  log_msg DEBUG "NEW_REPO: $NEW_REPO"
  log_msg DEBUG "SUBMODULE_PATH: $SUBMODULE_PATH"
}

# --- Core Logic ---

# Waits for a newly created fork to become available via the API.
# GitHub's forking process is asynchronous.
wait_for_fork() {
  local repo="$1"
  local max_attempts=30
  local attempt=0
  log_msg INFO "Waiting for fork to become available..."

  while [[ $attempt -lt $max_attempts ]]; do
    if fork_exists "$repo"; then
      log_msg SUCCESS "Fork is available"
      return 0
    fi
    sleep 2
    ((attempt++))
    log_msg INFO "Waiting... (${attempt}/${max_attempts})"
  done

  log_msg ERROR "Fork did not become available after ${max_attempts} attempts"
  return 1
}

# The main function that orchestrates the forking and submodule addition.
fork_and_add_submodule() {
  local original_repo="$1"
  local new_repo="$2"
  local submodule_path="$3"

  # Determine the preferred URL type (SSH or HTTPS).
  local url_type
  url_type=$(detect_url_preference)

  # Format the repository URLs.
  local original_url fork_url
  original_url=$(format_repo_url "$original_repo" "$url_type")
  fork_url=$(format_repo_url "$new_repo" "$url_type")

  log_msg INFO "Configuration:"
  log_msg INFO "  Original: $original_repo"
  log_msg INFO "  Fork to: $new_repo"
  log_msg INFO "  Path: $submodule_path"
  log_msg INFO "  URL type: $url_type"

  # If in dry-run mode, print the commands that would be run and exit.
  if [[ "$DRY_RUN" == true ]]; then
    cat <<EOF
DRY RUN - Would execute:
  1. gh repo fork '$original_repo' --clone=false
EOF
    [[ "$WAIT_FOR_FORK" == true ]] && echo "  2. Wait for fork to propagate"
    local cmd="git submodule add --name '$submodule_path'"
    [[ "$SHALLOW_CLONE" == true ]] && cmd+=" --depth 1"
    [[ -n "$BRANCH" ]] && cmd+=" -b '$BRANCH'"
    cmd+=" '$fork_url' '$submodule_path'"
    echo "  3. $cmd"
    echo "  4. cd '$submodule_path' && git remote add upstream '$original_url'"
    echo "  5. git fetch --all"
    return 0
  fi

  # Step 1: Create the fork if it doesn't already exist.
  OPERATION_IN_PROGRESS="Checking/creating fork"
  if ! fork_exists "$new_repo"; then
    log_msg INFO "Creating fork: $original_repo -> $new_repo"
    gh repo fork "$original_repo" --clone=false || {
      log_msg ERROR "Failed to create fork"
      return 1
    }
    FORK_CREATED=true
    if [[ "$WAIT_FOR_FORK" == true ]]; then
      wait_for_fork "$new_repo" || return 1
    fi
  else
    log_msg INFO "Fork already exists: $new_repo"
  fi

  # Step 2: Check for an existing submodule or file at the target path.
  OPERATION_IN_PROGRESS="Checking submodule path"
  if path_exists "$submodule_path"; then
    if is_submodule "$submodule_path"; then
      if [[ "$FORCE" != true ]]; then
        log_msg ERROR "Submodule already exists at '$submodule_path'. Use --force to overwrite."
        return 1
      fi
      log_msg WARN "Removing existing submodule at '$submodule_path' due to --force."
      git submodule deinit -f "$submodule_path" || true
      git rm -f "$submodule_path" || true
    else
      log_msg ERROR "Path '$submodule_path' exists but is not a submodule. Please remove it first."
      return 1
    fi
  fi

  # Create parent directories for the submodule if they don't exist.
  local parent_dir="${submodule_path%/*}"
  if [[ "$parent_dir" != "$submodule_path" && ! -d "$parent_dir" ]]; then
    log_msg INFO "Creating parent directory: $parent_dir"
    mkdir -p "$parent_dir"
  fi

  # Step 3: Add the fork as a submodule.
  OPERATION_IN_PROGRESS="Adding submodule"
  SUBMODULE_PATH_CREATED="$submodule_path"
  local submodule_name="${submodule_path//\//-}" # Use a clean name for the submodule config.
  local add_cmd="git submodule add --name '$submodule_name'"
  [[ "$SHALLOW_CLONE" == true ]] && add_cmd+=" --depth 1"
  [[ -n "$BRANCH" ]] && add_cmd+=" -b '$BRANCH'"
  add_cmd+=" '$fork_url' '$submodule_path'"
  log_msg INFO "Adding submodule: $fork_url -> $submodule_path"
  eval "$add_cmd" || {
    log_msg ERROR "Failed to add submodule"
    return 1
  }
  SUBMODULE_ADDED=true

  # Step 4: Configure the 'upstream' remote in the new submodule.
  OPERATION_IN_PROGRESS="Configuring upstream remote"
  log_msg INFO "Configuring upstream remote for $submodule_path"
  (
    cd "$submodule_path" || exit 1
    git remote add upstream "$original_url" || {
      log_msg WARN "Upstream remote may already exist. Skipping."
    }
    git fetch --all || {
      log_msg WARN "Failed to fetch all remotes in submodule."
    }
  ) || {
    log_msg ERROR "Failed to configure upstream remote."
    return 1
  }

  OPERATION_IN_PROGRESS=""
  log_msg SUCCESS "Successfully forked and added submodule!"
  log_msg SUCCESS "  Fork: $new_repo"
  log_msg SUCCESS "  Path: $submodule_path"
  log_msg SUCCESS "  Upstream: $original_repo"
  return 0
}

# --- Main Entry Point ---

# The main function that controls the script's execution flow.
main() {
  parse_arguments "$@"

  if [[ "$CHECK_ONLY" == true ]]; then
    log_msg INFO "Running in check mode only"
    check_dependencies || exit 1
    log_msg SUCCESS "Environment check passed"
    exit 0
  fi

  check_dependencies || exit 1
  fork_and_add_submodule "$ORIGINAL_REPO" "$NEW_REPO" "$SUBMODULE_PATH"
}

# Execute the main function if the script is run directly.
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi

#!/bin/bash
#
# Automated Multi-Branch Rebase Script
#
# Description:
#   This script automates a complex, multi-stage rebase process for a specific
#   set of branches. It is designed for a workflow where AI-generated feature
#   branches (`*-xdrip4ios`) are built upon corresponding initialization
#   branches (`*-init`), which themselves are based on `main`.
#
#   The script performs the following phases:
#   1.  Rebases all `*-init` branches onto the latest `main` branch.
#   2.  Rebases each `*-xdrip4ios` branch onto its corresponding updated `*-init` branch.
#   3.  Force-pushes all rebased branches to the `origin` remote using `--force-with-lease`
#       for safety.
#
# Note:
#   This script contains hardcoded branch names and is tailored for a very
#   specific project structure. It should be reviewed and likely modified
#   before being used in a different context.
#
# Dependencies:
#   - git: Must be run within a git repository.
#
# Exit on any error to ensure the script stops if a step fails.
set -e

# --- Main Execution ---

echo "Starting comprehensive branch rebase operation..."
echo "================================================"

# Store the current branch name to return to it at the end of the script.
CURRENT_BRANCH=$(git branch --show-current)
echo "Current branch: $CURRENT_BRANCH"
echo ""

# --- Phase 1: Rebase 'init' Branches ---
echo "Phase 1: Rebasing init branches onto main"
echo "------------------------------------------"

# Define the set of initialization branches. These are the base branches for features.
INIT_BRANCHES=("chatgpt-init" "claude-init" "gemini-init" "perplexity-init")

for branch in "${INIT_BRANCHES[@]}"; do
    echo "Processing $branch..."
    git switch "$branch"      # Switch to the init branch.
    git rebase main           # Rebase it on top of the latest main.
    echo "✓ $branch rebased successfully"
    echo ""
done

# --- Phase 2: Rebase 'xdrip4ios' Feature Branches ---
echo "Phase 2: Rebasing xdrip4ios branches onto their init branches"
echo "-------------------------------------------------------------"

# Define the feature branches and their corresponding base branches.
# These parallel arrays map each feature branch to its respective init branch.
XDRIP_BRANCHES=("chatgpt-xdrip4ios" "claude-xdrip4ios" "gemini-xdrip4ios" "perplexity-xdrip4ios")
INIT_TARGETS=("chatgpt-init" "claude-init" "gemini-init" "perplexity-init")

for i in "${!XDRIP_BRANCHES[@]}"; do
    xdrip_branch="${XDRIP_BRANCHES[$i]}"
    init_branch="${INIT_TARGETS[$i]}"
    echo "Processing $xdrip_branch (rebasing onto $init_branch)..."
    git switch "$xdrip_branch"  # Switch to the feature branch.
    git rebase "$init_branch"   # Rebase it onto its corresponding (and now updated) init branch.
    echo "✓ $xdrip_branch rebased successfully"
    echo ""
done

# --- Phase 3: Push All Rebased Branches ---
echo "Phase 3: Pushing all rebased branches to remote"
echo "-----------------------------------------------"

# Combine all rebased branches into a single list for pushing.
ALL_BRANCHES=("${INIT_BRANCHES[@]}" "${XDRIP_BRANCHES[@]}")

for branch in "${ALL_BRANCHES[@]}"; do
    echo "Pushing $branch..."
    # Use --force-with-lease for a safer force push. It prevents overwriting remote
    # changes if the remote branch has been updated by someone else.
    git push --force-with-lease origin "$branch"
    echo "✓ $branch pushed successfully"
done

echo ""
echo "================================================"
echo "All branches successfully rebased and pushed!"
echo "================================================"

# --- Finalization ---

# Return to the branch the user was on before the script started.
echo ""
echo "Returning to original branch: $CURRENT_BRANCH"
git switch "$CURRENT_BRANCH"

# Display a summary of the operations performed.
echo ""
echo "Summary:"
echo "--------"
echo "✓ 4 init branches rebased onto main"
echo "✓ 4 xdrip4ios branches rebased onto their init branches"
echo "✓ All 8 branches pushed to remote"
echo ""
echo "Next steps:"
echo "1. analyse xdrip4ios branch implementations"
echo "2. Create comparative documentation"
echo "3. Build hybrid tool combining best approaches"
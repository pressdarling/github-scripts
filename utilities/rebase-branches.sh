#!/bin/bash
# Script to rebase all init and xdrip4ios branches with the latest documentation

set -e  # Exit on error

echo "Starting comprehensive branch rebase operation..."
echo "================================================"

# Store current branch to return to it later
CURRENT_BRANCH=$(git branch --show-current)
echo "Current branch: $CURRENT_BRANCH"
echo ""

# Phase 1: Rebase all init branches onto main
echo "Phase 1: Rebasing init branches onto main"
echo "------------------------------------------"

INIT_BRANCHES=("chatgpt-init" "claude-init" "gemini-init" "perplexity-init")

for branch in "${INIT_BRANCHES[@]}"; do
    echo "Processing $branch..."
    git switch "$branch"
    git rebase main
    echo "✓ $branch rebased successfully"
    echo ""
done

# Phase 2: Rebase all xdrip4ios branches onto their respective init branches
echo "Phase 2: Rebasing xdrip4ios branches onto their init branches"
echo "-------------------------------------------------------------"

# Using parallel arrays instead of associative array for compatibility
XDRIP_BRANCHES=("chatgpt-xdrip4ios" "claude-xdrip4ios" "gemini-xdrip4ios" "perplexity-xdrip4ios")
INIT_TARGETS=("chatgpt-init" "claude-init" "gemini-init" "perplexity-init")

for i in "${!XDRIP_BRANCHES[@]}"; do
    xdrip_branch="${XDRIP_BRANCHES[$i]}"
    init_branch="${INIT_TARGETS[$i]}"
    echo "Processing $xdrip_branch (rebasing onto $init_branch)..."
    git switch "$xdrip_branch"
    git rebase "$init_branch"
    echo "✓ $xdrip_branch rebased successfully"
    echo ""
done

# Phase 3: Push all branches with force-with-lease
echo "Phase 3: Pushing all rebased branches to remote"
echo "-----------------------------------------------"

ALL_BRANCHES=("${INIT_BRANCHES[@]}" "${XDRIP_BRANCHES[@]}")

for branch in "${ALL_BRANCHES[@]}"; do
    echo "Pushing $branch..."
    git push --force-with-lease origin "$branch"
    echo "✓ $branch pushed successfully"
done

echo ""
echo "================================================"
echo "All branches successfully rebased and pushed!"
echo "================================================"

# Return to original branch
echo ""
echo "Returning to original branch: $CURRENT_BRANCH"
git switch "$CURRENT_BRANCH"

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
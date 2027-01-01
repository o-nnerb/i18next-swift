#!/usr/bin/env bash
# Copyright (c) 2026 Brenno Giovanini de Moura
# SPDX-License-Identifier: MIT
#
# Opens or updates the pull request with the regenerated data found in the working tree. Used by
# .github/workflows/update-data.yaml.
#
#   Scripts/open-update-pr.sh <branch> <title> <body>
#
# The commit is made through the GraphQL API, which is how GitHub signs it: every branch of the repository
# requires signed commits. Needs GH_TOKEN and GITHUB_REPOSITORY.

set -euo pipefail

branch=$1 title=$2 body=$3
work=$(mktemp -d)

git ls-files --modified --others --exclude-standard -- Sources Tests | sort -u > "$work/files"
if [ ! -s "$work/files" ]; then
    echo "Nothing changed."
    exit 0
fi

pulls() { gh pr list --head "$branch" --state "$1" --json title --jq '.[].title'; }

# A pull request closed without merging is a refusal of that update: don't open it again.
if pulls closed | grep -qxF "$title" && ! pulls merged | grep -qxF "$title"; then
    echo "'$title' was closed without merging."
    exit 0
fi

open=$(pulls open)
head=$(git rev-parse HEAD)
if git ls-remote --exit-code --heads origin "$branch" > /dev/null; then
    if [ -n "$open" ]; then
        git fetch --depth=1 origin "$branch"
        if xargs git diff --quiet FETCH_HEAD -- < "$work/files"; then
            echo "The open pull request is up to date."
            exit 0
        fi
        head=$(git rev-parse FETCH_HEAD)
    else
        # Left over from a merged or closed pull request.
        gh api -X DELETE "repos/$GITHUB_REPOSITORY/git/refs/heads/$branch"
    fi
fi
if [ -z "$open" ]; then
    gh api "repos/$GITHUB_REPOSITORY/git/refs" -f ref="refs/heads/$branch" -f sha="$head" > /dev/null
fi

while IFS= read -r file; do
    base64 < "$file" | tr -d '\n' > "$work/content"
    jq -n --arg path "$file" --rawfile contents "$work/content" '{path: $path, contents: $contents}'
done < "$work/files" | jq -s . > "$work/additions"

jq -n --arg repository "$GITHUB_REPOSITORY" --arg branch "$branch" --arg title "$title" --arg head "$head" \
    --slurpfile additions "$work/additions" '{
        query: "mutation($input: CreateCommitOnBranchInput!) { createCommitOnBranch(input: $input) { commit { oid } } }",
        variables: {input: {
            branch: {repositoryNameWithOwner: $repository, branchName: $branch},
            message: {headline: $title},
            expectedHeadOid: $head,
            fileChanges: {additions: $additions[0]}
        }}
    }' > "$work/payload"
gh api graphql --input "$work/payload"

if [ -z "$open" ]; then
    gh pr create --head "$branch" --base main --title "$title" --body "$body"
else
    gh pr edit "$branch" --title "$title" --body "$body"
fi

# Pull requests opened with GITHUB_TOKEN don't trigger workflows; a dispatch does.
gh workflow run swift-ci.yaml --ref "$branch"

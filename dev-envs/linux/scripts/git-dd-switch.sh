#!/bin/bash -l
IFS=$'\n\t'
set -euxo pipefail

branch="$1"

if git ls-remote --exit-code --heads origin "refs/heads/${branch}" > /dev/null; then
    git remote set-branches --add origin "${branch}"
    git fetch --depth 1 origin "${branch}"
    git switch "${branch}"
else
    status=$?
    if [[ "${status}" -ne 2 ]]; then
        exit "${status}"
    fi
    git switch -c "${branch}"
fi

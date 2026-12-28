#!/bin/bash
set -euo pipefail

export GIT_TERMINAL_PROMPT=0
export LC_ALL=C

checkout="$(git rev-parse --show-toplevel)"
cd "$checkout"
keybase_remote="$(git config --local --get agentmd.keybaseRemote)"
git_dir="$(git rev-parse --path-format=absolute --git-common-dir)"
state="$git_dir/keybase-sync"
mirror="$state/mirror.git"
lock="$state/lock"

mkdir -p "$state"
if ! mkdir "$lock"; then
    printf 'Keybase sync could not acquire its lock: %s\n' "$lock" >&2
    exit 1
fi
trap 'rm -rf -- "$lock"' EXIT

git fetch --quiet --no-tags --prune origin \
    'refs/heads/main:refs/agent-md-sync/heads/main' \
    'refs/tags/*:refs/agent-md-sync/tags/*'
git for-each-ref --format='%(objectname) %(refname)' refs/agent-md-sync/ > "$lock/source-refs"

if [[ ! -d "$mirror/objects" ]]; then
    git init --quiet --bare --object-format=sha1 --initial-branch=main "$mirror"
fi

if ! cmp -s "$lock/source-refs" "$state/converted-refs"; then
    git for-each-ref --format='%(refname)' refs/agent-md-sync/ |
        git fast-export --stdin --use-done-feature --reencode=no --signed-tags=strip --signed-commits=strip \
            --refspec=refs/agent-md-sync/heads/main:refs/heads/main \
            '--refspec=refs/agent-md-sync/tags/*:refs/tags/*' |
        git --git-dir="$mirror" fast-import --quiet --done
    mv "$lock/source-refs" "$state/converted-refs"
fi

git --git-dir="$mirror" for-each-ref --format='%(objectname)%09%(refname)' refs/heads/main refs/tags |
    sort > "$lock/expected"

read_keybase_refs() {
    git --git-dir="$mirror" ls-remote --refs "$keybase_remote" refs/heads/main 'refs/tags/*' |
        sort > "$lock/actual"
}

read_keybase_refs
if ! cmp -s "$lock/expected" "$lock/actual"; then
    git --git-dir="$mirror" push "$keybase_remote" refs/heads/main:refs/heads/main 'refs/tags/*:refs/tags/*'
    read_keybase_refs
    diff -u "$lock/expected" "$lock/actual"
fi
printf 'Keybase main and release tags match the GitHub mirror.\n'

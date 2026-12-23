#!/usr/bin/env bash
# Writes addons.lock: the release tag of each addon in .gitignore's /addons/ lines.
#
# A server (gs-server-deploy) installs the tags in ITS addons.lock, and a pack records the
# API level of the addons it was built against. Built against the newest main, a pack asked
# for levels that the tags a server installs did not have yet ("needs GameSpice Net API level 12
# or newer; this server has level 11"). resolve-deps.sh reads this file and clones the same
# tags, so the template and the server agree by construction.
#
#   tools/sync-lock.sh [path/to/gs-server-deploy]    take the server's tag, else the newest release tag
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
DEPLOY="${1:-../gs-server-deploy}"
SERVER_LOCK="$DEPLOY/addons.lock"

{
    printf '# The addon release tags this game is built and checked against; written by tools/sync-lock.sh.\n'
    printf '# Same tags as gs-server-deploy'"'"'s addons.lock, so a pack and the server that mounts it agree.\n'
    grep -oE '^/addons/[a-z0-9_]+$' .gitignore | sed 's|^/addons/||' | sort -u | while read -r a; do
        repo="${a//_/-}"
        remote="gamespice-platform/${repo#gs-}"
        # The names resolve-deps.sh in gs-ci expects for what lives under zees-games.
        case "$a" in
            zee_weapons) repo=zee-gs-weapons; remote=zees-games/$repo ;;
            gs_radio|gs_trail) remote=zees-games/$repo ;;
        esac
        ref=""
        [ -f "$SERVER_LOCK" ] && ref="$(awk -v r="$repo" '$1 == r { print $2; exit }' "$SERVER_LOCK")"
        [ -n "$ref" ] || ref="$(git ls-remote --tags --refs "https://github.com/$remote" 2>/dev/null \
            | sed 's|.*refs/tags/||' | sort -V | tail -1)"
        [ -n "$ref" ] || { echo "no release tag for $repo yet: locked to main, cut one" >&2; ref=main; }
        printf '%s\t%s\n' "$repo" "$ref"
    done
} > addons.lock.new && mv addons.lock.new addons.lock
cat addons.lock

#!/usr/bin/env bash
# The version the checked-out commit would be released as, and why. release.yml reads it; the rule is the README's
# "Versions". Prints KEY=value lines:
#   last=       the newest release tag (v<major>.<minor>.<patch>) in HEAD's history, empty before the first release
#   last_dawn=  the Dawn release that tag wraps
#   api=        first (no release yet), same or changed
#   version=    the first version; the next patch when the public API is the same as in the last release; the next minor
#               when it changed. While the major is 0, a minor may also remove or change members, as Dawn does.
# With --api-diff, prints instead the public members added (+) and removed (-) since the last release, one a line.
#
# The public API is the same when nothing in the binding's folder differs from the last release but the generator's
# *.g.cs output: that leaves Generated/PublicApi.g.txt, which has every generated public member on a line, and the
# hand-written sources, where any change counts (a comment too: the rule can't tell, and a minor too many costs nothing).
set -euo pipefail
cd "$(dirname "$0")/.."

# Paradise.WebGPU's versions go on from Olve.WebGPU 0.2.2, the fork point; its packages had other ids and another namespace
FIRST_VERSION=0.3.0
FORK_POINT=a436a516291f6f8ab4ca9356f42e3dd31981ae68
FORK_POINT_API=src/Olve.WebGPU/Generated/PublicApi.g.txt
BINDING=src/Paradise.WebGPU
API="$BINDING/Generated/PublicApi.g.txt"

# Prereleases (v1.2.3-beta.1) are never the base
last="$(git tag -l 'v*' --merged HEAD | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1 || true)"

if [[ "${1:-}" == --api-diff ]]; then
    base="$FORK_POINT:$FORK_POINT_API"
    [[ -z "$last" ]] || base="$last:$API"
    # Whole members only: no hunk headers, no context
    git diff --no-color --unified=0 "$base" "HEAD:$API" | grep -E '^[+-][^+-]' || true
    exit 0
fi

if [[ -z "$last" ]]; then
    printf 'last=\nlast_dawn=\napi=first\nversion=%s\n' "$FIRST_VERSION"
    exit 0
fi

last_dawn="$(git show "$last:dawn/version.env" | sed -nE 's/^DAWN_TAG=(.*)$/\1/p')"
IFS=. read -r major minor patch <<< "${last#v}"
if git diff --quiet "$last" HEAD -- "$BINDING" ":(exclude)$BINDING/Generated/*.g.cs"; then
    api=same
    version="$major.$minor.$((patch + 1))"
else
    api=changed
    version="$major.$((minor + 1)).0"
fi
printf 'last=%s\nlast_dawn=%s\napi=%s\nversion=%s\n' "$last" "$last_dawn" "$api" "$version"

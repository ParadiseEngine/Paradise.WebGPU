#!/usr/bin/env bash
# The version the checked-out commit would be released as: Dawn's own. release.yml reads it; the rule is the README's
# "Versions". Prints KEY=value lines:
#   tag=        the Git tag of the release: the Dawn release's own tag (v20261225.195847) the first time a commit that
#               wraps it is released, and v20261225.195847.1, .2, ... for each further release of the same Dawn release
#   version=    the packages' version: the same numbers in three parts (20261225.195847.0, then .1, .2, ...). NuGet shows
#               three parts and no leading zeros, so Dawn's v20261207.011936 is the version 20261207.11936.0.
#   last=       the newest release tag in HEAD's history, empty before the first release
#   last_dawn=  the Dawn release that tag wraps
#   api=        first (no release yet), or whether the public API is the same as in the last release or changed. It no
#               longer decides the version: the release notes say it.
# With --api-diff, prints instead the public members added (+) and removed (-) since the last release, one a line.
#
# The public API is the same when nothing in the binding's folder differs from the last release but the generator's
# *.g.cs output: that leaves Generated/PublicApi.g.txt, which has every generated public member on a line, and the
# hand-written sources, where any change counts.
set -euo pipefail
cd "$(dirname "$0")/.."

# Before the first release, the API is compared with Olve.WebGPU 0.2.2, the fork point
FORK_POINT=a436a516291f6f8ab4ca9356f42e3dd31981ae68
FORK_POINT_API=src/Olve.WebGPU/Generated/PublicApi.g.txt
BINDING=src/Paradise.WebGPU
API="$BINDING/Generated/PublicApi.g.txt"
RELEASE_TAG='^v[0-9]{8}\.[0-9]{6}(\.[0-9]+)?$'

last="$(git tag -l 'v*' --merged HEAD | grep -E "$RELEASE_TAG" | sort -V | tail -1 || true)"

if [[ "${1:-}" == --api-diff ]]; then
    base="$FORK_POINT:$FORK_POINT_API"
    [[ -z "$last" ]] || base="$last:$API"
    # Whole members only: no hunk headers, no context
    git diff --no-color --unified=0 "$base" "HEAD:$API" | grep -E '^[+-][^+-]' || true
    exit 0
fi

# The pin, as committed: v<yyyymmdd>.<hhmmss>
dawn="$(git show HEAD:dawn/version.env | tr -d '\r' | sed -nE 's/^DAWN_TAG=(.*)$/\1/p')"
[[ "$dawn" =~ ^v([0-9]{8})\.([0-9]{6})$ ]] || { echo "dawn/version.env's DAWN_TAG, '$dawn', isn't v<yyyymmdd>.<hhmmss>" >&2; exit 1; }
date="${BASH_REMATCH[1]}"
time="${BASH_REMATCH[2]}"
# How many releases wrap this Dawn release already, on any branch: the next is one more
n=0
while read -r released; do
    [[ -n "$released" ]] || continue
    if [[ "$released" == "$dawn" ]]; then k=0; else k="${released##*.}"; fi
    (( k + 1 > n )) && n=$((k + 1))
done < <(git tag -l "$dawn" "$dawn.*" | grep -E "$RELEASE_TAG" || true)
if (( n == 0 )); then tag="$dawn"; else tag="$dawn.$n"; fi
# 10#: the time as a number, 011936 is not octal
version="$date.$((10#$time)).$n"

if [[ -z "$last" ]]; then
    last_dawn=
    api=first
else
    last_dawn="$(git show "$last:dawn/version.env" | tr -d '\r' | sed -nE 's/^DAWN_TAG=(.*)$/\1/p')"
    if git diff --quiet "$last" HEAD -- "$BINDING" ":(exclude)$BINDING/Generated/*.g.cs"; then api=same; else api=changed; fi
fi
printf 'tag=%s\nversion=%s\nlast=%s\nlast_dawn=%s\napi=%s\n' "$tag" "$version" "$last" "$last_dawn" "$api"

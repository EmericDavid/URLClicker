#!/bin/sh
# Packages URL Clicker for a Release: the only place that knows the Release rules.
# A Release is tagged with the WoW version the toc's ## Interface: line targets, never
# with the Addon Version, so the tag always matches the interface the zip declares.
#
# Usage: sh scripts/package.sh [addon-dir]
#   addon-dir defaults to the repository root. Reads addon-dir/URLClicker.toc, prints
#   the Release tag on stdout (Interface 120107 -> 12.1.7) and writes
#   addon-dir/URLClicker.zip. Exits non-zero, leaving no zip behind, when the toc's
#   ## Interface: line cannot be read.
# Locally, without zip installed: docker compose run --rm --build package

set -eu

fail() {
    echo "package.sh: $*" >&2
    exit 1
}

addon_dir=${1:-$(dirname "$0")/..}
toc="$addon_dir/URLClicker.toc"

zip="$addon_dir/URLClicker.zip"

[ -f "$toc" ] || fail "cannot read $toc"
# A zip from an earlier run must not outlive a failed one and pass for its result.
rm -f "$zip"

bom=$(printf '\357\273\277')
interface_lines=$(sed "1s/^$bom//" "$toc" | tr -d '\r' | grep '^## Interface:' || true)
case $interface_lines in
    "") fail "$toc has no ## Interface: line" ;;
    *"
"*) fail "$toc has more than one ## Interface: line; a Release targets a single interface" ;;
esac

interface=$(printf '%s\n' "$interface_lines" | sed 's/^## Interface:[[:space:]]*//; s/[[:space:]]*$//')
case $interface in
    00*) fail "cannot read a Release tag from '$interface_lines' in $toc: major version 00 is not a WoW release" ;;
    [0-9][0-9][0-9][0-9][0-9][0-9]) ;;
    *) fail "cannot read a Release tag from '$interface_lines' in $toc: expected one six-digit number such as 120107" ;;
esac

# 120107 -> 12.1.7: two digits each for major, minor and patch, leading zeros dropped.
major=${interface%????}
rest=${interface#??}
minor=${rest%??}
patch=${interface#????}
tag="$((1$major - 100)).$((1$minor - 100)).$((1$patch - 100))"

# The zip CurseForge expects: one URLClicker/ folder holding exactly the files players need.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/URLClicker"
for file in README.md URLClicker.lua URLClicker.toc; do
    [ -f "$addon_dir/$file" ] || fail "cannot find $addon_dir/$file to package"
    cp "$addon_dir/$file" "$stage/URLClicker/"
done
(cd "$stage" && zip -q -X -r URLClicker.zip URLClicker)
# Built aside then moved over, because zip adds to an existing archive instead of replacing it.
mv -f "$stage/URLClicker.zip" "$zip"

echo "$tag"

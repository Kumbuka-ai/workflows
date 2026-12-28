#!/usr/bin/env bash
# Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
# All rights reserved. Copying, reproduction, distribution or any other
# use of this file, in whole or in part, without the prior written
# permission of the copyright holder is prohibited.

# The release gate of the changelog (docs/changelog.md): the section of the
# tagged version, taken out of CHANGELOG.md for the GitHub release.
#
#   release-section.sh <tag> <changelog file> <notes file>
#
# The section is the one heading `## X.Y.Z` or `## X.Y.Z (YYYY-MM-DD)` (a `v`
# before the version is read too) and everything up to the next `## ` heading.
# Red, naming why, when the file is missing, when it has no such heading or two,
# when the section has no content, or when it still carries the draft marker an
# earlier version of the generator put on a public section (a draft never meant
# to be published as it stood). The public section the generator writes now is
# the dated table, which passes as it is.
# With CHANGELOG_PUBLIC=true (a public repository) it is red as well when the
# section names an internal address (worklist:// or dispatch://).
# Green, the section's content without its heading is written to <notes file>.
#
# Exit 0: the section is there and written. Exit 1: red. Exit 2: called wrongly.
set -uo pipefail
export LC_ALL=C

DRAFT_MARKER="changelog-draft"

if [ "$#" -ne 3 ]; then
  echo "usage: release-section.sh <tag> <changelog file> <notes file>" >&2
  exit 2
fi
tag="$1" file="$2" out="$3"

red() {
  echo "::error title=changelog::$1"
  echo "changelog RED: $1" >&2
  exit 1
}

version="${tag#refs/tags/}"
version="${version#v}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || red "the tag '$tag' is not vX.Y.Z; no section can be named for it"
[ -f "$file" ] || red "$file does not exist; the release of $tag needs its section '## $version'"

head_re="^## v?${version//./\\.}( \\([0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\\))?[[:space:]]*$"
count="$(grep -cE "$head_re" "$file" || true)"
[ "$count" -ge 1 ] || red "$file has no section for $version (a heading '## $version' or '## $version (YYYY-MM-DD)'); generate it before the tag"
[ "$count" -eq 1 ] || red "$file has $count sections for $version; exactly one belongs to a release"

HEAD_RE="$head_re" awk '
  $0 ~ ENVIRON["HEAD_RE"] { on = 1; next }
  on && /^## / { exit }
  on { print }' "$file" > "$out.tmp"
# Without the blank lines around it.
awk 'NF { for (; pending > 0; pending--) print ""; print; started = 1; next } started { pending++ }' "$out.tmp" > "$out"
rm -f "$out.tmp"

grep -q '[^[:space:]]' "$out" || red "the section for $version in $file is empty"
if grep -q "$DRAFT_MARKER" "$out"; then
  red "the section for $version in $file is still a generated draft ($DRAFT_MARKER): generate it again or remove the marker"
fi
if [ "${CHANGELOG_PUBLIC:-false}" = true ] && grep -nE '(worklist|dispatch)://' "$out" >&2; then
  red "the section for $version in $file names an internal address (above); a public release carries none"
fi
echo "changelog GREEN: the section for $version in $file, $(wc -l < "$out") lines, written to $out"

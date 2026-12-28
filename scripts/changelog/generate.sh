#!/usr/bin/env bash
# Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
# All rights reserved. Copying, reproduction, distribution or any other
# use of this file, in whole or in part, without the prior written
# permission of the copyright holder is prohibited.

# The changelog generator (docs/changelog.md): the CHANGELOG.md section of one
# repository for one target version, from git alone.
#
#   generate.sh --repository <owner/repo> --version <X.Y.Z> --kind internal|public
#               [--dir <checkout>] [--ref <ref>] [--pins-ref <ref>] [--since <tag>]
#               [--date <YYYY-MM-DD>] [--write <file>]
#
# The range is the previous release tag (the highest vX.Y.Z below the target
# version reachable from --ref, or --since) up to --ref (default HEAD), along the
# first parent: one row per squash commit on main.
#
# internal  `## X.Y.Z (date)` and one table Item | Repository | Pull request |
#           Change | Dispatch. Item and Dispatch come from the trailers of each
#           commit message, the pull request number and the change from its
#           subject. For every community artefact whose pinned version moved
#           between the previous tag and --pins-ref (default --ref), the rows of
#           that community repository from the old pin's tag to the new one's are
#           added (map: ce-pins.json). A commit without trailers has an empty Item.
# public    `## X.Y.Z (date)` and one table Repository | Pull request | Change,
#           the pull request number and the change from the subject of each
#           commit, as internal has them; no trailers, no community rows. It is
#           published as it is generated. It never carries an internal address:
#           a title that does stops the run.
#
# The section goes to stdout. With --write it also goes into that file: before
# the first release section (in a public file below a `## Unreleased` above it),
# or in place of a section of the same version (the table is generated, never
# edited). A public section of the same version is replaced only where its first
# line that is not blank is the head of the generated table; any other is left as
# it is and the run stops. A file that does not exist yet is
# created with the copyright block of its repository (AGPL where the checkout's
# LICENSE is).
#
# Environment: CHANGELOG_GIT_BASE (default https://github.com) is where community
# repositories are cloned from, as <base>/<owner>/<repo>.git; CHANGELOG_SCOPE
# (default kumbuka) the scope of the addresses.
#
# Exit 0: the section was produced. Exit 1: it could not be produced as asked,
# with the reason on stderr. Exit 2: called wrongly.
set -uo pipefail
export LC_ALL=C

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/changelog/lib.sh
. "$HERE/lib.sh"
PINS_MAP="$HERE/ce-pins.json"
GIT_BASE="${CHANGELOG_GIT_BASE:-https://github.com}"
PUBLIC_HEAD="| Repository | Pull request | Change |"

usage() {
  sed -n '/^#   generate.sh/,/^#               \[--date/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}
die() { echo "generate.sh: $*" >&2; exit 1; }
note() { echo "generate.sh: $*" >&2; }

REPOSITORY="" VERSION="" KIND="" DIR="." REF="HEAD" PINS_REF="" SINCE="" DATE="" WRITE=""
while [ "$#" -gt 0 ]; do
  [ "$#" -ge 2 ] || usage
  case "$1" in
    --repository) REPOSITORY="$2" ;;
    --version) VERSION="$2" ;;
    --kind) KIND="$2" ;;
    --dir) DIR="$2" ;;
    --ref) REF="$2" ;;
    --pins-ref) PINS_REF="$2" ;;
    --since) SINCE="$2" ;;
    --date) DATE="$2" ;;
    --write) WRITE="$2" ;;
    *) usage ;;
  esac
  shift 2
done
[ -n "$REPOSITORY" ] && [ -n "$VERSION" ] && [ -n "$KIND" ] || usage
[[ "$REPOSITORY" =~ ^([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)$ ]] || die "--repository '$REPOSITORY' is not <owner>/<repo>"
OWNER="${BASH_REMATCH[1]}"
VERSION="${VERSION#v}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "--version '$VERSION' is not X.Y.Z"
case "$KIND" in internal|public) ;; *) die "--kind '$KIND' is neither internal nor public" ;; esac
[ -n "$DATE" ] || DATE="$(date -u +%F)"
[[ "$DATE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "--date '$DATE' is not YYYY-MM-DD"
cl_scope_valid || die "the scope '$CHANGELOG_SCOPE' is not a scope name"
git -C "$DIR" rev-parse -q --verify "$REF^{commit}" >/dev/null || die "--ref '$REF' is no commit in $DIR"
[ -n "$PINS_REF" ] || PINS_REF="$REF"
git -C "$DIR" rev-parse -q --verify "$PINS_REF^{commit}" >/dev/null || die "--pins-ref '$PINS_REF' is no commit in $DIR"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# --- the range ----------------------------------------------------------------------
# a < b as versions (X.Y.Z, without v)
version_lt() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]; }

previous_tag() { # <git dir> <ref> <target version>: the highest release tag below the target
  local t best="" bestv=""
  while IFS= read -r t; do
    local v="${t#v}"
    version_lt "$v" "$3" || continue
    if [ -z "$best" ] || version_lt "$bestv" "$v"; then best="$t"; bestv="$v"; fi
  done < <(git -C "$1" tag --merged "$2" | grep -E '^v?[0-9]+\.[0-9]+\.[0-9]+$')
  printf '%s' "$best"
}

if [ -n "$SINCE" ]; then
  git -C "$DIR" rev-parse -q --verify "refs/tags/$SINCE^{commit}" >/dev/null || die "--since '$SINCE' is no tag in $DIR"
  PREV="$SINCE"
else
  PREV="$(previous_tag "$DIR" "$REF" "$VERSION")"
fi
if [ -n "$PREV" ]; then
  RANGE="$PREV..$REF"
  note "range $REPOSITORY $RANGE"
else
  RANGE="$REF"
  note "range $REPOSITORY: no release tag below $VERSION reachable from $REF, so the whole history up to $REF"
fi

# --- the rows -------------------------------------------------------------------------
cell() { # a table cell: no line break, the pipe escaped
  local s="${1//$'\n'/ }"
  printf '%s' "${s//|/\\|}"
}

# <git dir> <owner/repo> <rev-list range...>: one row per first-parent commit, as
# items \t repository \t pull request \t change \t dispatch
rows_of() {
  local gd="$1" repo="$2" sha subject body change pr items dispatches
  shift 2
  while IFS= read -r sha; do
    subject="$(git -C "$gd" log -1 --format=%s "$sha")"
    body="$(git -C "$gd" log -1 --format=%b "$sha")"
    pr=""
    if [[ "$subject" =~ ^Merge\ pull\ request\ \#([0-9]+)\ from\  ]]; then
      pr="${BASH_REMATCH[1]}"
      change="$(awk 'NF { print; exit }' <<<"$body")"
      [ -n "$change" ] || change="$subject"
    elif [[ "$subject" =~ ^(.*)\ \(\#([0-9]+)\)$ ]]; then
      change="${BASH_REMATCH[1]}"
      pr="${BASH_REMATCH[2]}"
    else
      change="$subject"
    fi
    items="$(cl_items <<<"$body" | paste -sd, - | sed 's/,/, /g')"
    dispatches="$(cl_dispatches <<<"$body" | paste -sd, - | sed 's/,/, /g')"
    printf '%s\t%s\t%s\t%s\t%s\n' "$items" "$repo" "${pr:+$repo #$pr}" "$(cell "$change")" "$dispatches"
  done < <(git -C "$gd" rev-list --first-parent "$@")
}

rows_of "$DIR" "$REPOSITORY" "$RANGE" > "$WORK/rows"

# --- the moved community pins (internal only) -----------------------------------------
# <ref>: file \t key \t community repository \t value, for every pin of the map at that ref
pins_at() {
  local ref="$1" f k repo v
  while IFS= read -r f; do
    git -C "$DIR" show "$ref:$f" > "$WORK/file" 2>/dev/null || continue
    while IFS=$'\t' read -r k repo; do
      v="$(sed -n "s|.*<${k//./\\.}>[[:space:]]*\([^<[:space:]]*\)[[:space:]]*</${k//./\\.}>.*|\1|p" "$WORK/file" | head -1)"
      [ -n "$v" ] && printf '%s\t%s\t%s\t%s\n' "$f" "$k" "$repo" "$v"
    done < <(jq -r '.maven | to_entries[] | [.key, .value] | @tsv' "$PINS_MAP")
  done < <(git -C "$DIR" ls-tree -r --name-only "$ref" | grep -E '(^|/)pom\.xml$')
  while IFS= read -r f; do
    git -C "$DIR" show "$ref:$f" > "$WORK/file" 2>/dev/null || continue
    jq -r --slurpfile m "$PINS_MAP" --arg f "$f" '
      [(.dependencies // {}), (.devDependencies // {}), (.peerDependencies // {})] | add // {}
      | to_entries[] | select($m[0].npm[.key] != null)
      | [$f, .key, $m[0].npm[.key], .value] | @tsv' "$WORK/file" 2>/dev/null
  done < <(git -C "$DIR" ls-tree -r --name-only "$ref" | grep -E '(^|/)package\.json$' | grep -vE '(^|/)node_modules/')
}

# A pinned value as a version X.Y.Z, or nothing: ^1.2.3, ~1.2.3, =1.2.3 and v1.2.3 read as 1.2.3.
pin_version() {
  local v="${1#[~^=]}"
  v="${v#v}"
  [[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && printf '%s' "$v"
}

ce_dir() { # <repo>: a bare clone of <owner>/<repo>, made once
  local d="$WORK/ce/$1" filter=()
  if [ ! -d "$d" ]; then
    case "$GIT_BASE" in http*) filter=(--filter=blob:none) ;; esac
    git clone -q --bare "${filter[@]}" "$GIT_BASE/$OWNER/$1.git" "$d" 2>"$WORK/clone.err" \
      || die "the community repository $OWNER/$1 cannot be cloned from $GIT_BASE: $(head -1 "$WORK/clone.err")"
  fi
  printf '%s' "$d"
}

ce_tag() { # <git dir> <version>: the tag of that version, vX.Y.Z or X.Y.Z
  local t
  for t in "v$2" "$2"; do
    git -C "$1" rev-parse -q --verify "refs/tags/$t^{commit}" >/dev/null && { printf '%s' "$t"; return 0; }
  done
  return 1
}

if [ "$KIND" = internal ]; then
  pins_at "$PINS_REF" > "$WORK/pins.new"
  if [ -n "$PREV" ]; then pins_at "$PREV" > "$WORK/pins.old"; else : > "$WORK/pins.old"; fi
  : > "$WORK/ce.ranges"
  while IFS=$'\t' read -r f k repo nv_raw; do
    ov_raw="$(awk -F'\t' -v f="$f" -v k="$k" '$1 == f && $2 == k { print $4; exit }' "$WORK/pins.old")"
    nv="$(pin_version "$nv_raw")"; ov="$(pin_version "$ov_raw")"
    if [ -z "$nv" ]; then
      note "pin $k in $f is '$nv_raw', no version X.Y.Z: no rows of $OWNER/$repo for it"; continue
    fi
    if [ -z "$PREV" ]; then
      note "pin $k in $f: no previous release to compare with, no rows of $OWNER/$repo for it"; continue
    fi
    if [ -z "$ov" ]; then
      note "pin $k in $f is new in this release ($nv), no old pin: no rows of $OWNER/$repo for it"; continue
    fi
    [ "$ov" != "$nv" ] || continue
    if version_lt "$nv" "$ov"; then
      note "pin $k in $f moved down from $ov to $nv: no rows of $OWNER/$repo for it"; continue
    fi
    printf '%s\t%s\t%s\n' "$repo" "$ov" "$nv" >> "$WORK/ce.ranges"
  done < "$WORK/pins.new"
  # Each range once, even where two properties pin the same repository (server and spi).
  sort -u -o "$WORK/ce.ranges" "$WORK/ce.ranges"
  while IFS=$'\t' read -r repo ov nv; do
    gd="$(ce_dir "$repo")"
    ot="$(ce_tag "$gd" "$ov")" || die "$OWNER/$repo has no tag for the old pin $ov"
    nt="$(ce_tag "$gd" "$nv")" || die "$OWNER/$repo has no tag for the new pin $nv"
    note "range $OWNER/$repo $ot..$nt (pin $ov -> $nv)"
    rows_of "$gd" "$OWNER/$repo" "$ot..$nt" >> "$WORK/rows"
  done < "$WORK/ce.ranges"
  # A commit that two ranges of one repository share is one row.
  awk -F'\t' '!seen[$0]++' "$WORK/rows" > "$WORK/rows.u" && mv "$WORK/rows.u" "$WORK/rows"
fi

# --- the section ----------------------------------------------------------------------
{
  printf '## %s (%s)\n\n' "$VERSION" "$DATE"
  if [ "$KIND" = internal ]; then
    printf '| Item | Repository | Pull request | Change | Dispatch |\n'
    printf '|---|---|---|---|---|\n'
    awk -F'\t' '{ printf "| %s | %s | %s | %s | %s |\n", $1, $2, $3, $4, $5 }' "$WORK/rows"
  else
    printf '%s\n' "$PUBLIC_HEAD"
    printf '|---|---|---|\n'
    awk -F'\t' '{ printf "| %s | %s | %s |\n", $2, $3, $4 }' "$WORK/rows"
  fi
} > "$WORK/section"

if [ "$KIND" = public ] && grep -nE "(worklist|dispatch)://" "$WORK/section" >&2; then
  die "the public section would carry an internal address (above); a pull request title in $REPOSITORY names one"
fi
[ -s "$WORK/rows" ] || note "no change in the range: the section lists nothing"

cat "$WORK/section"

# --- into the file ----------------------------------------------------------------------
[ -n "$WRITE" ] || exit 0
case "$WRITE" in /*) target="$WRITE" ;; *) target="$DIR/$WRITE" ;; esac

if [ ! -e "$target" ]; then
  year="$(date -u +%Y)"
  {
    printf '<!--\nCopyright (c) %s JBAConsult - Architekturberatung Johannes Bayer-Albert\n' "$year"
    if grep -qs 'GNU AFFERO GENERAL PUBLIC LICENSE' "$DIR/LICENSE"; then
      printf 'SPDX-License-Identifier: AGPL-3.0-only\nThis file is part of Kumbuka and is licensed under the GNU Affero\nGeneral Public License v3.0 only. See the LICENSE file in the\nrepository root for the full licence text.\n'
    else
      printf 'All rights reserved. Copying, reproduction, distribution or any other\nuse of this file, in whole or in part, without the prior written\npermission of the copyright holder is prohibited.\n'
    fi
    printf -- '-->\n\n# Changelog\n\n'
    if [ "$KIND" = internal ]; then
      printf 'Per release, one row per change: its worklist item, the pull request and the\ndispatch that did the work, including the rows of every community edition whose\npinned version moved. Generated by the changelog generator of\nKumbuka-ai/workflows; never edited by hand.\n'
    else
      printf 'Per release, one row per change: the pull request and its title. Generated by\nthe changelog generator of Kumbuka-ai/workflows; the release workflow puts the\nsection of the tagged version into the GitHub release.\n'
    fi
  } > "$target"
fi

head_re="^## v?${VERSION//./\\.}( \\([0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\\))?[[:space:]]*$"
if grep -qE "$head_re" "$target"; then
  # A public section of the version is replaced only where it is the generated table: its
  # first line that is not blank is the table head. One written by hand stays.
  if [ "$KIND" = public ] && [ "$(HEAD_RE="$head_re" awk '
       $0 ~ ENVIRON["HEAD_RE"] { on = 1; next }
       on && NF { print; exit }' "$target")" != "$PUBLIC_HEAD" ]; then
    die "$target has a section for $VERSION already that is not the generated table; it is never overwritten"
  fi
  # Replace the section: from its heading up to the next release heading.
  HEAD_RE="$head_re" awk -v sec="$WORK/section" '
    $0 ~ ENVIRON["HEAD_RE"] { while ((getline l < sec) > 0) print l; print ""; skip = 1; next }
    skip && /^## / { skip = 0 }
    !skip { print }' "$target" > "$WORK/out"
else
  # Before the first release heading, or at the end where there is none. In a public file the
  # first release heading is the first of a version: a `## Unreleased` above it stays on top.
  if [ "$KIND" = public ]; then first_re='^## v?[0-9]+\.[0-9]+\.[0-9]+'; else first_re='^## '; fi
  FIRST_RE="$first_re" awk -v sec="$WORK/section" '
    !done && $0 ~ ENVIRON["FIRST_RE"] { while ((getline l < sec) > 0) print l; print ""; done = 1 }
    { print }
    { last = $0 }
    END { if (!done) { if (last != "") print ""; while ((getline l < sec) > 0) print l } }' "$target" > "$WORK/out"
fi
cat "$WORK/out" > "$target"
note "written to $target"

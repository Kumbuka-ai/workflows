#!/usr/bin/env bash
# Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
# All rights reserved. Copying, reproduction, distribution or any other
# use of this file, in whole or in part, without the prior written
# permission of the copyright holder is prohibited.

# Executable test of generate.sh on repositories built here: an enterprise
# repository that pins two community repositories (one of them by two
# properties) and an npm package, and those community repositories as bare
# remotes. Every expected section is written out here, not derived from the
# generator; the public section written into a file is also put through the
# release gate (release-section.sh) of a public repository.
#
#   bash scripts/changelog/tests/generate.test.sh
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
sut="$here/../generate.sh"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; printf '      %s\n' "${2//$'\n'/$'\n'      }"; fails=$((fails+1)); }
same() { # <description> <expected> <got>
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3"))"; fi
}
G() { git -c user.name=t -c user.email=t@example.invalid -c init.defaultBranch=main \
        -c commit.gpgsign=false -c tag.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
gen() { # <dir> [arguments]: runs the generator; sets OUT, ERR, RC
  local d="$1"; shift
  OUT=$(cd "$d" && CHANGELOG_GIT_BASE="$T/remotes" bash "$sut" "$@" 2>"$T/err"); RC=$?
  ERR=$(cat "$T/err")
}
commit() { # <dir> <subject> [body]: a commit of whatever the tree holds, also when nothing changed
  G -C "$1" add -A
  if [ -n "${3:-}" ]; then G -C "$1" commit -q --allow-empty -m "$2" -m "$3"; else G -C "$1" commit -q --allow-empty -m "$2"; fi
}

# --- the community repositories ---------------------------------------------------------
# kumbuka-dispatch: v0.1.0, two pull requests (a squash commit and a merge commit with a
# branch commit under it), v0.2.0, one more, v0.3.0.
ce=$T/src/kumbuka-dispatch
mkdir -p "$ce" && G init -q "$ce"
printf 'GNU AFFERO GENERAL PUBLIC LICENSE\nVersion 3\n' > "$ce/LICENSE"
commit "$ce" "Start"
G -C "$ce" tag -a v0.1.0 -m v0.1.0
commit "$ce" "Lists written whole (#5)" $'Prose.\n\nWorklist: worklist://kumbuka/item/10\nDispatch: dispatch://kumbuka/sprint/1.1'
G -C "$ce" switch -q -c feature/x
commit "$ce" "work on the branch, never a row"
G -C "$ce" switch -q main
G -C "$ce" merge -q --no-ff feature/x -m "Merge pull request #6 from Kumbuka-ai/feature/x" -m "Pipes | in a title" -m "Worklist: worklist://kumbuka/item/11"
G -C "$ce" tag -a v0.2.0 -m v0.2.0
commit "$ce" "After the pin (#7)" "Worklist: worklist://kumbuka/item/12"
G -C "$ce" tag -a v0.3.0 -m v0.3.0

# kumbuka-server: pinned twice (server and spi), one commit between the pins; X.Y.Z tags without v.
srv=$T/src/kumbuka-server
mkdir -p "$srv" && G init -q "$srv"
commit "$srv" "Start"
G -C "$srv" tag -a 0.1.0 -m 0.1.0
commit "$srv" "Server fix (#3)" "Worklist: worklist://kumbuka/item/30"
G -C "$srv" tag -a 0.2.0 -m 0.2.0

# kumbuka-console: an npm package pin.
con=$T/src/kumbuka-console
mkdir -p "$con" && G init -q "$con"
commit "$con" "Start"
G -C "$con" tag -a v1.0.0 -m v1.0.0
commit "$con" "A page (#40)" $'Worklist: worklist://kumbuka/item/40\nWorklist: worklist://kumbuka/item/41'
G -C "$con" tag -a v1.1.0 -m v1.1.0

mkdir -p "$T/remotes/Kumbuka-ai"
for r in kumbuka-dispatch kumbuka-server kumbuka-console; do
  G clone -q --bare "$T/src/$r" "$T/remotes/Kumbuka-ai/$r.git"
done

# --- the enterprise repository ------------------------------------------------------------
# shellcheck disable=SC2016 # the literal value of a pom property, never expanded
REV='${revision}'
ee=$T/ee
mkdir -p "$ee/app" "$ee/web" && G init -q "$ee"
pom() { # <dispatch> <server> <spi> <guards>
  printf '<project>\n  <properties>\n    <kumbuka-dispatch.version>%s</kumbuka-dispatch.version>\n    <kumbuka-server.version>%s</kumbuka-server.version>\n    <kumbuka-guards.version>%s</kumbuka-guards.version>\n  </properties>\n</project>\n' "$1" "$2" "$4" > "$ee/pom.xml"
  printf '<project>\n  <properties>\n    <kumbuka-spi.version>%s</kumbuka-spi.version>\n  </properties>\n</project>\n' "$3" > "$ee/app/pom.xml"
}
pom 0.1.0 0.1.0 0.1.0 "$REV"
printf '{"name": "web", "dependencies": {"@kumbuka-ai/console": "^1.0.0", "left-pad": "1.0.0"}}\n' > "$ee/web/package.json"
commit "$ee" "Start"
G -C "$ee" tag -a v1.0.0 -m v1.0.0
pom 0.2.0 0.2.0 0.2.0 "$REV"
printf '{"name": "web", "dependencies": {"@kumbuka-ai/console": "^1.1.0", "left-pad": "1.0.0"}}\n' > "$ee/web/package.json"
commit "$ee" "Pin the CE cores (#11)" $'Moves the pins.\n\nWorklist: worklist://kumbuka/item/20\nWorklist: worklist://kumbuka/item/21\nDispatch: dispatch://kumbuka/sprint/2.1\n\n<!-- origin -->\nRun: r; Profile: p; Image: i; Instructions: v8, conventions abc1234\nDispatch: dispatch://kumbuka/sprint/2.1\nItems: worklist://kumbuka/item/20\n<!-- /origin -->'
commit "$ee" "A direct commit from before the rule"
commit "$ee" "Example in a fence (#12)" $'```\nWorklist: worklist://kumbuka/item/99\n```\nWorklist: worklist://kumbuka/item/22'

expected_internal='## 1.1.0 (2026-12-14)

| Item | Repository | Pull request | Change | Dispatch |
|---|---|---|---|---|
| worklist://kumbuka/item/22 | Kumbuka-ai/ee | Kumbuka-ai/ee #12 | Example in a fence |  |
|  | Kumbuka-ai/ee |  | A direct commit from before the rule |  |
| worklist://kumbuka/item/20, worklist://kumbuka/item/21 | Kumbuka-ai/ee | Kumbuka-ai/ee #11 | Pin the CE cores | dispatch://kumbuka/sprint/2.1 |
| worklist://kumbuka/item/40, worklist://kumbuka/item/41 | Kumbuka-ai/kumbuka-console | Kumbuka-ai/kumbuka-console #40 | A page |  |
| worklist://kumbuka/item/11 | Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #6 | Pipes \| in a title |  |
| worklist://kumbuka/item/10 | Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #5 | Lists written whole | dispatch://kumbuka/sprint/1.1 |
| worklist://kumbuka/item/30 | Kumbuka-ai/kumbuka-server | Kumbuka-ai/kumbuka-server #3 | Server fix |  |'

# --- internal ---------------------------------------------------------------------------------
gen "$ee" --repository Kumbuka-ai/ee --version 1.1.0 --kind internal --date 2026-12-14
same "internal: exit 0" 0 "$RC"
# Own rows first, newest first; then the community repositories by name, each newest first.
same "internal: the section, own rows and the rows of the moved pins" "$expected_internal" "$OUT"
same "internal: one range per community repository, server once for two properties" \
  "1 1 1" "$(grep -c 'range Kumbuka-ai/kumbuka-dispatch v0.1.0..v0.2.0' <<<"$ERR") $(grep -c 'range Kumbuka-ai/kumbuka-server 0.1.0..0.2.0' <<<"$ERR") $(grep -c 'range Kumbuka-ai/kumbuka-console v1.0.0..v1.1.0' <<<"$ERR")"
same "internal: a pin that is no version is named, not guessed" \
  1 "$(grep -cF "pin kumbuka-guards.version in pom.xml is '$REV', no version" <<<"$ERR")"
same "internal: the branch commit under a merge is no row" 0 "$(grep -c 'work on the branch' <<<"$OUT")"
same "internal: the item in a fenced block is no link" 0 "$(grep -c 'item/99' <<<"$OUT")"

# At the tag itself, as the release workflow runs it: the same range.
G -C "$ee" tag -a v1.1.0 -m v1.1.0
gen "$ee" --repository Kumbuka-ai/ee --version 1.1.0 --kind internal --date 2026-12-14 --ref v1.1.0
same "at the tag v1.1.0: the same section" "$expected_internal" "$OUT"

# After the tag, the next version starts at it: nothing moved, no row.
gen "$ee" --repository Kumbuka-ai/ee --version 1.2.0 --kind internal --date 2026-12-15
same "next version, nothing since the tag: exit 0" 0 "$RC"
same "next version, nothing since the tag: the table head alone" \
  $'## 1.2.0 (2026-12-15)\n\n| Item | Repository | Pull request | Change | Dispatch |\n|---|---|---|---|---|' "$OUT"
same "next version, nothing since the tag: said so" 1 "$(grep -c 'no change in the range' <<<"$ERR")"

# --since overrides the previous tag.
gen "$ee" --repository Kumbuka-ai/ee --version 1.1.0 --kind internal --date 2026-12-14 --ref v1.1.0 --since v1.1.0
same "--since at the tag itself: no row" 0 "$(grep -c '^| [^I|]' <<<"$OUT"; true)"

# The pins of the working branch, the commits of main: the version pull request of the SRA.
G -C "$ee" switch -q -c release
pom 0.3.0 0.2.0 0.2.0 "$REV"
commit "$ee" "Pin the released libraries (release r)"
gen "$ee" --repository Kumbuka-ai/ee --version 1.2.0 --kind internal --date 2026-12-15 --ref main --pins-ref HEAD
same "--pins-ref: the pin of the branch moves the range, its own commit is no row" \
  "$(printf '%s\n' '| worklist://kumbuka/item/12 | Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #7 | After the pin |  |')" \
  "$(grep '^| worklist\|^|  |' <<<"$OUT")"
# A pin moved down, and a pin added in this release: named, no rows.
pom 0.1.0 0.2.0 0.2.0 "$REV"
printf '<project><properties><kumbuka-memory.version>0.5.0</kumbuka-memory.version></properties></project>\n' > "$ee/web/pom.xml"
commit "$ee" "Pin down"
gen "$ee" --repository Kumbuka-ai/ee --version 1.2.0 --kind internal --date 2026-12-15 --ref main --pins-ref HEAD
same "a pin moved down: exit 0, no rows, named" "0 0 1" \
  "$RC $(grep -c 'kumbuka-dispatch #' <<<"$OUT") $(grep -c 'moved down from 0.2.0 to 0.1.0' <<<"$ERR")"
same "a pin new in this release: named" 1 "$(grep -c 'pin kumbuka-memory.version in web/pom.xml is new in this release' <<<"$ERR")"
# A pin whose version has no tag in its repository: red, named.
pom 0.9.9 0.2.0 0.2.0 "$REV"
commit "$ee" "Pin a version that was never tagged"
gen "$ee" --repository Kumbuka-ai/ee --version 1.2.0 --kind internal --date 2026-12-15 --ref main --pins-ref HEAD
same "a pin without a tag: red, named" "1 1" "$RC $(grep -c 'has no tag for the new pin 0.9.9' <<<"$ERR")"
G -C "$ee" switch -q main

# --- public ---------------------------------------------------------------------------------
expected_public='## 0.2.0 (2026-12-14)

| Repository | Pull request | Change |
|---|---|---|
| Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #6 | Pipes \| in a title |
| Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #5 | Lists written whole |'
gen "$ce" --repository Kumbuka-ai/kumbuka-dispatch --version 0.2.0 --kind public --ref v0.2.0 --date 2026-12-14
same "public: exit 0" 0 "$RC"
# The commits of the range newest first, the branch commit under the merge no row; the
# trailers of the commits (item 10 and 11, sprint/1.1) are no column.
same "public: the dated table, no address, no marker" "$expected_public" "$OUT"
same "public: no draft marker" 0 "$(grep -c 'changelog-draft' <<<"$OUT")"
# The enterprise repository as public: its own rows, the direct commit with an empty pull
# request, no trailer and no row of the moved community pins.
gen "$ee" --repository Kumbuka-ai/ee --version 1.1.0 --kind public --ref v1.1.0 --date 2026-12-14
same "public of a repository with moved pins: its own rows alone, the direct commit without a pull request" \
  '## 1.1.0 (2026-12-14)

| Repository | Pull request | Change |
|---|---|---|
| Kumbuka-ai/ee | Kumbuka-ai/ee #12 | Example in a fence |
| Kumbuka-ai/ee |  | A direct commit from before the rule |
| Kumbuka-ai/ee | Kumbuka-ai/ee #11 | Pin the CE cores |' "$OUT"
commit "$ce" "Fix the link to worklist://kumbuka/item/5 (#8)"
gen "$ce" --repository Kumbuka-ai/kumbuka-dispatch --version 0.4.0 --kind public
same "public: a title with an internal address: red, named" "1 1" "$RC $(grep -c 'would carry an internal address' <<<"$ERR")"
G -C "$ce" reset -q --hard v0.3.0

# --- into the file ----------------------------------------------------------------------------
G -C "$ee" switch -q --detach v1.1.0
gen "$ee" --repository Kumbuka-ai/ee --version 1.1.0 --kind internal --date 2026-12-14 --ref v1.1.0 --write CHANGELOG.md
same "write internal: exit 0" 0 "$RC"
same "write internal: a new file opens with the proprietary block, then the title" \
  $'<!--\nCopyright (c) '"$(date -u +%Y)"$' JBAConsult - Architekturberatung Johannes Bayer-Albert\nAll rights reserved. Copying, reproduction, distribution or any other' \
  "$(head -3 "$ee/CHANGELOG.md")"
same "write internal: the section is in the file" 1 "$(grep -c '^## 1.1.0 (2026-12-14)$' "$ee/CHANGELOG.md")"
gen "$ee" --repository Kumbuka-ai/ee --version 1.1.0 --kind internal --date 2026-12-20 --ref v1.1.0 --write CHANGELOG.md
same "write internal again: the section is replaced, not doubled" "0 0 1 7" \
  "$RC $(grep -c '^## 1.1.0 (2026-12-14)$' "$ee/CHANGELOG.md") $(grep -c '^## 1.1.0 (2026-12-20)$' "$ee/CHANGELOG.md") $(grep -c '^| [w ].*| Kumbuka-ai/' "$ee/CHANGELOG.md")"
G -C "$ee" switch -q main
gen "$ee" --repository Kumbuka-ai/ee --version 1.2.0 --kind internal --date 2026-12-21 --write CHANGELOG.md
same "write the next version: above the older one" "## 1.2.0 (2026-12-21)|## 1.1.0 (2026-12-20)" \
  "$(grep '^## ' "$ee/CHANGELOG.md" | paste -sd'|' -)"

gen "$ce" --repository Kumbuka-ai/kumbuka-dispatch --version 0.2.0 --kind public --ref v0.2.0 --date 2026-12-14 --write CHANGELOG.md
same "write public: a new file in an AGPL repository opens with the AGPL block" \
  "SPDX-License-Identifier: AGPL-3.0-only" "$(sed -n 3p "$ce/CHANGELOG.md")"
same "write public: the section is in the file" 1 "$(grep -c '^## 0.2.0 (2026-12-14)$' "$ce/CHANGELOG.md")"
# The release gate of a public repository takes the generated section as it is.
gate=$(CHANGELOG_PUBLIC=true bash "$here/../release-section.sh" v0.2.0 "$ce/CHANGELOG.md" "$T/notes.md" 2>&1); grc=$?
same "write public: the release gate of a public repository is green on it" "0 1" "$grc $(grep -c 'changelog GREEN' <<<"$gate")"
same "write public: the release notes are the table" \
  "$(sed -n '3,$p' <<<"$expected_public")" "$(cat "$T/notes.md")"
gen "$ce" --repository Kumbuka-ai/kumbuka-dispatch --version 0.2.0 --kind public --ref v0.2.0 --date 2026-12-20 --write CHANGELOG.md
same "write public again: the generated section is replaced, not doubled" "0 0 1 2" \
  "$RC $(grep -c '^## 0.2.0 (2026-12-14)$' "$ce/CHANGELOG.md") $(grep -c '^## 0.2.0 (2026-12-20)$' "$ce/CHANGELOG.md") $(grep -c '^| Kumbuka-ai/' "$ce/CHANGELOG.md")"
# A section of the version written by hand is never overwritten.
printf '\n## 0.1.0\n\nWritten by hand.\n' >> "$ce/CHANGELOG.md"
before=$(cat "$ce/CHANGELOG.md")
gen "$ce" --repository Kumbuka-ai/kumbuka-dispatch --version 0.1.0 --kind public --ref v0.1.0 --write CHANGELOG.md
same "write public over a section written by hand: refused, named" "1 1" "$RC $(grep -c 'not the generated table; it is never overwritten' <<<"$ERR")"
same "write public over a section written by hand: the file untouched" "$before" "$(cat "$ce/CHANGELOG.md")"
# A file with an Unreleased section on top: the new version goes below it, above the last release.
printf '# Changelog\n\n## Unreleased\n\n- Merged, not released.\n\n## 0.2.0\n\n- Older.\n' > "$ce/CHANGELOG.md"
gen "$ce" --repository Kumbuka-ai/kumbuka-dispatch --version 0.3.0 --kind public --ref v0.3.0 --date 2026-12-21 --write CHANGELOG.md
same "write public below Unreleased: the headings in order" "0 ## Unreleased|## 0.3.0 (2026-12-21)|## 0.2.0" \
  "$RC $(grep '^## ' "$ce/CHANGELOG.md" | paste -sd'|' -)"
same "write public below Unreleased: the row of 0.3.0 under its heading" \
  "| Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #7 | After the pin |" \
  "$(sed -n '/^## 0.3.0/,/^## 0.2.0/p' "$ce/CHANGELOG.md" | grep '^| Kumbuka-ai/')"

# --- called wrongly ---------------------------------------------------------------------------
gen "$ee" --repository Kumbuka-ai/ee --version 1.2 --kind internal
same "a version that is not X.Y.Z: red" 1 "$RC"
gen "$ee" --repository Kumbuka-ai/ee --version 1.2.0 --kind secret
same "an unknown kind: red" 1 "$RC"
gen "$ee" --repository ee --version 1.2.0 --kind internal
same "a repository without owner: red" 1 "$RC"
gen "$ee" --version 1.2.0 --kind internal
same "no repository: usage" 2 "$RC"

echo
if [ "$fails" -eq 0 ]; then echo "generate: all cases pass"; else echo "generate: $fails case(s) FAIL"; exit 1; fi

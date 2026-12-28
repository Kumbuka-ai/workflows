#!/usr/bin/env bash
# Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
# All rights reserved. Copying, reproduction, distribution or any other
# use of this file, in whole or in part, without the prior written
# permission of the copyright holder is prohibited.

# Executable test of release-section.sh: the release gate of the changelog. The
# expected exit status and notes of each case are written here.
#
#   bash scripts/changelog/tests/release-section.test.sh
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
sut="$here/../release-section.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; printf '      %s\n' "${2//$'\n'/$'\n'      }"; fails=$((fails+1)); }

check() { # <description> <expected rc> <tag> <changelog content or -absent-> [text the output must contain] [public]
  rm -f "$tmp/CHANGELOG.md" "$tmp/notes.md"
  [ "$4" = "-absent-" ] || printf '%s' "$4" > "$tmp/CHANGELOG.md"
  out=$(CHANGELOG_PUBLIC="${6:-false}" bash "$sut" "$3" "$tmp/CHANGELOG.md" "$tmp/notes.md" 2>&1); rc=$?
  if [ "$rc" -eq "$2" ] && { [ -z "${5:-}" ] || grep -qF -- "$5" <<<"$out"; }; then pass "$1"
  else fail "$1 (rc=$rc, expected $2${5:+, output must contain: $5})" "$out"; fi
}

notes_are() { # <description> <expected notes>
  if [ "$(cat "$tmp/notes.md" 2>/dev/null)" = "$2" ]; then pass "$1"
  else fail "$1" "got: $(cat "$tmp/notes.md" 2>/dev/null)"; fi
}

head=$'<!--\nheader\n-->\n\n# Changelog\n\nIntro.\n\n'
internal="${head}"$'## 0.9.0 (2026-12-14)\n\n| Item | Repository | Pull request | Change | Dispatch |\n|---|---|---|---|---|\n| worklist://kumbuka/item/1 | Kumbuka-ai/x | Kumbuka-ai/x #3 | A change | dispatch://kumbuka/sprint/1.1 |\n\n## 0.8.0 (2026-12-01)\n\n| Item | Repository | Pull request | Change | Dispatch |\n|---|---|---|---|---|\n|  | Kumbuka-ai/x | Kumbuka-ai/x #2 | Older | |\n'
public="${head}"$'## 1.2.0\n\n### Callers\n\n- A new call.\n\n## 1.1.0\n\n- Older.\n'

check "internal section with a date: green" 0 v0.9.0 "$internal" "changelog GREEN"
notes_are "internal: the notes are the table of 0.9.0 alone" \
  $'| Item | Repository | Pull request | Change | Dispatch |\n|---|---|---|---|---|\n| worklist://kumbuka/item/1 | Kumbuka-ai/x | Kumbuka-ai/x #3 | A change | dispatch://kumbuka/sprint/1.1 |'
check "the older section, the last of the file: green" 0 v0.8.0 "$internal"
notes_are "the last section ends at the end of the file" \
  $'| Item | Repository | Pull request | Change | Dispatch |\n|---|---|---|---|---|\n|  | Kumbuka-ai/x | Kumbuka-ai/x #2 | Older | |'
generated_public="${head}"$'## 0.4.0 (2026-12-28)\n\n| Repository | Pull request | Change |\n|---|---|---|\n| Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #8 | A change |\n\n## 0.3.0\n\n- Older.\n'

check "the generated public section in a public repository: green" 0 v0.4.0 "$generated_public" "changelog GREEN" true
notes_are "the generated public section: the notes are its table" \
  $'| Repository | Pull request | Change |\n|---|---|---|\n| Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #8 | A change |'
check "public section without a date: green" 0 v1.2.0 "$public" "changelog GREEN" true
notes_are "public: the sub-headings stay, the next release does not" $'### Callers\n\n- A new call.'
check "a tag given as a ref: green"          0 refs/tags/v1.1.0 "$public"
check "a version heading with v: green"      0 v2.0.0 $'## v2.0.0\n\n- Done.\n'
check "no section for the tag: red"          1 v1.3.0 "$public" "has no section for 1.3.0"
check "a prefix of the version is no section: red" 1 v1.2.0 $'## 1.2.0.1\n\n- x\n## 1.2.01\n\n- y\n' "has no section for 1.2.0"
check "no file: red"                         1 v1.2.0 "-absent-" "does not exist"
check "an empty section: red"                1 v1.2.0 $'## 1.2.0\n\n\n## 1.1.0\n\n- Older.\n' "is empty"
check "two sections of one version: red"     1 v1.2.0 $'## 1.2.0\n\n- a\n\n## 1.2.0 (2026-01-01)\n\n- b\n' "2 sections for 1.2.0"
check "a draft of an earlier generator: red"  1 v1.2.0 $'## 1.2.0\n\n<!-- changelog-draft: rewrite -->\n\n- Title\n' "still a generated draft"
check "an internal address in a public release: red" 1 v0.9.0 "$internal" "names an internal address" true
check "a tag that is no version: red"        1 latest "$public" "is not vX.Y.Z"

out=$(bash "$sut" v1.0.0 2>&1); rc=$?
if [ "$rc" -eq 2 ]; then pass "two arguments: usage"; else fail "two arguments: rc=$rc, expected 2" "$out"; fi

echo
if [ "$fails" -eq 0 ]; then echo "release-section: all cases pass"; else echo "release-section: $fails case(s) FAIL"; exit 1; fi

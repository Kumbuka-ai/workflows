#!/usr/bin/env bash
# Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
# All rights reserved. Copying, reproduction, distribution or any other
# use of this file, in whole or in part, without the prior written
# permission of the copyright holder is prohibited.

# Executable test of check-trailers.sh against pull request descriptions. The
# expected exit status of each case is written here, not derived from the script.
#
#   bash scripts/changelog/tests/check-trailers.test.sh
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
sut="$here/../check-trailers.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0

check() { # <description> <expected rc> <author> <body> [text the output must contain]
  printf '%s' "$4" > "$tmp/body"
  out=$(bash "$sut" "$tmp/body" "$3" 2>&1); rc=$?
  if [ "$rc" -eq "$2" ] && { [ -z "${5:-}" ] || grep -qF -- "$5" <<<"$out"; }; then echo "PASS  $1"
  else echo "FAIL  $1 (rc=$rc, expected $2${5:+, output must contain: $5})"; printf '      %s\n' "${out//$'\n'/$'\n'      }"; fails=$((fails+1)); fi
}

prose=$'Moves the pin and says why.\n\n'
origin=$'\n\n<!-- origin -->\nRun: r-1; Profile: p; Image: i:1; Instructions: v8, conventions abc1234\nDispatch: dispatch://kumbuka/sprint/244.1\nItems: worklist://kumbuka/item/1815\n<!-- /origin -->\n'

check "one item: green"                 0 octocat "${prose}Worklist: worklist://kumbuka/item/1815" "accepted: worklist://kumbuka/item/1815"
check "item and dispatch: green"        0 octocat "${prose}Worklist: worklist://kumbuka/item/1815"$'\n'"Dispatch: dispatch://kumbuka/sprint/244.1" "dispatch dispatch://kumbuka/sprint/244.1"
check "two items: green, both named"    0 octocat "${prose}Worklist: worklist://kumbuka/item/1"$'\n'"Worklist: worklist://kumbuka/item/22" "worklist://kumbuka/item/1 worklist://kumbuka/item/22"
check "trailers before an origin block" 0 octocat "${prose}Worklist: worklist://kumbuka/item/1815${origin}"
check "CRLF line ends: green"           0 octocat $'Text.\r\n\r\nWorklist: worklist://kumbuka/item/7\r\n'
check "no description: red"             1 octocat "" "no trailer 'Worklist: worklist://kumbuka/item/<n>'"
check "prose only: red"                 1 octocat "$prose" "no trailer"
check "dispatch only: red"              1 octocat "${prose}Dispatch: dispatch://kumbuka/sprint/244.1" "no trailer"
check "origin block alone: red"         1 octocat "${prose}${origin}" "no trailer"
check "item inside a code block: red"   1 octocat "${prose}"$'```\nWorklist: worklist://kumbuka/item/1815\n```\n' "no trailer"
check "lower-case key: red"             1 octocat "${prose}worklist: worklist://kumbuka/item/1815" "malformed trailer: 'worklist: worklist://kumbuka/item/1815'"
check "bare number: red"                1 octocat "${prose}Worklist: 1815" "malformed trailer: 'Worklist: 1815'"
check "two items on one line: red"      1 octocat "${prose}Worklist: worklist://kumbuka/item/1, worklist://kumbuka/item/2" "malformed trailer"
check "item zero: red"                  1 octocat "${prose}Worklist: worklist://kumbuka/item/0" "malformed trailer"
check "another scope: red"              1 octocat "${prose}Worklist: worklist://other/item/3" "malformed trailer"
check "a list marker before it: red"    1 octocat "${prose}- Worklist: worklist://kumbuka/item/3" "malformed trailer"
check "good item, malformed dispatch: red" 1 octocat "${prose}Worklist: worklist://kumbuka/item/3"$'\n'"Dispatch: sprint/244.1" "malformed trailer: 'Dispatch: sprint/244.1'"
check "dispatch without sub: red"       1 octocat "${prose}Worklist: worklist://kumbuka/item/3"$'\n'"Dispatch: dispatch://kumbuka/sprint/244" "malformed trailer"
check "dependabot: exempt"              0 'dependabot[bot]' "Bumps x from 1 to 2." "exempt: opened by dependabot[bot]"
check "a user named like it: red"       1 'dependabot' "Bumps x from 1 to 2." "no trailer"
check "a run token as author: red"      1 'github-actions[bot]' "Bumps x." "no trailer"

out=$(bash "$sut" 2>&1); rc=$?
if [ "$rc" -eq 2 ]; then echo "PASS  no arguments: usage"; else echo "FAIL  no arguments: rc=$rc, expected 2"; fails=$((fails+1)); fi
out=$(bash "$sut" "$tmp/absent" octocat 2>&1); rc=$?
if [ "$rc" -eq 2 ]; then echo "PASS  unreadable description file: usage"; else echo "FAIL  unreadable description file: rc=$rc, expected 2"; fails=$((fails+1)); fi

echo
if [ "$fails" -eq 0 ]; then echo "check-trailers: all cases pass"; else echo "check-trailers: $fails case(s) FAIL"; exit 1; fi

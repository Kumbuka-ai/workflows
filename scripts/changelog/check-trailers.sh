#!/usr/bin/env bash
# Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
# All rights reserved. Copying, reproduction, distribution or any other
# use of this file, in whole or in part, without the prior written
# permission of the copyright holder is prohibited.

# The trailer check of a pull request (docs/changelog.md): its description
# carries at least one well-formed `Worklist:` trailer, and no line that names
# Worklist: or Dispatch: in any other form. Pull requests opened by Dependabot
# are exempt; nothing else is.
#
#   check-trailers.sh <description file> <author login>
#
# Exit 0: accepted (or exempt). Exit 1: refused, every reason named as an
# annotation and on stderr. Exit 2: called wrongly.
set -uo pipefail

# shellcheck source=scripts/changelog/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ "$#" -ne 2 ] || [ ! -r "$1" ]; then
  echo "usage: check-trailers.sh <description file> <author login>" >&2
  exit 2
fi
cl_scope_valid || { echo "::error title=trailers::the scope '$CHANGELOG_SCOPE' is not a scope name" >&2; exit 2; }

body="$1"
author="$2"

# Exactly this login: the app's bot account. A user named like it is not Dependabot.
if [ "$author" = "dependabot[bot]" ]; then
  echo "exempt: opened by dependabot[bot]"
  exit 0
fi

refused=0
refuse() {
  echo "::error title=trailers::$1"
  echo "refused: $1" >&2
  refused=1
}

items="$(cl_items < "$body")"
dispatches="$(cl_dispatches < "$body")"
malformed="$(cl_malformed < "$body")"

if [ -z "$items" ]; then
  refuse "the description carries no trailer 'Worklist: worklist://$CHANGELOG_SCOPE/item/<n>'; put one line per item at its end"
fi
if [ -n "$malformed" ]; then
  while IFS= read -r l; do
    refuse "malformed trailer: '$l' (the forms are 'Worklist: worklist://$CHANGELOG_SCOPE/item/<n>' and 'Dispatch: dispatch://$CHANGELOG_SCOPE/<selector>/<n>.<sub>', one address per line, at the start of the line)"
  done <<<"$malformed"
fi

if [ "$refused" -ne 0 ]; then
  exit 1
fi
echo "accepted: $(paste -sd' ' - <<<"$items")${dispatches:+; dispatch $(paste -sd' ' - <<<"$dispatches")}"

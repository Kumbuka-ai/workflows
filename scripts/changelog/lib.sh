# Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
# All rights reserved. Copying, reproduction, distribution or any other
# use of this file, in whole or in part, without the prior written
# permission of the copyright holder is prohibited.
# shellcheck shell=bash

# The trailers that link a change to its worklist item and its dispatch, read
# the same way by the pull request check (check-trailers.sh) and the changelog
# generator (generate.sh). Contract: docs/changelog.md.
#
#   Worklist: worklist://<scope>/item/<n>                 at least one per pull request
#   Dispatch: dispatch://<scope>/<selector>/<n>.<sub>     where the work comes from a dispatch
#
# One address per line; several lines of each are allowed. A line is a trailer
# where it stands, at the start of the line, outside a fenced code block: an
# example in a code block is prose, not a link. Where the description carries an
# origin block after the trailers, its lines are read like any other.

# The scope the addresses belong to. One value for the organisation.
CHANGELOG_SCOPE="${CHANGELOG_SCOPE:-kumbuka}"

cl_scope_valid() {
  [[ "$CHANGELOG_SCOPE" =~ ^[a-z][a-z0-9-]*$ ]]
}

# The exact forms. A line that names one of the two keys in any other spelling is
# a malformed trailer and refused by the check.
cl_item_re() { printf '^Worklist:[ \t]+(worklist://%s/item/[1-9][0-9]*)[ \t]*$' "$CHANGELOG_SCOPE"; }
cl_dispatch_re() { printf '^Dispatch:[ \t]+(dispatch://%s/[a-z][a-z0-9-]*/[0-9]+\\.[0-9]+)[ \t]*$' "$CHANGELOG_SCOPE"; }
CL_KEY_RE='^[ \t>*-]*(worklist|dispatch)[ \t]*:'

# stdin: a description or a commit message. stdout: its lines outside fenced code
# blocks, without carriage returns.
cl_text_lines() {
  tr -d '\r' | awk '
    /^[ \t]*(```|~~~)/ { fence = !fence; next }
    !fence { print }'
}

# stdin: text. stdout: the item addresses of its well-formed trailers, in order, each once.
cl_items() {
  local re l
  re="$(cl_item_re)"
  while IFS= read -r l; do
    [[ "$l" =~ $re ]] && printf '%s\n' "${BASH_REMATCH[1]}"
  done < <(cl_text_lines) | awk '!seen[$0]++'
}

# stdin: text. stdout: the dispatch addresses of its well-formed trailers, in order, each once.
cl_dispatches() {
  local re l
  re="$(cl_dispatch_re)"
  while IFS= read -r l; do
    [[ "$l" =~ $re ]] && printf '%s\n' "${BASH_REMATCH[1]}"
  done < <(cl_text_lines) | awk '!seen[$0]++'
}

# stdin: text. stdout: every line that names Worklist: or Dispatch: (any case, also
# behind a list or quote marker) and is not a well-formed trailer.
cl_malformed() {
  local ire dre l
  ire="$(cl_item_re)"; dre="$(cl_dispatch_re)"
  while IFS= read -r l; do
    shopt -s nocasematch
    if [[ "$l" =~ $CL_KEY_RE ]]; then
      shopt -u nocasematch
      [[ "$l" =~ $ire ]] || [[ "$l" =~ $dre ]] || printf '%s\n' "$l"
    fi
    shopt -u nocasematch
  done < <(cl_text_lines)
}

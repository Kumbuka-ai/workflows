<!--
Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
All rights reserved. Copying, reproduction, distribution or any other
use of this file, in whole or in part, without the prior written
permission of the copyright holder is prohibited.
-->
# The changelog: trailers, generator, release step

Every repository of the organisation that releases from tags gets a section in
its `CHANGELOG.md` per release. Three parts make that exact and keep it so:

| part | where | what it does |
|---|---|---|
| trailer check | action [`pr-trailers`](../.github/actions/pr-trailers/action.yml), [`scripts/changelog/check-trailers.sh`](../scripts/changelog/check-trailers.sh) | refuses a pull request whose description has no `Worklist:` trailer, or a trailer of the wrong form |
| generator | [`scripts/changelog/generate.sh`](../scripts/changelog/generate.sh), action [`changelog-generate`](../.github/actions/changelog-generate/action.yml) | writes the section of a repository for a target version, from git alone |
| release step | action [`changelog-release`](../.github/actions/changelog-release/action.yml), [`scripts/changelog/release-section.sh`](../scripts/changelog/release-section.sh) | fails a release whose tag has no section, and hands the section to the GitHub release |

## The trailers

At the end of every pull request description, one address per line:

```
Worklist: worklist://kumbuka/item/<n>
Dispatch: dispatch://kumbuka/<selector>/<n>.<sub>
```

- `Worklist:` at least once; one line per item where the change serves several.
- `Dispatch:` where the work comes from a dispatch. It is the *who* of the
  change: the git author says nothing, nearly everything is committed under one
  name.
- A line is a trailer when it starts with the key, outside a fenced code block.
  A line that names `Worklist:` or `Dispatch:` in any other way (another case,
  a list marker in front, two addresses, a bare number, another scope) is a
  malformed trailer and refused, so a typo cannot pass as prose.
- An origin block a run appends after the trailers does not disturb them.

**They reach `main` through the squash merge**, and that holds only when the
repository's squash commit carries the description: *Settings → Pull Requests →
Allow squash merging → Default commit message: "Pull request title and
description"* (API: `squash_merge_commit_title: PR_TITLE`,
`squash_merge_commit_message: PR_BODY`). With the default "commit messages" the
trailers stay on the pull request and the generator finds none. The title then
also becomes the subject of the squash commit, which is the *Change* column.

No commit style changes: the prose title stays the short description.

### The check, paste-ready

A file `.github/workflows/pr-trailers.yml` of its own, so that the check runs on
`edited` without running the whole CI again:

```yaml
name: pr-trailers

on:
  pull_request:
    types: [opened, edited, reopened, synchronize]

permissions:
  contents: read

jobs:
  trailers:
    name: trailers
    runs-on: ubuntu-latest          # apollo in the private repositories
    timeout-minutes: 5
    permissions:
      contents: read
      pull-requests: read
    steps:
      - uses: Kumbuka-ai/workflows/.github/actions/pr-trailers@<sha> # main
```

The check reports as `trailers`; that is the name to require in the
organisation's ruleset. `edited` belongs in the types: a description corrected
after the fact turns the check green without a new commit. Pull requests opened
by `dependabot[bot]` pass without trailers; no other author is exempt. The
action reads the description from the API when it runs, so a re-run judges the
text as it stands, not as the event carried it.

## The generator

```
bash scripts/changelog/generate.sh --repository Kumbuka-ai/<repo> --version X.Y.Z \
  --kind internal|public [--dir <checkout>] [--ref <ref>] [--pins-ref <ref>] \
  [--since <tag>] [--date YYYY-MM-DD] [--write CHANGELOG.md]
```

The range runs from the previous release tag (the highest `vX.Y.Z` below the
target reachable from `--ref`, or `--since`) to `--ref`, along the first parent:
one row per squash commit. The checkout needs its history and its tags.

**internal** — enterprise editions (`ee-console`, `ee-dispatch`, `ee-documents`,
`ee-memory`, `ee-worklist`, `platform`) and proprietary repositories released
by tag without a community partner (`ops-console`, `keycloak`):

```markdown
## 0.9.0 (2026-12-14)

| Item | Repository | Pull request | Change | Dispatch |
|---|---|---|---|---|
| worklist://kumbuka/item/<n> | Kumbuka-ai/ee-dispatch | Kumbuka-ai/ee-dispatch #<n> | <title of the pull request> | dispatch://kumbuka/<selector>/<n>.<sub> |
|  | Kumbuka-ai/ee-dispatch |  | <subject of a direct commit without trailers> |  |
| worklist://kumbuka/item/<n>, worklist://kumbuka/item/<m> | Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #<n> | <title of a pull request of the moved pin's range> |  |
```

Item and Dispatch come from the trailers of each commit message (several,
comma-separated), the pull request number and the change from its subject
(`Title (#n)`, or `Merge pull request #n` with the title below it). A commit
without trailers — everything from before the rule — has an empty Item; no
earlier release is filled in after the fact. The table is generated whole and
never edited by hand: `--write` replaces an internal section of the same
version.

The table covers the community edition the release pins: for every pin of
[`ce-pins.json`](../scripts/changelog/ce-pins.json) (pom properties such as
`kumbuka-dispatch.version`, `kumbuka-guards.version`, `kumbuka-server.version`
and `kumbuka-spi.version`, in any `pom.xml` of the tree; `@kumbuka-ai/console`
and `@kumbuka-ai/designsystem` in any `package.json`) whose version moved between
the previous tag and `--pins-ref`, the rows of that community repository from
the old pin's tag to the new one's follow the repository's own rows. A pin that
is new, moved down, or not a version `X.Y.Z` is named on stderr and adds no
rows; a pinned version without its tag stops the run. A new community artefact
is one line in the map.

**public** — community editions (`console`, `dispatch`, `documents`, `guards`,
`memory`, `server`, `worklist`, `designsystem`):

```markdown
## 0.25.0 (2026-12-28)

| Repository | Pull request | Change |
|---|---|---|
| Kumbuka-ai/kumbuka-dispatch | Kumbuka-ai/kumbuka-dispatch #<n> | <title of the pull request> |
| Kumbuka-ai/kumbuka-dispatch |  | <subject of a direct commit> |
```

The same rows as the internal table has for the repository itself, without the
trailers and without community rows. It is the finished section: a technical
changelog is enough for every repository, and the release step takes it as it
is generated. A text in plain language for operators and users is no part of
the release; whoever wants one writes it beside the table. The public section
never names `worklist://` or `dispatch://`: a title that does stops the
generator, and the release step refuses such a section in a public repository.
`--write` puts a new section below a `## Unreleased` at the top of the file,
above the latest release; it replaces a section of the same version only where
the first line of that section that is not blank is the head of the generated
table, and otherwise stops without touching the file.

### Who calls it

- **A release preparation pull request**, before the tag: run the script in the
  branch with `--write CHANGELOG.md` (or the action `changelog-generate` in a
  workflow with `fetch-depth: 0`) and commit the file with the version bump.
- **The SRA**, in its version pull request (the pin pull request of each
  consumer): with `--ref origin/main --pins-ref HEAD`, so that the pins of the
  pull request decide the community rows and its own commit is no row.
- **A release dispatch**: as the preparation pull request does.

A section dated at preparation keeps that date when the tag follows later;
regenerate before the tag where the date matters.

## The release step

In the release workflow, in the first job, before anything is built or
published (the checkout holds the tagged tree):

```yaml
      - id: changelog
        uses: Kumbuka-ai/workflows/.github/actions/changelog-release@<sha> # main
        with:
          tag: ${{ github.ref_name }}
```

and in the job that creates the GitHub release:

```yaml
      - id: changelog
        uses: Kumbuka-ai/workflows/.github/actions/changelog-release@<sha> # main
        with:
          tag: ${{ github.ref_name }}
      - run: gh release create "$TAG" --title "$TAG" --notes-file "$NOTES"
        env:
          GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}
          TAG: ${{ github.ref_name }}
          NOTES: ${{ steps.changelog.outputs.notes-file }}
```

It is red, naming why, when `CHANGELOG.md` is missing, has no heading
`## X.Y.Z` or `## X.Y.Z (YYYY-MM-DD)` for the tag's version (`v` in front is
read too), has two, has an empty section, still carries the marker
`changelog-draft` an earlier generator put on a public draft, or —
in a public repository — names an internal address. Green, the notes file holds
the section without its heading; whatever else the release notes carry (image
coordinates, the generated list) is appended by the caller.

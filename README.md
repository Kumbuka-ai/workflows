<!--
Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
All rights reserved. Copying, reproduction, distribution or any other
use of this file, in whole or in part, without the prior written
permission of the copyright holder is prohibited.
-->

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/Kumbuka-ai/kumbuka-designsystem/main/assets/brand/kumbuka-logo-white.svg">
    <img src="https://raw.githubusercontent.com/Kumbuka-ai/kumbuka-designsystem/main/assets/brand/kumbuka-logo-navy.svg" alt="kumbuka.ai" width="200">
  </picture>
</p>

<h1 align="center">workflows</h1>

<p align="center">
  <b>One definition of the security gates, for every repository.</b><br>
  Reusable GitHub workflows and actions that run Semgrep, Trivy and Gitleaks, collect a single required check, and keep each release's changelog exact.
</p>

<p align="center">
  <a href="https://github.com/Kumbuka-ai/workflows/actions/workflows/self-test.yml"><img src="https://img.shields.io/github/actions/workflow/status/Kumbuka-ai/workflows/self-test.yml?branch=main&style=flat-square&label=CI&color=FF5B1F" alt="CI"></a>
  <a href="#license"><img src="https://img.shields.io/badge/license-all%20rights%20reserved-FF5B1F?style=flat-square" alt="License: all rights reserved"></a>
  <a href="https://docs.github.com/en/actions/sharing-automations/reusing-workflows"><img src="https://img.shields.io/badge/GitHub%20Actions-reusable%20workflows-15233F?style=flat-square&logo=githubactions&logoColor=white" alt="GitHub Actions reusable workflows"></a>
  <a href="#pinning"><img src="https://img.shields.io/badge/Semgrep%20OSS-1.178.0-15233F?style=flat-square&logoColor=white" alt="Semgrep OSS 1.178.0"></a>
  <a href="#pinning"><img src="https://img.shields.io/badge/Trivy-0.74.0-15233F?style=flat-square&logoColor=white" alt="Trivy 0.74.0"></a>
  <a href="#pinning"><img src="https://img.shields.io/badge/Gitleaks-8.30.1-15233F?style=flat-square&logoColor=white" alt="Gitleaks 8.30.1"></a>
  <a href="#every-job-proves-it-looked-at-something"><img src="https://img.shields.io/badge/empty%20scan-fails%20loud-15233F?style=flat-square&labelColor=FF5B1F" alt="An empty scan fails loud"></a>
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#reusable-workflows">Reusable workflows</a> ·
  <a href="#actions">Actions</a> ·
  <a href="#what-turns-a-run-red">What turns a run red</a> ·
  <a href="#exceptions">Exceptions</a> ·
  <a href="#pinning">Pinning</a> ·
  <a href="#license">License</a>
</p>

---

## Why

Every repository of the organisation runs the same security gates: static
analysis with Semgrep OSS, dependency, filesystem and image scanning with Trivy,
and secret detection with Gitleaks. Copied into each repository, those checks
drift apart, and a rule change has to be made once per repository instead of
once. Here they are defined once and called from everywhere.

The gates exist to make a finding **impossible to overlook**. Every tool runs as
a job that turns the run red; a check whose result lands somewhere nobody looks
is not a check. The verdict is reproducible — scanner versions and rule set are
pinned — and every job proves it actually scanned something, so a green run
cannot be the silent result of an empty search space.

### Why this repository is public

It has to be. GitHub allows a private repository to share its workflows only
with other private repositories, and a public repository cannot call them at
all. Since the gates cover every repository, public ones included, the
definition has to live where every repository can reach it. Nothing here is
confidential: pinned scanner digests, a community rule set, and the logic that
decides what turns a run red.

## Highlights

| | |
|---|---|
| **One definition** | Callers reference `@main`; a change to the checks reaches every repository in one pull request. |
| **Red on a finding** | Semgrep and Gitleaks block on any finding, Trivy on HIGH and CRITICAL with a fix available. |
| **Nothing hidden** | Every finding is in the uploaded JSON report and the job summary; only what blocks is filtered. |
| **Unfixed CVEs wait, then block by themselves** | A vulnerability with no upstream fix is reported, not blocking — until a fix is published. |
| **No empty green** | Each job asserts a non-empty search space and fails when it scanned nothing. |
| **Exceptions expire** | `.trivyignore.yaml` entries and `.gitleaksignore` carry a mandatory expiry date. |
| **One required check** | The `gate` action collects every job of a `ci.yml` into one check named `gate`. |
| **Exact changelogs** | A trailer check, a generator and a release step give every tag its `CHANGELOG.md` section. |

## How it works

A calling repository references the reusable workflows; each tool is a job of
its own, and each job decides its verdict the same way:

```mermaid
flowchart LR
  caller["Calling repository: security.yml"] --> sec["reusable-security.yml"]
  caller -. "only if it ships images" .-> img["reusable-security-image.yml"]
  sec --> semgrep["semgrep"]
  sec --> trivyfs["trivy-fs"]
  sec --> gitleaks["gitleaks"]
  img --> trivyimg["trivy-image, one per image"]
  semgrep --> verdict{"Scanned anything?"}
  trivyfs --> verdict
  gitleaks --> verdict
  trivyimg --> verdict
  verdict -- "no" --> red["Run is red"]
  verdict -- "yes" --> blocking{"Blocking finding?"}
  blocking -- "yes" --> red
  blocking -- "no" --> green["Run is green, findings reported"]
```

For Trivy, "blocking" means a vulnerability at a blocking severity **with a fix
available**; for Semgrep and Gitleaks it means any finding.

## Quick start

Add a `.github/workflows/security.yml` to the calling repository:

```yaml
name: security

on:
  push:
    branches: [main]
  pull_request:
  schedule:
    - cron: "17 4 * * *"   # offset the minute per repository
  workflow_dispatch:

permissions:
  contents: read

jobs:
  security:
    uses: Kumbuka-ai/workflows/.github/workflows/reusable-security.yml@main

  # Only where the repository ships a container image.
  security-images:
    uses: Kumbuka-ai/workflows/.github/workflows/reusable-security-image.yml@main
    permissions:
      contents: read
      packages: read      # required: the called workflow cannot be granted
                          # a permission the caller does not hold
    with:
      image-targets: >-
        [{"name": "app", "context": ".", "file": "Dockerfile"}]
```

The daily `schedule` is not decoration. A repository nobody pushes to would
otherwise never learn that a new CVE was published — nor that a fix it has been
waiting for arrived.

## Reusable workflows

### `reusable-security.yml` — Semgrep, Trivy filesystem, Gitleaks

```yaml
jobs:
  security:
    uses: Kumbuka-ai/workflows/.github/workflows/reusable-security.yml@main
```

| Input | Type | Default | Meaning |
|---|---|---|---|
| `runs-on` | string | `ubuntu-latest` | Runner label for every job. Hosted by default on purpose: public repositories call this too, and a self-hosted default would hand a fork pull request a machine to run on. |
| `semgrep-workdir` | string | `.` | Directory Semgrep scans, relative to the workspace. |
| `trivy-severity` | string | `HIGH,CRITICAL` | Severities that turn the run red; everything below is reported only. |
| `trivy-skip-dirs` | string | `""` | Comma-separated globs Trivy does not scan, for vendored trees only. Write a full glob (`**/vendor/**`), not a bare name. |
| `gitleaks-history` | boolean | `true` | Also scan the full git history, not only the working tree. |

No secrets, no outputs. Workflow permission: `contents: read`.

| Job | Tool | What it scans | Report artefact |
|---|---|---|---|
| `semgrep (static analysis)` | Semgrep OSS via the [`semgrep-scan`](.github/actions/semgrep-scan/action.yml) action | source in `semgrep-workdir`, pinned `p/default` rules | `security-report-semgrep` |
| `trivy (dependencies and filesystem)` | Trivy `fs` with `vuln,misconfig,license` scanners, dev dependencies included | manifests, lockfiles, configuration | `security-report-trivy-fs` |
| `gitleaks (secrets)` | Gitleaks `dir` and, with history on, `git` | working tree and every commit | `security-report-gitleaks` |

### `reusable-security-image.yml` — Trivy on built images

```yaml
jobs:
  security-images:
    uses: Kumbuka-ai/workflows/.github/workflows/reusable-security-image.yml@main
    permissions:
      contents: read
      packages: read
    with:
      image-targets: >-
        [{"name": "app", "context": ".", "file": "Dockerfile", "build-args": ""}]
```

| Input | Type | Default | Meaning |
|---|---|---|---|
| `image-targets` | string (JSON array) | — (required) | One object per image the repository ships: `name`, and optionally `context` (default `.`), `file` (default `Dockerfile`), `build-args`. |
| `runs-on` | string | `ubuntu-latest` | Runner label, hosted by default for the same reason as above. |
| `trivy-severity` | string | `HIGH,CRITICAL` | Severities that turn the run red. |

No secrets, no outputs. The job needs `packages: read`, so the caller must
grant it. Each image is built for `linux/amd64` and loaded locally, never
pushed; the job's `GITHUB_TOKEN` is passed to the build as the BuildKit secrets
`gh_packages_token` and `npm_token`, for Dockerfiles that fetch packages from
GitHub Packages. The matrix runs with `fail-fast: false`, so one red image does
not hide the others.

It is a workflow of its own because a matrix built from an empty list is not an
empty matrix — GitHub refuses the workflow at startup. Repositories that ship no
image simply do not call it.

### `reusable-docs-fragment.yml` — documentation fragment (non-blocking)

At its release tag a module produces a documentation fragment — a Structurizr
workspace of the module plus its C4-PlantUML views — checks it against
[the schema](docs/docs-fragment.schema.json) and, with `publish: true`, pushes it
to GHCR as an OCI artefact named `ghcr.io/<owner>/<repository>-docs-fragment:<version>`.
The contract is in [docs/docs-fragment.md](docs/docs-fragment.md).

```yaml
  # NON-BLOCKING ON PURPOSE: let no job need this one, and leave it out of the
  # needs list of `gate`.
  docs-fragment:
    uses: Kumbuka-ai/workflows/.github/workflows/reusable-docs-fragment.yml@main
    if: startsWith(github.ref, 'refs/tags/')   # only where the file also runs on other events
    permissions:
      contents: read
      packages: write
    with:
      module: ${{ github.event.repository.name }}   # lower case
      version: ${{ github.ref_name }}
      publish: true
```

| Input | Type | Default | Meaning |
|---|---|---|---|
| `module` | string | — (required) | Module name, lower case (letters, digits, `.`, `_`, `-`); usually the repository name. |
| `version` | string | — (required) | The release tag (`vX.Y.Z` or `X.Y.Z`); becomes the artefact's tag. |
| `publish` | boolean | `false` | `true` pushes to GHCR; `false` produces, checks and keeps the fragment as a workflow artefact only. |
| `runs-on` | string | `ubuntu-latest` | Runner label. |
| `tools-ref` | string | `main` | Ref of this repository the scripts and schema are taken from. Callers leave it. |

| Output | Meaning |
|---|---|
| `checked` | `'true'` when the fragment was produced, passed the schema, was exported and kept; empty otherwise. (A failed non-blocking job reads `success`, so its result cannot say it.) |

A missing fragment is a finding, never a reason to hold a release. Both jobs
carry `continue-on-error` (GitHub refuses it on the calling job), no job should
`needs` the call, and it stays out of the `needs` of `gate`. The publish job
needs `packages: write`.

## Actions

Composite actions, callable on their own. Reference them by commit, as the
linked documentation does.

| Action | Purpose | Inputs | Outputs |
|---|---|---|---|
| [`gate`](.github/actions/gate/action.yml) | Fail unless every job in `toJSON(needs)` ended in `success` or `skipped`; name every job that did not. An empty `needs` is red. | `needs` (required) | — |
| [`pr-trailers`](.github/actions/pr-trailers/action.yml) | Fail unless the pull request description carries a well-formed `Worklist:` trailer; Dependabot is exempt. | `scope` (default `kumbuka`), `token` (default `github.token`) | — |
| [`changelog-generate`](.github/actions/changelog-generate/action.yml) | Generate a repository's `CHANGELOG.md` section for a target version. | `version`, `kind` (`internal` or `public`) required; `repository`, `ref`, `pins-ref`, `date`, `write` | `section-file` |
| [`changelog-release`](.github/actions/changelog-release/action.yml) | Fail unless `CHANGELOG.md` has a section for the tag; hand that section over as release notes. In a public repository, internal addresses in the section are red too. | `tag` (required), `changelog` (default `CHANGELOG.md`), `public` | `notes-file` |
| [`semgrep-scan`](.github/actions/semgrep-scan/action.yml) | Semgrep OSS against the pinned rules; fail on any finding or on zero files scanned. Used by `reusable-security.yml`. | `workdir` (default `.`), `report-path` (default `semgrep-report.json`) | `findings`, `scanned-files` |
| [`trivy-image-scan`](.github/actions/trivy-image-scan/action.yml) | Trivy on an image already in the local Docker daemon; fail on fixable findings. Uses a preloaded vulnerability database when one is fresh enough. Used by `reusable-security-image.yml`. | `image`, `name` required; `severity`, `db-seed-dir` (default `/opt/trivy-db`), `db-max-age-hours` (default `24`) | — |
| [`image-startfile-check`](.github/actions/image-startfile-check/action.yml) | Fail unless a built image contains a non-empty start file at the given path, before any later step reads the image. | `image`, `path` (anchored extended regex) | — |

### The required check: `gate`

Required checks are set per check name in the organisation's rulesets, and a
list of jobs cannot be kept right there: a job behind a paths filter or an
`if:` stays *expected* forever, and a new job is missing silently. So each
`ci.yml` carries one collecting job named `gate` that needs every other job and
calls the `gate` action; only `gate` is required. The job to paste and its
mandatory parts: [docs/gate-job.md](docs/gate-job.md).

### The changelog: trailers, generator, release step

Every release of every repository gets an exact `CHANGELOG.md` section. Three
parts carry it, described with their paste-ready calls in
[docs/changelog.md](docs/changelog.md):

- **the trailer check** `pr-trailers`: a pull request whose description has no
  `Worklist:` trailer naming a work item address, or a malformed one, is red;
  Dependabot is exempt. The exact trailer form is in
  [docs/changelog.md](docs/changelog.md#the-trailers);
- **the generator** [`scripts/changelog/generate.sh`](scripts/changelog/generate.sh)
  (also as the action `changelog-generate`): the section of a repository for a
  target version, from git alone — an internal table, or a public table of the
  pull requests without internal addresses (`--kind internal|public`);
- **the release step** `changelog-release`: a release whose tag has no section
  fails loud, and the section becomes the GitHub release's notes.

## What turns a run red

| Job | Checks | Blocks on |
|---|---|---|
| `semgrep` | static analysis, pinned `p/default` snapshot | any finding |
| `trivy-fs` | dependencies, filesystem, configuration, licences | HIGH and CRITICAL vulnerabilities **that have a fix** |
| `trivy-image` | the container image, including OS packages | HIGH and CRITICAL vulnerabilities **that have a fix** |
| `gitleaks` | secrets in the working tree and the full history | any finding |

Misconfiguration and licence results of `trivy-fs` are counted in the job
summary and kept in the report; they do not block.

### Only a fixable vulnerability blocks

A CVE upstream has not fixed is not a task, it is a state. Base images routinely
carry OS packages whose CVEs have no fixed version anywhere. Blocking on those
makes a job permanently red without a single action anyone could take — and a
gate that is red for reasons nobody can act on gets ignored.

**Nothing is hidden.** Every finding is in the report and the job summary. Unfixed
ones raise a warning with their count, and the log lists each of them with
package, installed version and CVE. Fixable ones each get an annotation naming
the package, the installed version and the versions that carry the fix.

The mechanism is the point: an unfixed CVE blocks nothing today, and **the
moment upstream publishes a fix it stops being unfixed and blocks by itself**.
Nobody has to notice, keep a list, or remember to look.

### Every job proves it looked at something

A scanner reporting "no findings" because it saw nothing is the main failure
mode of these tools, and it is indistinguishable from success. So each job
asserts a non-empty search space and fails when it is empty:

- Semgrep fails when it scanned 0 files;
- Gitleaks fails when it scanned 0 bytes of the working tree or 0 commits of the
  history, and when its log and its JSON report disagree on the number of leaks;
- `trivy-image` fails when it found 0 packages in the image;
- `trivy-fs` fails when manifests are present but 0 targets were resolved. A
  repository with no package manifest at all legitimately resolves zero targets;
  that is reported as a notice, not failed.

## Exceptions

Exceptions belong to the repository that carries the risk, in that repository's
own tool configuration — never in this repository, which must keep asking every
repository the same question.

**Trivy** reads a `.trivyignore.yaml` at the root of the calling repository:

```yaml
vulnerabilities:
  - id: CVE-0000-00000
    statement: >-
      Fixed upstream in x.y.z, but the version here is the one the base image
      ships. Adopting it means a new base image, not a change we can make.
    expired_at: 2026-12-31
```

**Gitleaks** reads a `.gitleaksignore`, which has no expiry of its own; the
workflow therefore requires a line `# EXPIRES: YYYY-MM-DD` in it, fails when the
line is missing, and fails again once the date has passed.

Three rules keep the register from becoming a place where problems go to be
forgotten:

1. **Never without a reason.** `statement` says why this cannot be fixed here.
2. **Never without an expiry.** When it passes, the entry stops suppressing and
   the run goes red again — forcing the decision to be taken a second time
   rather than lapse quietly.
3. **Never in this repository.** The register lives where the risk is carried.

## Pinning

| Tool | Version | Pin |
|---|---|---|
| Semgrep OSS | 1.178.0 | image digest |
| Trivy | 0.74.0 | image digest |
| Gitleaks | 8.30.1 | image digest |
| Semgrep rules | `p/default`, 1073 rules | snapshot in this tree |
| Third-party actions | `actions/checkout`, `actions/upload-artifact`, `docker/build-push-action`, … | commit SHA |

Digests rather than tags: a tag can be repointed at another build, and a scanner
that silently changes version silently changes its verdict. The Semgrep rules are
a snapshot rather than a registry reference for the same reason, plus one more —
a registry outage would turn a green run into a check that looked at nothing.

**Deliberately not pinned:** the Trivy vulnerability database, because a feed
that cannot learn about yesterday's CVE is worse than useless; and the `@main`
callers use for the reusable workflows, because what must not drift is the
*verdict*, while a change to the checks themselves has to reach every repository
at once.

<details>
<summary>Refreshing the Semgrep rules</summary>

```sh
curl -s https://semgrep.dev/c/p/default > .github/actions/semgrep-scan/rules/semgrep-p-default.yaml
```

Then restore the file's header. Review the diff — it is the verdict changing.

</details>

## Security overview

The `overview` workflow runs daily after the repositories have scanned and
collects every repository's gate results into one table, kept in a single
issue of this repository that is updated in place. It needs an organisation
secret `OVERVIEW_TOKEN` with `actions: read` and `contents: read`; without it the
workflow does nothing and says so in its summary. The same table can be produced
locally with nothing but an authenticated `gh` and `jq`:

```sh
scripts/security-overview.sh            # markdown to stdout
scripts/security-overview.sh --json     # raw data
```

## Development

The `self-test` workflow runs on every push to `main` and every pull request:
the shell test suites of the actions and the documentation fragment scripts,
`shellcheck` (v0.11.0) over every script, the `gate` action through five cases
and a live `needs`, a call of `reusable-docs-fragment.yml` exactly as a module
calls it — including a deliberately failing fragment that must block nothing —,
the changelog actions (`changelog-release` through its green and red cases,
`changelog-generate` on this repository's history) and the trailer check on the
pull request itself. `pr-trailers.yml` runs the trailer check as every other
repository runs it, as the check `trailers`, also when a description is edited.

The test suites are plain bash and run locally:

```sh
bash .github/actions/gate/tests/gate.test.sh
bash .github/actions/image-startfile-check/tests/check.test.sh   # needs Docker
bash .github/actions/trivy-image-scan/tests/db-seed.test.sh
bash scripts/changelog/tests/check-trailers.test.sh
bash scripts/changelog/tests/generate.test.sh
bash scripts/changelog/tests/release-section.test.sh
bash scripts/docs-fragment/tests/generate.test.sh                # needs yajsv
bash scripts/docs-fragment/tests/publish.test.sh                 # needs oras
```

`scripts/docs-fragment/install-tools.sh <dir>` installs `yajsv` and `oras`.

## Project layout

```text
.github/
  workflows/
    reusable-security.yml         Semgrep, Trivy filesystem, Gitleaks
    reusable-security-image.yml   Trivy on built images
    reusable-docs-fragment.yml    documentation fragment, non-blocking
    overview.yml                  daily table of every repository's gates
    self-test.yml                 this repository's own CI
    pr-trailers.yml               the trailer check of this repository's pull requests
  pull_request_template.md        the description, ending with its trailers
  actions/
    gate/  pr-trailers/  changelog-generate/  changelog-release/
    semgrep-scan/  trivy-image-scan/  image-startfile-check/
docs/
  gate-job.md                     the required gate job to paste
  changelog.md                    trailers, generator, release step
  docs-fragment.md                fragment contract
  docs-fragment.schema.json       fragment schema
scripts/
  changelog/                      generator, trailer check, release section
  docs-fragment/                  generate, export, publish
  security-overview.sh            the overview, locally
```

## Part of Kumbuka

| Repository | What it is |
|---|---|
| [kumbuka](https://github.com/Kumbuka-ai/kumbuka) | Start here: what Kumbuka is, its concepts and documentation |
| [kumbuka-server](https://github.com/Kumbuka-ai/kumbuka-server) | The core management service: scopes, members, settings and the tenancy directory |
| [kumbuka-memory](https://github.com/Kumbuka-ai/kumbuka-memory) | Memory service: curated rules, decisions and conventions |
| [kumbuka-dispatch](https://github.com/Kumbuka-ai/kumbuka-dispatch) | Dispatch service: commissioned work and its returns |
| [kumbuka-worklist](https://github.com/Kumbuka-ai/kumbuka-worklist) | Worklist service: the inventory of what is to be done |
| [kumbuka-documents](https://github.com/Kumbuka-ai/kumbuka-documents) | Documents service: documents filed in the folders of a scope |
| [kumbuka-guards](https://github.com/Kumbuka-ai/kumbuka-guards) | Conformance kit: one set of guards run against every service |
| [kumbuka-designsystem](https://github.com/Kumbuka-ai/kumbuka-designsystem) | Design tokens, components and rules for the Kumbuka interfaces |
| [cimd-proxy](https://github.com/Kumbuka-ai/cimd-proxy) | OAuth 2.1 server that lets MCP clients connect by URL alone |
| [workflows](https://github.com/Kumbuka-ai/workflows) **(this repository)** | Shared CI security gates, the required `gate` check and the changelog tooling, as reusable GitHub workflows and actions |

## License

This repository is published so that other repositories can call its workflows.
It carries no open-source licence: all rights are reserved, and each file says
so in its header.

© 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert

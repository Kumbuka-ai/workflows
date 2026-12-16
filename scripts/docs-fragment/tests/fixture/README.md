<!--
Copyright (c) 2026 JBAConsult - Architekturberatung Johannes Bayer-Albert
SPDX-License-Identifier: Apache-2.0
-->
# Fixture of the docs-fragment tests

A small Maven reactor with a Dockerfile, copied into a fresh git repository by
`../generate.test.sh` and `../publish.test.sh`. Nothing here is ever built. This
file is tracked but is no build manifest, so it must not appear in the
fragment's build structure.

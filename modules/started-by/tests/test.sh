#!/bin/bash
# The started-by module's tests: which session started which, each family together in the list, folding, the count's
# words, ended helpers and the rows made for them, a family as it's drawn and the presses on it (page-cases.js, run
# with macOS's jsc in UTC, compared with page.expected.txt).
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#
# Prints the difference and exits 1 if anything changed.
#   modules/started-by/tests/test.sh            run and compare
#   modules/started-by/tests/test.sh --update   run and save the output as the new expected (after a change you meant)
cd "$(dirname "$0")/../../.." || exit 1
. tests/sandboxed.sh "$@"
HERE=modules/started-by/tests
. tests/lib.sh
. tests/compare.sh

page=$(page_cases "$HERE/page-cases.js") || { echo "$page"; exit 1; }
compare "Main sessions and what they start" "$HERE/page.expected.txt" "$page" "${1:-}"

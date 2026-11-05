#!/usr/bin/env bash
# Run every launcher check without a Docker daemon. See AGENTS.md Validation.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT"

SHELL_FILES=(
    bootstrap
    oc
    pi
    tests/test_bootstrap.sh
    tests/test_oc.sh
    tests/test_pi.sh
    tests/test_runtime_paths.sh
    tests/test_git_identity.sh
    tests/test_oc_view.sh
    tests/test_oc_pick.sh
    tests/run_all.sh
    tools/git/git-identity
    tools/view/oc-pick
)

printf '== tests/test_runtime_paths.sh ==\n'
bash tests/test_runtime_paths.sh

printf '== tests/test_bootstrap.sh ==\n'
bash tests/test_bootstrap.sh

printf '== tests/test_oc.sh ==\n'
bash tests/test_oc.sh

printf '== tests/test_oc_view.sh ==\n'
bash tests/test_oc_view.sh

printf '== tests/test_oc_pick.sh ==\n'
bash tests/test_oc_pick.sh

printf '== tests/test_pi.sh ==\n'
bash tests/test_pi.sh

printf '== tests/test_git_identity.sh ==\n'
bash tests/test_git_identity.sh

printf '== bash -n ==\n'
bash -n "${SHELL_FILES[@]}"

printf '== git diff --check ==\n'
git diff --check

printf '\nAll checks passed\n'

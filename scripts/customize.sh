#!/usr/bin/env bash
set +x
set -euo pipefail
: "${CUSTOMIZE_SCRIPT:?Set the fixed KV bootstrap Secret}"
umask 077
export SOURCE="$GITHUB_WORKSPACE/source"
export IMMICH_TEST_CONTEXT="$GITHUB_WORKSPACE/.private-tests"
bootstrap=$(mktemp "${RUNNER_TEMP:-/tmp}/immich-bootstrap.XXXXXX")
trap 'rm -f "$bootstrap"' EXIT
printf '%s\n' "$CUSTOMIZE_SCRIPT" > "$bootstrap"
unset CUSTOMIZE_SCRIPT
bash "$bootstrap"
test -f "$IMMICH_TEST_CONTEXT/privacy.cjs"

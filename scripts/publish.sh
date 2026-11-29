#!/usr/bin/env bash
set +x
set -euo pipefail
component=${1:?component}
case "$component" in server|machine-learning) ;; *) exit 1 ;; esac
image=$(cat "dist/$component-tag.txt")
: "${GH_TOKEN:?Missing workflow package token}"
export DOCKER_CONFIG="$RUNNER_TEMP/immich-registry"
install -d -m 700 "$DOCKER_CONFIG"
trap 'docker logout ghcr.io >/dev/null 2>&1 || true; rm -rf "$DOCKER_CONFIG"' EXIT
printf '%s' "$GH_TOKEN" | docker login ghcr.io --username "$GITHUB_ACTOR" --password-stdin
unset GH_TOKEN
docker push "$image"
docker buildx imagetools inspect "$image" --format '{{json .Manifest}}' > "dist/$component-manifest.json"
digest=$(jq -er '.digest | select(test("^sha256:[0-9a-f]{64}$"))' "dist/$component-manifest.json")
printf '%s@%s\n' "${image%:*}" "$digest" > "dist/$component-pinned.txt"
printf '%s\n' "$image" "$digest" >> "$GITHUB_STEP_SUMMARY"

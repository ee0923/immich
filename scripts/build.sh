#!/usr/bin/env bash
set -euo pipefail
component=${1:?component}
case "$component" in server) context=source ;; machine-learning) context=source/machine-learning ;; *) exit 1 ;; esac
version=$(jq -er '.tag | ltrimstr("v")' sources.lock.json)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][A-Za-z0-9.-]+)?$ ]]
patch_commit=$(jq -er .kit_commit patch-build.json)
[[ "$patch_commit" =~ ^[0-9a-f]{40}$ ]]
tag="$version"
owner=${GITHUB_REPOSITORY_OWNER,,}
image="ghcr.io/$owner/immich-$component:$tag"
commit=$(jq -er .commit sources.lock.json)
mkdir -p dist
printf '[worker.oci]\n  max-parallelism = 1\n' > "$RUNNER_TEMP/buildkitd.toml"
docker buildx create --name immich --driver docker-container --use \
  --buildkitd-config "$RUNNER_TEMP/buildkitd.toml" --bootstrap
docker buildx build --builder immich --platform linux/amd64 --load --progress plain \
  --build-arg DEVICE=cpu --build-arg "BUILD_SOURCE_REF=v$version" --build-arg "BUILD_SOURCE_COMMIT=$commit" \
  --label "io.immich.patch.commit=$patch_commit" \
  --label "org.opencontainers.image.source=https://github.com/$GITHUB_REPOSITORY" \
  --label "org.opencontainers.image.revision=$GITHUB_SHA" \
  --label "io.immich.upstream.commit=$commit" \
  --label "io.immich.customization.sha256=$(cat customize.sha256)" \
  --label "io.immich.build.run=$GITHUB_RUN_ID/$GITHUB_RUN_ATTEMPT" \
  -f "source/$component/Dockerfile" -t "$image" "$context"
bash scripts/smoke.sh "$component" "$image"
docker image inspect "$image" > "dist/$component-image.json"
cp patch-build.json dist/patch-build.json
printf '%s\n' "$image" > "dist/$component-tag.txt"
printf 'image=%s\n' "$image" >> "$GITHUB_OUTPUT"

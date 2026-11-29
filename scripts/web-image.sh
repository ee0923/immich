#!/usr/bin/env bash
set -euo pipefail
manifest=web-image.json
base=$(jq -er .base_image "$manifest")
asset=$(jq -er .artifact "$manifest")
release=$(jq -er .release "$manifest")
sha=$(jq -er .sha256 "$manifest")
commit=$(jq -er .kit_commit "$manifest")
patch=$(jq -er .patch_sha256 "$manifest")
image=$(jq -er .image "$manifest")
[[ "$base" =~ ^ghcr.io/ee0923/immich-server@sha256:[a-f0-9]{64}$ ]]
[[ "$sha" =~ ^[a-f0-9]{64}$ && "$patch" =~ ^[a-f0-9]{64}$ && "$commit" =~ ^[a-f0-9]{40}$ ]]
[[ "$asset" =~ ^immich-web-[a-zA-Z0-9.-]+\.tar\.gz$ ]]
[[ "$image" =~ ^ghcr.io/ee0923/immich-server:[a-zA-Z0-9.-]+$ ]]
mkdir -p web-context dist
gh release download "$release" --repo "$GITHUB_REPOSITORY" --pattern "$asset" --dir web-context
printf '%s  %s\n' "$sha" "web-context/$asset" | sha256sum --check --strict
python3 - "web-context/$asset" <<'PY'
import sys, tarfile
from pathlib import PurePosixPath
with tarfile.open(sys.argv[1]) as archive:
    for member in archive.getmembers():
        path = PurePosixPath(member.name)
        if path.is_absolute() or '..' in path.parts or path.parts[0] != 'build' or not (member.isfile() or member.isdir()):
            raise SystemExit('Unexpected Web archive entry')
    archive.extractall('web-context', filter='data')
PY
test -s web-context/build/index.html
test -s web-context/build/.csp.json
docker build --network none --file web-image.Dockerfile \
  --build-arg "BASE_IMAGE=$base" --build-arg "WEB_SHA256=$sha" \
  --build-arg "WEB_COMMIT=$commit" --build-arg "WEB_PATCH_SHA256=$patch" \
  --tag "$image" web-context
docker run --rm --network none --entrypoint sh "$image" -c 'test -s /build/www/index.html && test -s /build/www/.csp.json'
docker image inspect "$image" --format '{{json .Config.Labels}}' > dist/web-labels.json
cp "$manifest" dist/web-image.json
printf '%s\n' "$image" > dist/server-tag.txt

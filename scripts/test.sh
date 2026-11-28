#!/usr/bin/env bash
set -euo pipefail
node_image=$(jq -er .test_images.node sources.lock.json)
python_image=$(jq -er .test_images.python sources.lock.json)
docker build --build-arg "NODE_IMAGE=$node_image" -t immich-regression .private-tests
docker run --rm --network none --memory 512m --cpus 2 immich-regression
docker run --rm --network none --memory 128m --cpus 1 \
  -v "$PWD/.private-tests:/tests:ro" --entrypoint python "$python_image" /tests/privacy.py

#!/usr/bin/env bash
set +x
set -euo pipefail
phase=${1:-all}
case "$phase" in all|toolchain|compile|package) ;; *) exit 1 ;; esac
if [[ "$phase" == all || "$phase" == toolchain ]]; then
# A small explicit context prevents source, KV payloads or signing files entering toolchain layers.
context=$(mktemp -d)
trap 'rm -rf "$context"' EXIT
cp android.Dockerfile "$context/Dockerfile"
docker build --progress plain -t immich-android-toolchain "$context"
docker run --rm --network none --memory 512m --cpus 1 -v "$PWD/scripts:/kit:ro" \
  immich-android-toolchain python3 /kit/android-signing-test.py
fi
mkdir -p .android-output dist
chmod 700 .android-output dist
if [[ "$phase" == all || "$phase" == compile ]]; then
docker run --rm --memory 6g --cpus 4 \
  -v "$PWD/source:/source" -v "$PWD/scripts:/kit:ro" -v "$PWD/.android-output:/output" \
  immich-android-toolchain bash /kit/android-build.sh
fi
if [[ "$phase" == all || "$phase" == package ]]; then
# Signing is isolated from dependency downloads and has no network access.
docker run --rm --network none --memory 1g --cpus 2 \
  -v "$PWD/scripts:/kit:ro" -v "$PWD/.android-output:/input:ro" -v "$PWD/dist:/output" \
  -v "$RUNNER_TEMP/immich-android-signing:/signing:ro" \
  -v "$PWD/android-certificate.sha256:/certificate.sha256:ro" \
  -v "$PWD/sources.lock.json:/lock.json:ro" \
  immich-android-toolchain python3 /kit/android-package.py
python3 - <<'META'
import hashlib,json,os
from pathlib import Path
root=Path('dist');lock=json.loads(Path('sources.lock.json').read_text())
record={'upstream':lock['commit'],'workflow_commit':os.environ['GITHUB_SHA'],
 'run_id':os.environ['GITHUB_RUN_ID'],'attempt':os.environ['GITHUB_RUN_ATTEMPT'],
 'customization_sha256':Path('customize.sha256').read_text().strip(),
 'patch_commit':json.loads(Path('patch-build.json').read_text())['kit_commit'],
 'certificate_sha256':Path('android-certificate.sha256').read_text().strip(),
 'android':lock['android'],'artifacts':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(root.glob('*.apk'))}}
(root/'build.json').write_text(json.dumps(record,indent=2)+'\n')
(root/'SHA256SUMS').write_text(''.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n' for p in sorted(root.iterdir()) if p.name!='SHA256SUMS'))
META
fi

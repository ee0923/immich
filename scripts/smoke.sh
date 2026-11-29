#!/usr/bin/env bash
set -euo pipefail
component=${1:?component}
image=${2:?image}
case "$component" in
  server)
    docker run --rm --network none --memory 512m --cpus 1 --entrypoint node "$image" --input-type=module -e '
      import assert from "node:assert/strict";
      import {createRequire} from "node:module";
      import {applyPrivacyPolicy} from "./server/dist/utils/privacy.js";
      import {getUploadDeviceMetadata} from "./server/dist/utils/upload-device.js";
      import {readFileSync} from "node:fs";
      const require=createRequire(import.meta.url);
      assert.ok(require("./server/node_modules/sharp").versions.vips);
      const config={newVersionCheck:{enabled:true},map:{enabled:true,lightStyle:"https://tiles.immich.cloud/style.json",darkStyle:"https://tiles.immich.cloud/style.json"}};
      applyPrivacyPolicy(config);
      assert.equal(config.newVersionCheck.enabled,false);
      assert.equal(config.map.enabled,false);
      assert.equal(getUploadDeviceMetadata({deviceType:"PJZ110",deviceOS:"Android"}).value.deviceType,"PJZ110");
      assert.ok(readFileSync("./server/dist/services/asset-media.service.js","utf8").includes("getUploadDevice"));
      console.log("PASS: compiled server policy and native image library");'
    ;;
  machine-learning)
    docker run --rm --network none --memory 768m --cpus 1 --entrypoint python "$image" -c '
import os
import immich_ml
import onnxruntime
assert all(os.environ[x] == "1" for x in ("ORT_DISABLE_TELEMETRY", "HF_HUB_DISABLE_TELEMETRY", "DO_NOT_TRACK"))
assert "CPUExecutionProvider" in onnxruntime.get_available_providers()
print("PASS: ML initialization, telemetry policy and CPU runtime")'
    ;;
  *) exit 1 ;;
esac

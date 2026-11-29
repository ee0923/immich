#!/usr/bin/env bash
set -euo pipefail
cd /source
# Follow the locked upstream code generation order; no signing files are mounted here.
(cd open-api && bash bin/generate-dart-sdk.sh)
cd mobile
flutter pub get --enforce-lockfile
python3 scripts/private_downloader.py
node scripts/build_runner_patch.mjs
(cd ../native/native_core && cargo build --locked -p native_core_ffi && flutter pub get && dart run ffigen --config ffigen.yaml)
dart run drift_dev make-migrations
dart run drift_dev schema generate --data-classes --companions drift_schemas/main/ test/drift/main/generated/
dart run build_runner build
for spec in pigeon/*.dart; do dart run pigeon --input "$spec"; done
dart run easy_localization:generate -S ../i18n
dart run bin/generate_keys.dart
flutter test test/privacy test/services/immich_logger.service_test.dart test/modules/utils/version_compatibility_test.dart
# Require the same regression to reject the original logging implementation.
cp lib/domain/services/log.service.dart /tmp/patched-log.dart
git -c safe.directory=/source show HEAD:mobile/lib/domain/services/log.service.dart > lib/domain/services/log.service.dart
if flutter test test/privacy/log_policy_test.dart > /tmp/negative-control.log 2>&1; then
  cp /tmp/patched-log.dart lib/domain/services/log.service.dart
  echo 'Original source unexpectedly passed the logging regression' >&2; exit 1
fi
cp /tmp/patched-log.dart lib/domain/services/log.service.dart
python3 - <<'CHECK'
from pathlib import Path
s=Path('/tmp/negative-control.log').read_text()
assert 'Application diagnostic' in s and 'SECRET-url' in s, 'Negative control must fail on leaked diagnostic content'
print('Original-source logging negative control rejected as expected')
CHECK
# Keep the upstream version code for every ABI instead of Flutter's split-APK offset.
# Bound Gradle workers and heap on hosted runners.
printf '\nforce-version-code-ignoring-abi=true\norg.gradle.jvmargs=-Xmx3072M\norg.gradle.workers.max=2\norg.gradle.parallel=false\n' >> android/gradle.properties
# Flutter tests/pub get register dev plugins; release Gradle deliberately excludes them.
# Refresh release-mode registration explicitly before --no-pub (flutter/flutter#169336).
cp pubspec.lock /tmp/immich-mobile-pubspec.lock
flutter build apk --config-only --release --split-per-abi --target-platform android-arm,android-arm64,android-x64
cmp pubspec.lock /tmp/immich-mobile-pubspec.lock
python3 scripts/private_downloader.py
python3 - <<'PLUGINS'
from pathlib import Path
s=Path('android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java').read_text()
assert 'IntegrationTestPlugin' not in s, 'Release registration contains a development-only plugin'
assert 'com.bbflight.background_downloader.BDPlugin' in s and 'HomeWidgetPlugin' in s, 'Production plugins missing'
print('Release plugin registration verified')
PLUGINS
flutter build apk --no-pub --release --split-per-abi --target-platform android-arm,android-arm64,android-x64
(cd android && ./gradlew :app:testReleaseUnitTest --no-daemon --max-workers=2 -Ptarget-platform=android-arm,android-arm64,android-x64)
python3 - <<'NATIVE_TESTS'
from pathlib import Path
import xml.etree.ElementTree as ET
reports=list(Path('build/app/test-results/testReleaseUnitTest').glob('TEST-app.alextran.immich.core.*Test.xml'))
assert len(reports) >= 3, 'Native privacy test reports missing'
count=0
for report in reports:
    suite=ET.parse(report).getroot()
    assert int(suite.get('failures',0)) == 0 and int(suite.get('errors',0)) == 0
    count += int(suite.get('tests',0))
assert count >= 6
print('Native privacy tests passed:', count)
NATIVE_TESTS
mkdir -p /output
cp build/app/outputs/flutter-apk/app-*-release.apk /output/

#!/usr/bin/env python3
"""Exercise the real signing helper with a disposable key, including the prior failure."""
from pathlib import Path
import runpy
import subprocess
import tempfile
import zipfile

tool = Path('/opt/android-sdk/build-tools/36.0.0/apksigner')
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    password = root / 'password.txt'
    password.write_text('fixture-only-password\n')
    store = root / 'key.p12'
    subprocess.run(['keytool', '-genkeypair', '-alias', 'immich', '-keyalg', 'RSA', '-keysize', '2048',
                    '-storetype', 'PKCS12', '-keystore', str(store), '-storepass:file', str(password),
                    '-dname', 'CN=Fixture', '-validity', '1'], check=True, capture_output=True)
    apk = root / 'fixture.apk'
    with zipfile.ZipFile(apk, 'w') as archive:
        archive.writestr('AndroidManifest.xml', b'fixture')
        archive.writestr('classes.dex', b'fixture')
    bad = subprocess.run([str(tool), 'sign', '--min-sdk-version', '26', '--ks', str(store), '--ks-type', 'PKCS12',
                          '--ks-key-alias', 'immich', '--ks-pass', 'file:' + str(password),
                          '--key-pass', 'file:' + str(password), str(apk)], capture_output=True, text=True)
    assert bad.returncode != 0 and 'end of file reached' in bad.stderr
    runpy.run_path('/kit/android-signing.py')['sign'](tool, apk, store, password, min_sdk=26)
    subprocess.run([str(tool), 'verify', '--min-sdk-version', '26', '--verbose', str(apk)], check=True)
print('PKCS12 password regression passed; original argument combination rejected')

#!/usr/bin/env python3
"""Sign offline, then verify final identity, ABIs, alignment and packaged backup policy."""
import base64, hashlib, json, re, runpy, subprocess, zipfile
from pathlib import Path

sdk=Path('/opt/android-sdk/build-tools/36.0.0')
lock=json.loads(Path('/lock.json').read_text())['android']
pin=Path('/certificate.sha256').read_text().strip()
assert re.fullmatch('[0-9a-f]{64}',pin)
backup=runpy.run_path('/kit/android-backup.py')
for abi in lock['abis']:
    src=Path('/input')/f'app-{abi}-release.apk'
    target=Path('/output')/f'immich-{lock["version_name"]}-{abi}.apk'
    subprocess.run([str(sdk/'zipalign'),'-P','16','-f','4',str(src),str(target)],check=True)
    runpy.run_path('/kit/android-signing.py')['sign'](sdk/'apksigner', target, '/signing/release.p12', '/signing/password.txt')
    cert=subprocess.check_output([str(sdk/'apksigner'),'verify','--verbose','--print-certs-pem',str(target)],text=True)
    blocks=re.findall(r'-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----',cert,re.S)
    assert {hashlib.sha256(base64.b64decode(''.join(v.split()),validate=True)).hexdigest() for v in blocks}=={pin}, 'Unexpected signer'
    subprocess.run([str(sdk/'zipalign'),'-c','-P','16','4',str(target)],check=True)
    badging=subprocess.check_output([str(sdk/'aapt2'),'dump','badging',str(target)],text=True)
    identity=next((line for line in badging.splitlines() if line.startswith('package: ')), '')
    print('Packaged identity:', identity, flush=True)
    assert f"package: name='{lock['application_id']}' versionCode='{lock['version_code']}' versionName='{lock['version_name']}'" in identity, identity
    assert 'application-debuggable' not in badging
    manifest=subprocess.check_output([str(sdk/'aapt2'),'dump','xmltree','--file','AndroidManifest.xml',str(target)],text=True)
    assert re.search(r'android:allowBackup[^\n=]*=\s*(?:false\b|\(type 0x12\)0x0\b)',manifest), 'Backup enabled'
    backup['verify_backup_rules'](str(sdk/'aapt2'),target,manifest)
    backup['verify_legacy_rules'](str(sdk/'aapt2'),target,manifest)
    with zipfile.ZipFile(target) as archive:
        names=archive.namelist()
        assert {name.split('/')[1] for name in names if name.startswith('lib/')}=={abi}
        for library in ['libapp.so','libflutter.so','libnative_core_ffi.so']:
            assert f'lib/{abi}/{library}' in names, f'Missing {library}'
        assert not any(name.endswith(('.p12','.jks','.pem','key.properties')) for name in names)
    target.with_suffix('.apk.idsig').unlink(missing_ok=True)
    print('Verified:',target.name,lock['application_id'],pin)

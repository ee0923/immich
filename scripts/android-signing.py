"""Sign with the fixed PKCS12 key; its key password equals the store password."""
import subprocess


def sign(tool, apk, store, password_file, min_sdk=None):
    # apksigner consumes lines sequentially when two password options use one file.
    # With PKCS12, omit --key-pass so it reuses the already-read store password.
    args = [str(tool), 'sign', '--ks', str(store), '--ks-type', 'PKCS12',
            '--ks-key-alias', 'immich', '--ks-pass', 'file:' + str(password_file)]
    if min_sdk is not None:
        args.extend(['--min-sdk-version', str(min_sdk)])
    subprocess.run([*args, str(apk)], check=True)

"""Sign and inspect the ARM64 TV2 release before publishing artifacts."""

import base64
import tempfile
import hashlib
import json
import os
from pathlib import Path
import re
import ssl
import subprocess
from xml.etree import ElementTree as ET
from zipfile import ZipFile


ANDROID = '{http://schemas.android.com/apk/res/android}'
PACKAGE = 'com.example.piliplus.tv2'
# ELF class (32 / 64 bit), e_machine (ARM / AArch64 / AMD64).
ARCH = {'armeabi-v7a': (1, 40), 'arm64-v8a': (2, 183), 'x86_64': (2, 62)}


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def check_manifest(xml):
    root = ET.fromstring(xml)
    require(root.get('package') == PACKAGE, 'Unexpected TV2 application ID')
    sdk = root.find('uses-sdk')
    minimum = int(sdk.attrib[ANDROID + 'minSdkVersion'])
    target = int(sdk.attrib[ANDROID + 'targetSdkVersion'])
    require(0 < minimum <= target == 37, 'Unexpected SDK range')
    features = {f.get(ANDROID + 'name'): f.get(ANDROID + 'required')
                for f in root.findall('uses-feature')}
    for feature in ('android.software.leanback', 'android.hardware.touchscreen'):
        require(features.get(feature) == 'false', f'{feature} must be optional')
    app = root.find('application')
    require(app.get(ANDROID + 'banner', '').startswith('@'), 'Missing TV banner')
    activities = [a for a in app.findall('activity')
                  if a.get(ANDROID + 'name') == 'com.example.piliplus.MainActivity']
    require(len(activities) == 1, 'Missing MainActivity in original namespace')
    main = activities[0]
    require(main.get(ANDROID + 'exported') == 'true', 'MainActivity is private')
    launchers = set()
    for intent in main.findall('intent-filter'):
        if any(a.get(ANDROID + 'name') == 'android.intent.action.MAIN'
               for a in intent.findall('action')):
            launchers.update(c.get(ANDROID + 'name') for c in intent.findall('category'))
    for suffix in ('LAUNCHER', 'LEANBACK_LAUNCHER'):
        require('android.intent.category.' + suffix in launchers, f'Missing {suffix}')
    authorities = [p.get(ANDROID + 'authorities') for p in app.findall('provider')]
    require(PACKAGE + '.MTDataFilesProvider' in authorities, 'Missing TV2 file provider')
    require(all(a and a.startswith(PACKAGE + '.') for a in authorities),
            f'Inspect shared provider names before installation: {authorities}')
    return dict(package=PACKAGE, minSdk=minimum, targetSdk=target,
                versionCode=root.get(ANDROID + 'versionCode'),
                versionName=root.get(ANDROID + 'versionName'),
                launchers=sorted(launchers), banner=app.get(ANDROID + 'banner'),
                providers=sorted(authorities))


def check_libs(apk, abi):
    with ZipFile(apk) as z:
        libs = [p for p in z.namelist() if p.startswith('lib/') and p.endswith('.so')]
        for name in ('libapp.so', 'libflutter.so', 'libmpv.so'):
            require(f'lib/{abi}/{name}' in libs, f'Missing {abi}/{name}')
        for path in libs:
            require(path.split('/')[1] == abi, f'Wrong ABI directory: {path}')
            with z.open(path) as stream:
                header = stream.read(20)
            require(header[:4] == b'\x7fELF' and header[5] == 1 and
                    (header[4], int.from_bytes(header[18:20], 'little')) == ARCH[abi],
                    f'Wrong ELF architecture: {path}')
        return len(libs)


def signer_sha256(signer, apk):
    # Verify the APK first. Hash the DER certificate rather than parsing
    # human-readable signer labels, which vary across build-tools versions.
    result = subprocess.check_output(
        [signer, 'verify', '--print-certs', '--print-certs-pem', apk], text=True)
    certs = re.findall(r'-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----',
                       result, re.S)
    require(len(certs) == 1, f'Expected one signer certificate for {apk}, got {len(certs)}')
    return hashlib.sha256(ssl.PEM_cert_to_DER_cert(certs[0])).hexdigest()


def main():
    tools = Path(os.environ['ANDROID_HOME']) / 'build-tools/37.0.0'
    signer = str(tools / 'apksigner')
    apk = Path('build/app/outputs/flutter-apk/app-arm64-v8a-release.apk')
    out = Path('tv2-release')
    out.mkdir(exist_ok=False)
    dest = out / 'PiliPlus-TV2-arm64-v8a.apk'
    expected = '5a99858f39626e60b1cd52c42605267a1bd5b730c7de744b4a2265adf0d050eb'
    with tempfile.TemporaryDirectory() as directory:
        key, cert = Path(directory) / 'signing.pk8', Path(directory) / 'signing.crt'
        for name, path in [('ANDROID_TV2_KEY_BASE64', key), ('ANDROID_TV2_CERT_BASE64', cert)]:
            path.write_bytes(base64.b64decode(os.environ[name], validate=True))
            path.chmod(0o600)
        certificate = subprocess.check_output(['openssl', 'x509', '-in', str(cert), '-outform', 'DER'])
        require(hashlib.sha256(certificate).hexdigest() == expected, 'Unexpected TV2 certificate')
        subprocess.run([signer, 'sign', '--key', str(key), '--cert', str(cert),
                        '--v4-signing-enabled', 'false', '--out', str(dest), str(apk)], check=True)
    require(signer_sha256(signer, dest) == expected, 'TV2 signer mismatch')
    signatures = subprocess.check_output([signer, 'verify', '--verbose', dest], text=True)
    for scheme in ('v2', 'v3'):
        require(re.search(rf'Verified using {scheme} scheme .*: true', signatures), f'Missing {scheme} signature')
    subprocess.run([str(tools / 'zipalign'), '-c', '-P', '16', '4', dest], check=True)
    xml = subprocess.check_output(['apkanalyzer', 'manifest', 'print', dest])
    info = check_manifest(xml)
    require(int(info['versionCode']) == int(os.environ['TV2_VERSION_CODE']) > 5794, 'Version must update existing TV2')
    require(info['versionName'] == '2.2.2-remote-ui' and info['minSdk'] == 24, 'Unexpected TV2 version or minSdk')
    require(check_libs(dest, 'arm64-v8a') == 8, 'Unexpected ARM64 libraries')
    require(ET.fromstring(xml).find('application').get(ANDROID + 'debuggable', 'false') == 'false', 'Debuggable release')
    with ZipFile(dest) as archive:
        require(archive.testzip() is None and archive.read('classes.dex').startswith(b'dex\n'), 'Invalid APK payload')
    digest = hashlib.sha256(dest.read_bytes()).hexdigest()
    info.update(signerSHA256=expected, nativeLibraries=8, sha256=digest, signatures=['v2', 'v3'],
                sourceCommit=os.environ['GITHUB_SHA'], runId=os.environ['GITHUB_RUN_ID'])
    (out / 'arm64-v8a-manifest.xml').write_bytes(xml)
    (out / 'verification.json').write_text(json.dumps(info, indent=2) + '\n')
    (out / 'SHA256SUMS').write_text(f'{digest}  {dest.name}\n')
    subprocess.run(['sha256sum', '--check', 'SHA256SUMS'], cwd=out, check=True)
    print(json.dumps(info, indent=2))


if __name__ == '__main__':
    main()

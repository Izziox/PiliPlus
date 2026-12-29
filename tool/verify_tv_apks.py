"""Check the packaged TV trial before publishing any build artifacts."""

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
PACKAGE = 'com.example.piliplus.dev'
# ELF class (32 / 64 bit), e_machine (ARM / AArch64 / AMD64).
ARCH = {'armeabi-v7a': (1, 40), 'arm64-v8a': (2, 183), 'x86_64': (2, 62)}


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def check_manifest(xml):
    root = ET.fromstring(xml)
    require(root.get('package') == PACKAGE, 'Not a dev application ID')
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
    require(PACKAGE + '.MTDataFilesProvider' in authorities, 'Missing dev file provider')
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
    signer = Path(os.environ['ANDROID_HOME']) / 'build-tools/37.0.0/apksigner'
    source = Path('build/app/outputs/flutter-apk')
    out = Path('tv-trial')
    out.mkdir(exist_ok=False)
    reports, sums = {}, []
    for abi in ARCH:
        apk = source / f'app-{abi}-release.apk'
        fingerprint = signer_sha256(signer, apk)
        xml = subprocess.check_output(['apkanalyzer', 'manifest', 'print', apk])
        info = check_manifest(xml)
        info.update(signerSHA256=fingerprint, nativeLibraries=check_libs(apk, abi))
        with apk.open('rb') as stream:
            digest = hashlib.file_digest(stream, 'sha256').hexdigest()
        dest = out / f'PiliPlus-TV-dev-{abi}.apk'
        apk.rename(dest)
        (out / f'{abi}-manifest.xml').write_bytes(xml)
        sums.append(f'{digest}  {dest.name}\n')
        reports[abi] = dict(**info, sha256=digest)
    for field in ('versionCode', 'versionName', 'minSdk', 'signerSHA256'):
        require(len({r[field] for r in reports.values()}) == 1, f'Inconsistent {field}')
    (out / 'SHA256SUMS').write_text(''.join(sums))
    (out / 'verification.json').write_text(json.dumps(reports, indent=2) + '\n')
    subprocess.run(['sha256sum', '--check', 'SHA256SUMS'], cwd=out, check=True)


if __name__ == '__main__':
    main()

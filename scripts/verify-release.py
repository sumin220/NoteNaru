#!/usr/bin/env python3
import hashlib
import json
import os
from pathlib import Path
import subprocess
import zipfile
from release_checks import check_archive

root = Path(__file__).resolve().parents[1]
os.chdir(root)
subprocess.run(['python3', 'scripts/verify-release-storage.py'], check=True)
p = root / '.release-private'
aab = p / 'NoteNaru-release.aab'
def run(args):
    return subprocess.check_output(args, stderr=subprocess.STDOUT, text=True)
bt = ['java', '-jar', str(p / 'bundletool.jar')]
assert '1.18.2' in run(bt + ['version'])
config = run(bt + ['dump', 'config', '--bundle=' + str(aab)])
assert 'PAGE_ALIGNMENT_16K' in config, 'Bundle does not request 16 KB ZIP alignment'
manifest = run(bt + ['dump', 'manifest', '--bundle=' + str(aab), '--module=base'])
assert 'package="personal.notenaru"' in manifest
assert 'android:debuggable="true"' not in manifest
assert 'android:targetSdkVersion="36"' in manifest
# Pin the signer to the preserved upload identity, rather than accepting any valid signature.
cert = subprocess.check_output(['keytool', '-exportcert', '-keystore', str(p/'upload.p12'), '-alias', 'upload', '-storepass:file', str(p/'password.txt')])
fingerprint = hashlib.sha256(cert).hexdigest()
aab_cert = run(['keytool', '-printcert', '-jarfile', str(aab)])
assert fingerprint.upper() in aab_cert.replace(':', '')
assert 'Android Debug' not in aab_cert, 'Debug certificate must never sign a release'
verified = run(['jarsigner', '-verify', str(aab)])
assert 'jar verified.' in verified
assert 'unsigned entries' not in verified
with zipfile.ZipFile(aab) as z:
    assert z.read('base/assets/privacy-ko.txt') == (root/'docs/release/privacy-ko.txt').read_bytes()
# Compare packaged JNA with the actual released AAR resolved from Maven Central.
cache = Path(os.environ.get('GRADLE_USER_HOME', Path.home()/'.gradle'))/'caches/modules-2/files-2.1/net.java.dev.jna/jna/5.17.0'
aars = list(cache.rglob('jna-5.17.0.aar'))
assert len(aars) == 1, 'Expected the resolved JNA 5.17.0 release AAR'
with zipfile.ZipFile(aars[0]) as jna, zipfile.ZipFile(aab) as bundle:
    assert jna.read('jni/arm64-v8a/libjnidispatch.so') == bundle.read('base/lib/arm64-v8a/libjnidispatch.so'), 'Packaged JNA differs from released 5.17.0 native library'
libs = check_archive(aab)
assert any(n.endswith('/libnotenaru_core.so') for n in libs)
assert any(n.endswith('/libjnidispatch.so') for n in libs)
report = {'aab_sha256': hashlib.sha256(aab.read_bytes()).hexdigest(), 'upload_certificate_sha256': fingerprint,
          'jna_5_17_0_aar_sha256': hashlib.sha256(aars[0].read_bytes()).hexdigest(), 'bundle_alignment': 'PAGE_ALIGNMENT_16K', 'aab_libraries': libs, 'apks': {},
          'runtime_16kb': 'NOT PROVEN by artifact checks; see readiness checklist'}
apkdir = p/'checked-apks'
apkdir.mkdir(exist_ok=True)
zipalign = Path(os.environ['ANDROID_HOME'])/'build-tools/36.0.0/zipalign'
apksigner = zipalign.with_name('apksigner')
with zipfile.ZipFile(p/'release.apks') as z:
    for i, name in enumerate(z.namelist()):
        if not name.endswith('.apk'):
            continue
        apk = apkdir/f'{i}.apk'
        apk.write_bytes(z.read(name))
        native = check_archive(apk, apk=True)
        run([str(zipalign), '-c', '-P', '16', '-v', '4', str(apk)])
        signature = run([str(apksigner), 'verify', '--verbose', '--print-certs', str(apk)])
        assert fingerprint in signature.lower().replace(':', '')
        report['apks'][name] = native
assert report['apks'] and any(report['apks'].values()), 'No native APKs checked'
aab_names = {n.split('/')[-1] for n in libs}
apk_names = {n.split('/')[-1] for libs in report['apks'].values() for n in libs}
assert aab_names == apk_names, 'Packaged native library coverage mismatch'
assembled = root/'android/app/build/outputs/apk/release/app-release.apk'
report['assembled_apk_libraries'] = check_archive(assembled, apk=True)
run([str(zipalign), '-c', '-P', '16', '-v', '4', str(assembled)])
assert fingerprint in run([str(apksigner), 'verify', '--verbose', '--print-certs', str(assembled)]).lower().replace(':', '')
(p/'artifact-report.json').write_text(json.dumps(report, indent=2)+'\n')
print(f'Upload-signed AAB and all {len(report["apks"])} generated split/standalone APKs verified; {len(libs)} AAB native libraries pass ELF checks. Runtime not implied.')

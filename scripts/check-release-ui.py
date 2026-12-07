#!/usr/bin/env python3
"""Safe release setup smoke test: emulator only; never agrees, enables, pairs or inserts."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET
import zipfile
from png_rgb import opaque_rgb_png

parser = argparse.ArgumentParser()
parser.add_argument('--serial', required=True)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
adb = str(Path(os.environ.get('ANDROID_HOME', Path.home()/'Library/Android/sdk'))/'platform-tools/adb')
base = [adb, '-s', args.serial]
def cmd(*parts):
    return subprocess.check_output(base+list(parts))
def shell(*parts):
    return cmd('shell', *parts).decode().strip()
assert shell('getprop', 'ro.kernel.qemu') == '1', 'Only a dedicated emulator is permitted'
assert args.serial.startswith('emulator-')
private = root/'.release-private'
assets = root/'docs/release/assets'
def nodes():
    shell('uiautomator', 'dump', '/sdcard/notenaru-release-window.xml')
    return list(ET.fromstring(cmd('exec-out', 'cat', '/sdcard/notenaru-release-window.xml')).iter('node'))
def click(label):
    matches = [n for n in nodes() if n.attrib.get('text') == label]
    assert len(matches) == 1, (label, len(matches))
    x1,y1,x2,y2 = map(int, re.findall(r'\d+', matches[0].attrib['bounds']))
    assert x2>x1 and y2>y1
    shell('input', 'tap', str((x1+x2)//2), str((y1+y2)//2))
    time.sleep(.4)
def capture(name):
    data=cmd('exec-out', 'screencap', '-p')
    (private/('raw-'+name)).write_bytes(data)
    data = opaque_rgb_png(data)
    (assets/name).write_bytes(data)
    return hashlib.sha256(data).hexdigest()
def has(text):
    return any(text in n.attrib.get('text','') for n in nodes())
shell('wm', 'size', '1080x1920')
shell('svc', 'wifi', 'disable')  # no connection address/code in the screenshots
before = shell('settings', 'get', 'secure', 'enabled_accessibility_services')
assert 'personal.notenaru' not in before, 'Test requires an unenabled service; never changes permission state'
shell('am', 'force-stop', 'personal.notenaru')
shell('am', 'start', '-n', 'personal.notenaru/.MainActivity')
time.sleep(1)
assert has('Wi-Fi를 연결하세요')
assert not has('수신 기능을 시작하지 못했습니다')
shots = {'setup-phone.png': capture('setup-phone.png')}
click('개인정보 처리방침')
assert has('개인정보 처리방침 · 초안') and has('미정')
shots['privacy-phone.png'] = capture('privacy-phone.png')
click('닫기')
for _ in range(8):
    if has('삽입 기능 켜기'): break
    shell('input', 'swipe', '500', '1650', '500', '500', '400')
assert has('접근성 API')
click('삽입 기능 켜기')
assert has('접근성 사용 안내') and has('동의하고 설정 열기') and has('취소')
shots['disclosure-phone.png'] = capture('disclosure-phone.png')
click('취소')
assert not has('동의하고 설정 열기')
assert re.search(r'(?:topResumedActivity=|mResumedActivity:).*personal\.notenaru/\.MainActivity', shell('dumpsys', 'activity', 'activities'))
assert before == shell('settings', 'get', 'secure', 'enabled_accessibility_services')
# The UI proof must come from this AAB's generated APK set, not a stale installed build.
with zipfile.ZipFile(private/'release.apks') as z:
    allowed = {hashlib.sha256(z.read(n)).hexdigest() for n in z.namelist() if n.endswith('.apk')}
installed = []
for line in shell('pm', 'path', 'personal.notenaru').splitlines():
    digest = hashlib.sha256(cmd('exec-out', 'cat', line.removeprefix('package:'))).hexdigest()
    assert digest in allowed, 'Installed APK is not from the verified AAB; use bundletool install-apks on this emulator'
    installed.append(digest)
assert installed
report = {'aab_sha256': hashlib.sha256((private/'NoteNaru-release.aab').read_bytes()).hexdigest(), 'installed_apk_sha256': installed, 'page_size': shell('getconf', 'PAGE_SIZE'), 'permission_unchanged': True,
          'actions': ['launch', 'privacy_open_close', 'setup_disclosure_open', 'cancel'],
          'not_tested': ['affirmative consent action (must be human)', 'Samsung Notes insertion', '16 KB runtime unless page_size is 16384'],
          'screenshots_sha256': shots}
(private/'ui-report.json').write_text(json.dumps(report, indent=2)+'\n')
print('Release emulator launch, offline policy, prominent disclosure and cancellation passed; permission unchanged; no consent or Insert automated. PAGE_SIZE='+report['page_size'])

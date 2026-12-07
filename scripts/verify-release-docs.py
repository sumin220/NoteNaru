from pathlib import Path
import re
import struct
import xml.etree.ElementTree as ET
root = Path(__file__).resolve().parents[1]
release = root/'docs/release'
policy = (release/'privacy-ko.txt').read_bytes()
assert policy == (root/'android/app/src/main/assets/privacy-ko.txt').read_bytes()
for name in ['README.md', 'data-safety-draft.md', 'listing-draft.md', 'reviewer-draft.md']:
    p = release/name
    text = p.read_text()
    for target in re.findall(r'\]\(([^)]+)\)', text):
        if '://' not in target: assert (p.parent/target.split('#')[0]).exists(), (name, target)
assert '12 genuine' in (release/'README.md').read_text()
assert '14 days' in (release/'README.md').read_text()
assert 'Not published' in (release/'README.md').read_text()
for name, dims in [('icon-512.png', (512,512)), ('feature-1024x500.png',(1024,500))]:
    b = (release/'assets'/name).read_bytes()
    assert b[:8] == b'\x89PNG\r\n\x1a\n' and struct.unpack('>II', b[16:24]) == dims
for name in ['setup-phone.png', 'privacy-phone.png', 'disclosure-phone.png']:
    b = (release/'assets'/name).read_bytes()
    assert b[:8] == b'\x89PNG\r\n\x1a\n' and struct.unpack('>II', b[16:24]) == (1080,1920)
    assert b[24:26] == bytes([8,2]), "Store screenshots must be 24-bit RGB"
assert (release/"assets/feature-1024x500.png").read_bytes()[24:26] == bytes([8,2])
strings = ET.parse(root/'android/app/src/main/res/values/strings.xml')
disclosure = next(n.text for n in strings.iter('string') if n.attrib['name'] == 'accessibility_disclosure')
for word in ['화면', '파일명', '제목', '진단', 'Mac', '다운로드', '장애', '중단']:
    assert word in disclosure
assert 'android:isAccessibilityTool="false"' in (root/'android/app/src/main/res/xml/accessibility.xml').read_text()
for fixture in ['notenaru-photo.png', 'notenaru-original.pdf']:
    assert (root/'fixtures'/fixture).is_file()
print('Release draft links, policy synchronization, real fixture references, disclosure fields and brand asset dimensions verified')

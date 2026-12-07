"""Check project-owned runtime file and resource references; compilers check symbols."""
from pathlib import Path
import re
import xml.etree.ElementTree as ET
root = Path(__file__).resolve().parents[1]
android = root/'android/app/src/main'
manifest = ET.parse(android/'AndroidManifest.xml')
ns = '{http://schemas.android.com/apk/res/android}'
for tag in ['activity','service']:
    for node in manifest.iter(tag):
        name = node.attrib[ns+'name']
        assert (android/'java/personal/notenaru'/f'{name.lstrip(".")}.kt').is_file(), name
for xml in android.rglob('*.xml'):
    for kind, name in re.findall(r'(?<![\w:])@(xml|string)/([\w_]+)', xml.read_text()):
        if kind == 'xml': assert (android/'res/xml'/f'{name}.xml').is_file(), name
        else: assert any(n.attrib.get('name') == name for p in (android/'res/values').glob('*.xml') for n in ET.parse(p).iter('string')), name
for file in ['macos/Generated/notenaru_core.swift','macos/Generated/notenaru_coreFFI.h','macos/Generated/notenaru_coreFFI.modulemap','android/app/src/main/java/uniffi/notenaru_core/notenaru_core.kt','android/app/src/main/jniLibs/arm64-v8a/libnotenaru_core.so','target/debug/libnotenaru_core.dylib','macos/Sources/NoteNaru/PairingStore.swift']:
    assert (root/file).is_file(), file
for function in ['sendFile','remoteStatus','resolveRemote','sendProgress']:
    assert f'func {function}(' in (root/'macos/Generated/notenaru_core.swift').read_text(), function
print('Manifest classes, Android XML/string resources, native libraries, generated bindings and referenced core exports exist')
print('Samsung Notes/My Files external resource IDs still require device verification')

from pathlib import Path
import hashlib
import re
root = Path(__file__).resolve().parents[1]
seed = root / 'docs/seed/mac-to-samsung-notes.seed.yaml'
assert hashlib.sha256(seed.read_bytes()).hexdigest() == '0d58923cf61311079b60cae09007244ca087e6ca6545ad1f629b82db6d6981c6'
for name in ['PRD.md', 'TRD.md', 'project-direction.md']:
    path = root / 'docs' / name
    text = path.read_text()
    assert len(text) > 1200
    for phrase in ['현재 쪽', '기존', 'PDF', '1회', '0회', '재선택', '자연스러움', 'Wi-Fi', '예외']:
        assert phrase in text, (name, phrase)
    for target in re.findall(r'\]\(([^)]+)\)', text):
        if '://' not in target:
            assert (path.parent / target.split('#')[0]).exists(), (name, target)
print('Seed bytes and all three document contracts/relative links verified')

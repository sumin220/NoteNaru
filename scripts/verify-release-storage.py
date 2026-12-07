from pathlib import Path
import os
import subprocess

root = Path(__file__).resolve().parents[1]
private = root / '.release-private'
for name in ('', 'upload.p12', 'password.txt', 'signing.properties'):
    p = private / name
    assert p.exists() and not p.is_symlink(), 'Missing upload identity: run make release-key first'
    assert p.stat().st_uid == os.getuid() and p.stat().st_mode & 0o077 == 0, 'Release storage must be owner-only'
    assert subprocess.run(['git', 'check-ignore', '-q', str(p)], cwd=root).returncode == 0
assert not subprocess.check_output(['git', 'ls-files', '.release-private'], cwd=root).strip(), 'Private files tracked!'
print('Private upload identity permissions and source exclusions verified')

# Scan the publishable file set without printing secret material or contents.
password = (private/'password.txt').read_bytes().strip()
public = subprocess.check_output(['git', 'ls-files', '--cached', '--others', '--exclude-standard', '-z'], cwd=root).split(b'\0')
for name in public:
    if name:
        f = root/os.fsdecode(name)
        if f.is_file():
            assert password not in f.read_bytes(), 'Upload password found in publishable source'
print('Publishable source contains no upload password')

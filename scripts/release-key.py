#!/usr/bin/env python3
"""Initialize a permanent local upload identity. Never prints a secret."""
import os
from pathlib import Path
import secrets
import subprocess

os.umask(0o077)
root = Path(__file__).resolve().parents[1]
private = root / '.release-private'
private.mkdir(mode=0o700, exist_ok=True)
if private.is_symlink() or private.stat().st_mode & 0o077:
    raise SystemExit('Private directory must be owner-only and not a symlink')
paths = [private / n for n in ('upload.p12', 'password.txt', 'signing.properties')]
if any(p.exists() for p in paths):
    raise SystemExit('Refusing to replace existing release identity. Preserve and back up the private directory.')
password = secrets.token_hex(32)
paths[1].write_text(password + '\n')
subprocess.run(['keytool', '-genkeypair', '-keystore', str(paths[0]), '-storetype', 'PKCS12',
                '-alias', 'upload', '-keyalg', 'RSA', '-keysize', '3072', '-validity', '10000',
                '-dname', 'CN=NoteNaru upload key', '-storepass:file', str(paths[1])], check=True)
paths[2].write_text('storePassword=' + password + '\n')
for p in paths:
    p.chmod(0o600)
print('Upload identity created in ignored owner-only storage. Back it up securely; never cache-clean it.')

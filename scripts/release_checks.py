"""Checks operate on packaged bytes, not a library-name allowlist."""
import struct
import zipfile

def elf_load_alignments(data):
    assert data[:6] == b'\x7fELF\x02\x01', 'Expected ELF64 little-endian'
    phoff = struct.unpack_from('<Q', data, 32)[0]
    size, count = struct.unpack_from('<HH', data, 54)
    assert size >= 56 and phoff + size * count <= len(data), 'Invalid ELF program headers'
    loads = []
    for i in range(count):
        typ, _, offset, vaddr, _, _, _, alignment = struct.unpack_from('<IIQQQQQQ', data, phoff + i * size)
        if typ == 1:
            assert alignment >= 16384 and alignment & (alignment - 1) == 0, 'ELF LOAD alignment below 16 KB'
            assert (vaddr - offset) % 16384 == 0, 'ELF LOAD offset/address incongruent'
            loads.append(alignment)
    assert loads, 'No ELF LOAD segments'
    return loads

def check_archive(path, apk=False):
    results = {}
    with zipfile.ZipFile(path) as z:
        for item in z.infolist():
            if not item.filename.endswith('.so'):
                continue
            assert '/arm64-v8a/' in item.filename, 'Unexpected ABI; expand validation before adding ABIs'
            results[item.filename] = elf_load_alignments(z.read(item))
            if apk:
                assert item.compress_type == zipfile.ZIP_STORED, 'Native library unexpectedly compressed'
                with open(path, 'rb') as f:
                    f.seek(item.header_offset + 26)
                    name, extra = struct.unpack('<HH', f.read(4))
                assert (item.header_offset + 30 + name + extra) % 16384 == 0, 'APK native ZIP data not 16 KB aligned'
    return results

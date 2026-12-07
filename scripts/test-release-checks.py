import struct
import tempfile
import unittest
import zipfile
import zlib
from png_rgb import opaque_rgb_png, chunk
from pathlib import Path
from release_checks import elf_load_alignments, check_archive

def elf(alignment=16384, offset=0, vaddr=0):
    b = bytearray(120)
    b[:6] = b'\x7fELF\x02\x01'
    struct.pack_into('<Q', b, 32, 64)
    struct.pack_into('<HH', b, 54, 56, 1)
    struct.pack_into('<IIQQQQQQ', b, 64, 1, 5, offset, vaddr, 0, 120, 120, alignment)
    return b

class ReleaseChecks(unittest.TestCase):
    def test_valid_16k_and_64k(self):
        for size in (16384, 65536):
            self.assertEqual([size], elf_load_alignments(elf(size)))
    def test_reject_4k_and_incongruent_and_corrupt(self):
        for b in (elf(4096), elf(offset=4096), b'not ELF', elf(24576), elf()[:100]):
            with self.assertRaises((AssertionError, struct.error)):
                elf_load_alignments(b)
    def test_every_packaged_library_checked(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d)/'a.zip'
            with zipfile.ZipFile(p, 'w') as z:
                z.writestr('base/lib/arm64-v8a/good.so', elf())
                z.writestr('base/lib/arm64-v8a/unexpected.so', elf(4096))
            with self.assertRaises(AssertionError): check_archive(p)
    def test_reject_unaligned_and_compressed_apk_libs(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d)/'a.apk'
            for compression in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
                with zipfile.ZipFile(p, 'w', compression=compression) as z:
                    z.writestr('lib/arm64-v8a/test.so', elf())
                with self.assertRaises(AssertionError): check_archive(p, apk=True)

class ScreenshotEncoding(unittest.TestCase):
    def test_all_png_filters_preserve_rgb_samples(self):
        rows = [bytes([20,40,60,255,80,100,120,255]), bytes([1,2,3,255,4,5,6,255])]
        for filt in range(5):
            raw = bytearray()
            previous = bytes(8)
            for row in rows:
                raw.append(filt)
                for i, value in enumerate(row):
                    a = row[i-4] if i>=4 else 0
                    b = previous[i]
                    c = previous[i-4] if i>=4 else 0
                    delta = a+b-c
                    paeth = min((a,b,c), key=lambda v:abs(delta-v))
                    raw.append((value-[0,a,b,(a+b)//2,paeth][filt])%256)
                previous=row
            header=struct.pack('>IIBBBBB',2,2,8,6,0,0,0)
            png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',header)+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')
            result=opaque_rgb_png(png)
            self.assertEqual(result[25],2)
            # Output uses a zero filter and exactly the original opaque RGB samples.
            size=struct.unpack_from('>I',result,33)[0]
            self.assertEqual(zlib.decompress(result[41:41+size]),b'\0'+rows[0][:3]+rows[0][4:7]+b'\0'+rows[1][:3]+rows[1][4:7])
    def test_transparency_is_rejected_without_compositing(self):
        png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',1,1,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(b'\0\1\2\3\0'))+chunk(b'IEND',b'')
        with self.assertRaises(AssertionError): opaque_rgb_png(png)

unittest.main()

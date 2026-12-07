"""Lossless opaque screenshot PNG encoding; never changes RGB pixels or dimensions."""
import struct
import zlib

def chunk(kind, data):
    return struct.pack('>I', len(data))+kind+data+struct.pack('>I', zlib.crc32(kind+data))

def opaque_rgb_png(data):
    assert data[:8] == b'\x89PNG\r\n\x1a\n'
    pos, compressed, ancillary = 8, bytearray(), []
    while pos < len(data):
        length = struct.unpack_from('>I', data, pos)[0]
        kind, payload = data[pos+4:pos+8], data[pos+8:pos+8+length]
        assert zlib.crc32(kind+payload) == struct.unpack_from('>I', data, pos+8+length)[0]
        if kind == b'IHDR': header = payload
        elif kind == b'IDAT': compressed.extend(payload)
        elif kind in (b'sRGB', b'gAMA', b'cHRM', b'iCCP'): ancillary.append(chunk(kind,payload))
        pos += length+12
    w,h,depth,color,compression,filtering,interlace = struct.unpack('>IIBBBBB', header)
    assert (depth,color,compression,filtering,interlace) == (8,6,0,0,0), 'Expected non-interlaced RGBA8 screenshot'
    raw = zlib.decompress(compressed)
    stride = w*4
    assert len(raw) == h*(stride+1)
    previous, output = bytearray(stride), bytearray()
    for y in range(h):
        start = y*(stride+1)
        filt, row = raw[start], bytearray(raw[start+1:start+1+stride])
        assert filt in range(5)
        for i in range(stride):
            left = row[i-4] if i>=4 else 0
            up = previous[i]
            corner = previous[i-4] if i>=4 else 0
            p = left+up-corner
            distances = [abs(p-left),abs(p-up),abs(p-corner)]
            paeth = [left,up,corner][distances.index(min(distances))]
            prediction = [0,left,up,(left+up)//2,paeth][filt]
            row[i] = (row[i]+prediction)&255
        assert all(a==255 for a in row[3::4]), 'Refuse transparency: do not composite screenshot proof'
        rgb = bytearray(v for i,v in enumerate(row) if i%4!=3)
        assert all(rgb[(i//4)*3:i//4*3+3] == row[i:i+3] for i in range(0,stride,4))
        output.extend(b'\0'+rgb)
        previous = row
    # Filter 0 explicitly encodes exactly those same RGB samples.
    packed = zlib.compress(output)
    assert zlib.decompress(packed) == output
    header = struct.pack('>IIBBBBB', w,h,8,2,0,0,0)
    return data[:8]+chunk(b'IHDR',header)+b''.join(ancillary)+chunk(b'IDAT',packed)+chunk(b'IEND',b'')

if __name__ == '__main__':
    from pathlib import Path
    import sys
    p = Path(sys.argv[1])
    p.write_bytes(opaque_rgb_png(p.read_bytes()))
    print('Encoded opaque RGB PNG with exact RGB samples preserved')

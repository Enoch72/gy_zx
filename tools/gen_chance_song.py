#!/usr/bin/env python3
"""Converts the authentic Gyruss Bonus Stage MIDI (tools/Gyruss_Bonus.mid -> src/chance_song.lz).

Uses the exact format expected by src/ay_unpack.asm + src/ay.asm:
  - Stream 1 (512 B -> MUS_CHORDS $7B00): chord table indices (0..63)
  - Stream 2 (512 B -> MUS_LEAD   $7D00): diff-encoded lead (0=rest, 1=hold, else d+64)
  - Stream 3 (128 B -> MUS_TAB    $7F00): 64 bass notes + 64 accomp notes
"""
import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MID = os.path.join(ROOT, 'build', 'test', 'Gyruss_Bonus.mid')
OUT = os.path.join(ROOT, 'src', 'chance_song.lz')


def rvlq(buf, i):
    v = 0
    while True:
        b = buf[i]
        i += 1
        v = (v << 7) | (b & 0x7F)
        if not (b & 0x80):
            return v, i


def lz_compress(data: bytes) -> bytes:
    """Exact encoder matching src/ay_unpack.asm:
      - 0..188: literal byte
      - 189..254: match length = ctrl - 187 (2..67), dist_byte = dist - 1
      - 255: EOF
    """
    out = bytearray()
    i = 0
    n = len(data)
    while i < n:
        bl = bd = 0
        st = max(0, i - 256)
        ml = min(67, n - i)
        if ml >= 2:
            for j in range(st, i):
                l = 0
                while l < ml and data[j + l] == data[i + l]:
                    l += 1
                if l >= 2 and l > bl:
                    bl, bd = l, i - j
                    if bl == ml:
                        break
        if bl >= 2:
            out.append(187 + bl)
            out.append(bd - 1)
            i += bl
        else:
            b = data[i]
            assert 0 <= b <= 188, f'Literal {b} >= 189!'
            out.append(b)
            i += 1
    out.append(255)
    return bytes(out)


def lz_decompress(src: bytes, pos=0):
    out = bytearray()
    while True:
        ctrl = src[pos]
        pos += 1
        if ctrl == 255:
            return bytes(out), pos
        if ctrl < 189:
            out.append(ctrl)
        else:
            length = ctrl - 187
            dist = src[pos] + 1
            pos += 1
            for _ in range(length):
                out.append(out[-dist])


def encode_lead(raw_lead):
    out = bytearray()
    c = 32
    for v in raw_lead:
        if v < 2:
            out.append(v)
        else:
            d = (v - c + 64) & 0xFF
            assert 2 <= d <= 188, f'Lead diff {d} out of range (v={v}, c={c})'
            out.append(d)
            c = v
    return bytes(out)


def main():
    data = open(MID, 'rb').read()
    assert data[:4] == b'MThd'
    fmt, ntrks, tpq = struct.unpack('>HHH', data[8:14])
    pos = 14
    tracks = {}
    for t in range(ntrks):
        assert data[pos:pos + 4] == b'MTrk'
        ln = struct.unpack('>I', data[pos + 4:pos + 8])[0]
        trk = data[pos + 8:pos + 8 + ln]
        pos += 8 + ln
        i = 0
        tick = 0
        status = 0
        evs = []
        while i < len(trk):
            dt, i = rvlq(trk, i)
            tick += dt
            if trk[i] & 0x80:
                status = trk[i]
                i += 1
            if status == 0xFF:
                i += 1
                ml, i = rvlq(trk, i)
                i += ml
            elif status in (0xF0, 0xF7):
                ml, i = rvlq(trk, i)
                i += ml
            else:
                cmd = status & 0xF0
                if cmd in (0xC0, 0xD0):
                    i += 1
                else:
                    d1, d2 = trk[i], trk[i + 1]
                    i += 2
                    if cmd == 0x90 and d2 > 0:
                        evs.append((tick, d1, d2))
                    elif cmd == 0x80 or (cmd == 0x90 and d2 == 0):
                        evs.append((tick, d1, 0))
        if t in (1, 11):
            tracks[t] = evs

    step = 240  # 1/16 note (tpq=960)
    steps = 256
    l_seq = [0] * steps
    b_seq = [0] * steps
    for tk, nt, vel in tracks[1]:
        s = tk // step
        if s < steps and vel > 0:
            l_seq[s] = nt - 31
    for tk, nt, vel in tracks[11]:
        s = tk // step
        if s < steps and vel > 0:
            idx = nt - 31
            while idx < 12:  # keep bass warm & audible (>= G2/C3)
                idx += 12
            b_seq[s] = idx

    # Build chord palette (bass + subtle lead doubling 1 octave below when lead plays!)
    pairs = {}
    tab_bass = bytearray(64)
    tab_acc = bytearray(64)
    chords = bytearray(steps)
    for i, (b, l) in enumerate(zip(b_seq, l_seq)):
        a = 1 if l >= 2 else 0  # ay.asm: 1 = raddoppia il tema un'ottava sotto
        k = (b, a)
        if k not in pairs:
            ix = len(pairs)
            assert ix < 64
            pairs[k] = ix
            tab_bass[ix] = b
            tab_acc[ix] = a
        chords[i] = pairs[k]

    chords_512 = bytes(chords) + b'\x00' * (512 - steps)
    lead_512 = encode_lead(l_seq + [0] * (512 - steps))
    tab_128 = bytes(tab_bass) + bytes(tab_acc)

    c1 = lz_compress(chords_512)
    c2 = lz_compress(lead_512)
    c3 = lz_compress(tab_128)
    blob = c1 + c2 + c3

    d1, p = lz_decompress(blob, 0)
    d2, p = lz_decompress(blob, p)
    d3, p = lz_decompress(blob, p)
    assert p == len(blob) and d1 == chords_512 and d2 == lead_512 and d3 == tab_128

    with open(OUT, 'wb') as f:
        f.write(blob)
    print(f'chance_song.lz: chords {len(c1)} B, lead {len(c2)} B, tab {len(c3)} B -> total {len(blob)} B ({len(pairs)} unique chords)')


if __name__ == '__main__':
    main()

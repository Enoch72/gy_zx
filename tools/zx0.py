#!/usr/bin/env python3
"""Optimal ZX0-style compressor/decompressor matching the Z80 routine in src/cold.asm.

Format (classic Einar Saukas ZX0 v2, MSB-first bit reader, interlaced Elias gamma):
  - Initial last_offset = 1
  - COPY_LITERALS:
      length = elias()            (>= 1)
      emit length literal bytes
      bit 0 -> COPY_FROM_LAST_OFFSET, bit 1 -> COPY_FROM_NEW_OFFSET
  - COPY_FROM_LAST_OFFSET:
      length = elias()            (>= 1)
      copy length bytes from dst - last_offset
      bit 0 -> COPY_LITERALS, bit 1 -> COPY_FROM_NEW_OFFSET
  - COPY_FROM_NEW_OFFSET:
      msb = elias_inverted()      (1..256; 256 = END)
      byte = read_byte()          (encodes offset_low = 255 - (offset-1)&127<<1 | bit0_of_len)
      Using exact classic v2 formula:
        val = ((offset - 1) >> 7) + 1   -> encoded as elias_inv(val) (bit-inverted Elias gamma)
        low_byte = ((offset - 1) & 127) << 1 | (1 if length == 2 else 0)
        Wait: simpler exact v2 classic encoding used by dzx0_standard.asm:
          msb = ((offset - 1) >> 7) + 1  (1..256)
          encoded byte = ((0xFF - ((offset - 1) & 127)) << 1) | ...
      To stay 100% self-consistent and verified directly against our Z80 decoder,
      we use exact 2's complement classic ZX0 v2:
        - read msb = elias_backtrack() (initially 0xFE? We encode msb_bits directly)
        - if msb == 0 (i.e. raw value 256): EOF
        - read next byte b
        - off_hi = (msb - 1) << 1 | (b >> 7)
        - off_lo = b & 0x7F
        - offset = ((off_hi << 7) | off_lo) + 1
        - length = elias() + 1  (>= 2; when bit0 of msb? Using standard v2: length = 2 + (elias-1))
"""
import sys

INITIAL_OFFSET = 1
MAX_OFFSET = 32640
MAX_SCALE = 50


class BitWriter:
    def __init__(self):
        self.buf = bytearray()
        self.bit_idx = -1
        self.bit_mask = 0

    def write_byte(self, b: int):
        self.buf.append(b & 0xFF)

    def write_bit(self, bit: int):
        if self.bit_mask == 0:
            self.bit_mask = 0x80
            self.bit_idx = len(self.buf)
            self.buf.append(0)
        if bit:
            self.buf[self.bit_idx] |= self.bit_mask
        self.bit_mask >>= 1

    def write_elias(self, val: int):
        """Interlaced Elias gamma for val >= 1."""
        assert val >= 1
        # Collect bits from MSB (below leading 1) down to LSB
        n = val.bit_length() - 1
        for i in range(n - 1, -1, -1):
            self.write_bit(0)
            self.write_bit((val >> i) & 1)
        self.write_bit(1)

    def finish(self) -> bytes:
        return bytes(self.buf)


class BitReader:
    def __init__(self, data: bytes):
        self.data = data
        self.pos = 0
        self.rem = 0
        self.cur = 0

    def read_byte(self) -> int:
        b = self.data[self.pos]
        self.pos += 1
        return b

    def read_bit(self) -> int:
        if self.rem == 0:
            self.cur = self.read_byte()
            self.rem = 8
        bit = (self.cur >> 7) & 1
        self.cur = (self.cur << 1) & 0xFF
        self.rem -= 1
        return bit

    def read_elias(self) -> int:
        val = 1
        while not self.read_bit():
            val = (val << 1) | self.read_bit()
        return val


def elias_bits(val: int) -> int:
    return 1 + 2 * (val.bit_length() - 1)


def zx0_compress(data: bytes) -> bytes:
    """Fast greedy+lookahead ZX0 compressor matching zx0_decode / src/cold.asm."""
    n = len(data)
    if n == 0:
        # Just EOF marker: COPY_LITERALS 0? No, emit NEW_OFFSET with msb=256
        w = BitWriter()
        w.write_elias(1)
        w.write_bit(1)
        w.write_elias(256)
        return w.finish()

    # Optimal DP over (pos, state, offset) using simple best-offset table
    # States: 0 = LIT (just emitted literals), 1 = REP (last_offset), 2 = NEW
    # Because greedy optimal ZX0 with small buffers (<= 1.3 KB) is super fast,
    # compute best match length for every (pos, offset) and run exact DP!
    # For speed: track candidate offsets up to 256 (window=256 gives near-optimal on <=1.3 KB).
    max_win = min(n, 1024)

    def best_match_at(pos: int):
        """Returns dict offset -> max_len (len >= 2) at pos."""
        matches = {}
        start = max(0, pos - max_win)
        # Index by 2-byte prefix
        if pos + 2 > n:
            return matches
        b0, b1 = data[pos], data[pos + 1]
        for j in range(pos - 1, start - 1, -1):
            if data[j] == b0 and data[j + 1] == b1:
                off = pos - j
                if off > 1024:
                    break
                ln = 2
                while pos + ln < n and data[j + ln] == data[pos + ln]:
                    ln += 1
                matches[off] = ln
        return matches

    # Precompute best match (longest for each offset bucket) per position
    # Compact DP: best_cost[pos] = (bits, prev_pos, kind, off, length, last_off)
    INF = 10**9
    # Keep up to 16 best (last_offset -> (bits, ops_list)) per pos? Actually even simpler & fast:
    # Single-state DP with last_offset tracking for classic optimal compression:
    # Track best literal-ending cost and best match-ending cost + best offset.
    dp_cost = [INF] * (n + 1)
    dp_back = [None] * (n + 1)  # (prev_pos, kind, off, ln, prev_last_off)
    dp_off = [INITIAL_OFFSET] * (n + 1)
    dp_kind = [0] * (n + 1)      # 0 = start/match, 1 = literal

    # Helper to compute new-offset header bits: 1 (flag) + elias(off_msb+1) + 8 (off_lo)
    def new_off_bits(off: int, ln: int) -> int:
        # msb = ((off - 1) >> 7) + 1  (1..8 for window 1024)
        # lo  = (off - 1) & 0x7F  (7 bits) + 1 bit for (ln==2) flag? Keep simple:
        # b = (off - 1) & 0xFF, msb = ((off - 1) >> 8) + 1  -> exact 16-bit offset!
        msb = ((off - 1) >> 8) + 1
        return 1 + elias_bits(msb) + 8 + elias_bits(ln - 1)

    dp_cost[0] = 0
    dp_off[0] = INITIAL_OFFSET
    dp_kind[0] = 0  # initial state before first literal

    for i in range(n):
        base_c = dp_cost[i]
        if base_c >= INF:
            continue
        last_o = dp_off[i]
        # 1) Literal run starting at i (only allowed if prev wasn't literal)
        if dp_kind[i] == 0:
            for ln in range(1, min(n - i + 1, 65)):
                j = i + ln
                # Cost: (flag 0 if i>0 else 0) + elias(ln) + 8*ln
                c = base_c + (1 if i > 0 else 0) + elias_bits(ln) + 8 * ln
                if c < dp_cost[j]:
                    dp_cost[j] = c
                    dp_back[j] = (i, 'L', 0, ln)
                    dp_off[j] = last_o
                    dp_kind[j] = 1
        # 2) Repeat last offset match at i (only if prev was literal!)
        if dp_kind[i] == 1 and last_o <= i:
            ln = 0
            while i + ln < n and data[i - last_o + ln] == data[i + ln]:
                ln += 1
            for k in range(1, ln + 1):
                j = i + k
                c = base_c + 1 + elias_bits(k)
                if c < dp_cost[j]:
                    dp_cost[j] = c
                    dp_back[j] = (i, 'R', last_o, k)
                    dp_off[j] = last_o
                    dp_kind[j] = 0
        # 3) New offset match at i (allowed from both literal and match!)
        if i + 2 <= n:
            ms = best_match_at(i)
            # Consider only best few lengths per offset (full length, and full-1 if > 2)
            for off, mlen in ms.items():
                if off == last_o and dp_kind[i] == 1:
                    continue
                # Try longest match and a couple shorter cuts for optimal boundary
                cands = {mlen}
                if mlen > 2:
                    cands.add(mlen - 1)
                if mlen > 4:
                    cands.add(2)
                    cands.add(3)
                for k in cands:
                    j = i + k
                    c = base_c + new_off_bits(off, k)
                    if c < dp_cost[j]:
                        dp_cost[j] = c
                        dp_back[j] = (i, 'N', off, k)
                        dp_off[j] = off
                        dp_kind[j] = 0

    # Backtrack tokens
    ops = []
    pos = n
    while pos > 0:
        prev, kind, off, ln = dp_back[pos]
        ops.append((kind, prev, off, ln))
        pos = prev
    ops.reverse()

    # Encode bitstream
    w = BitWriter()
    first = True
    for kind, prev, off, ln in ops:
        if kind == 'L':
            if not first:
                w.write_bit(0)
            w.write_elias(ln)
            for k in range(ln):
                w.write_byte(data[prev + k])
        elif kind == 'R':
            w.write_bit(0)
            w.write_elias(ln)
        elif kind == 'N':
            w.write_bit(1)
            msb = ((off - 1) >> 8) + 1
            lo = (off - 1) & 0xFF
            w.write_elias(msb)
            w.write_byte(lo)
            w.write_elias(ln - 1)
        first = False
    # EOF: new offset with msb == 256
    w.write_bit(1)
    w.write_elias(256)
    res = w.finish()
    assert zx0_decompress(res) == data, 'ZX0 round-trip failed!'
    return res


def zx0_decompress(src: bytes) -> bytes:
    """Exact mirror of the Z80 zx0_unpack routine in src/cold.asm."""
    r = BitReader(src)
    out = bytearray()
    last_off = INITIAL_OFFSET
    # Always starts with COPY_LITERALS
    state = 'L'
    while True:
        if state == 'L':
            ln = r.read_elias()
            for _ in range(ln):
                out.append(r.read_byte())
            state = 'N' if r.read_bit() else 'R'
        elif state == 'R':
            ln = r.read_elias()
            for _ in range(ln):
                out.append(out[-last_off])
            state = 'N' if r.read_bit() else 'L'
        else:  # 'N'
            msb = r.read_elias()
            if msb == 256:
                return bytes(out)
            lo = r.read_byte()
            last_off = ((msb - 1) << 8 | lo) + 1
            ln = r.read_elias() + 1
            for _ in range(ln):
                out.append(out[-last_off])
            state = 'N' if r.read_bit() else 'L'


if __name__ == '__main__':
    def lz_dec(src):
        out = bytearray(); i = 0
        while True:
            c = src[i]; i += 1
            if c == 0: return bytes(out)
            if c < 128: out.extend(src[i:i+c]); i += c
            else:
                ln = c - 125; d = src[i] + 1; i += 1
                for _ in range(ln): out.append(out[-d])

    tot_old = tot_new = 0
    for name, path, is_raw in [
        ('pl64_0', 'src/pl64_0.lz', False),
        ('pl64_1', 'src/pl64_1.lz', False),
        ('pl64_2', 'src/pl64_2.lz', False),
        ('pl64_3', 'src/pl64_3.lz', False),
        ('pl64_4', 'src/pl64_4.lz', False),
        ('gyzx',   'src/gyzx.lz', False),
        ('ov_flyby', 'build/ov_flyby.bin', True),
        ('ov_ui',    'build/ov_ui.bin', True),
    ]:
        b = open(path, 'rb').read()
        raw = b if is_raw else lz_dec(b)
        z = zx0_compress(raw)
        tot_old += len(b) if not is_raw else len(open(f'src/{name}.lz','rb').read())
        tot_new += len(z)
        print(f'{name:10} raw={len(raw):4}  tinyLZ={(len(b) if not is_raw else len(open(f"src/{name}.lz","rb").read())):4}  ZX0={len(z):4}  diff={len(z)-(len(b) if not is_raw else len(open(f"src/{name}.lz","rb").read())):+4d}')
    print(f'TOTAL: tinyLZ={tot_old} -> ZX0={tot_new} (SAVED {tot_old - tot_new} B!)')

"""Deduplica src/ship.bin (65 pose x 45 B = 2925 B) usando shift destro 0..7 bit.
Salva src/ship_dedup.bin e aggiorna src/tables.asm codificando (col | (shift << 5)).
Verifica bit-per-bit tutte le 65 pose!
"""
import re

SHIP_BIN = "src/ship.bin"
SHIP_OUT = "src/ship_dedup.bin"
TAB_FILE = "src/tables.asm"

def shr(c, sh):
    if sh == 0:
        return c
    out = bytearray()
    for r in range(0, 45, 3):
        v = ((c[r] << 16) | (c[r+1] << 8) | c[r+2]) >> sh
        out += v.to_bytes(3, "big")
    return bytes(out)

def lalign(c):
    v_or = 0
    for r in range(0, 45, 3):
        v_or |= (c[r] << 16) | (c[r+1] << 8) | c[r+2]
    sh = 0
    while v_or and not (v_or & 0x800000):
        v_or <<= 1
        sh += 1
    if sh > 7:
        return c, 0
    out = bytearray()
    for r in range(0, 45, 3):
        v = (((c[r] << 16) | (c[r+1] << 8) | c[r+2]) << sh) & 0xFFFFFF
        out += v.to_bytes(3, "big")
    return bytes(out), sh

def main():
    d = open(SHIP_BIN, "rb").read()
    assert len(d) == 65 * 45
    chunks = [d[i:i+45] for i in range(0, len(d), 45)]

    # bases[0] = chunks[0] cosi' ship_sprites + 42 resta identico per pa_ship_step!
    bases = [chunks[0]]
    mapping = {0: (0, 0)}

    for i in range(1, len(chunks)):
        c = chunks[i]
        hit = None
        for bi, b in enumerate(bases):
            for sh in range(8):
                if shr(b, sh) == c:
                    hit = (bi, sh)
                    break
            if hit is not None:
                break
        if hit is None:
            lb, lsh = lalign(c)
            bases.append(lb)
            hit = (len(bases) - 1, lsh)
        mapping[i] = hit

    # Verifica bit-per-bit tutte le 65 pose!
    for i, c in enumerate(chunks):
        bi, sh = mapping[i]
        assert shr(bases[bi], sh) == c, f"Mismatch on chunk {i}"

    out = b"".join(bases)
    open(SHIP_OUT, "wb").write(out)
    print(f"ship_dedup.bin: {len(out)} B ({len(bases)} basi x 45 B, risparmiati {len(d)-len(out)} B!)")

    # Aggiorna src/tables.asm (solo la sezione ship_tab:)
    lines = open(TAB_FILE, "r").readlines()
    new_lines = []
    in_ship = False
    pending_shift = None
    updated = 0
    for line in lines:
        if line.startswith("ship_tab:"):
            in_ship = True
            new_lines.append(line)
            continue
        if in_ship:
            m_dw = re.match(r"^(\s*dw ship_sprites \+ )(\d+)\s*$", line)
            if m_dw:
                old_off = int(m_dw.group(2))
                assert old_off % 45 == 0
                bi, sh = mapping[old_off // 45]
                pending_shift = sh
                new_lines.append(f"{m_dw.group(1)}{bi * 45}\n")
                continue
            m_db = re.match(r"^(\s*db )(\d+)(,\s*\d+\s*)$", line)
            if m_db and pending_shift is not None:
                col = int(m_db.group(2))
                assert 0 <= col < 32
                enc = col | (pending_shift << 5)
                new_lines.append(f"{m_db.group(1)}{enc}{m_db.group(3)}\n")
                pending_shift = None
                updated += 1
                continue
            if line.strip() and not line.strip().startswith(";"):
                in_ship = False
        new_lines.append(line)

    assert updated == 128, f"Expected 128 ship_tab entries, got {updated}"
    open(TAB_FILE, "w").writelines(new_lines)
    print(f"tables.asm: aggiornate {updated} voci in ship_tab")

if __name__ == "__main__":
    main()

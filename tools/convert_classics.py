#!/usr/bin/env python3
"""Converte i brani (composizioni di pubblico dominio) in dati compressi per il driver AY:
  0 rondo.lz   Mozart, Rondo alla Turca (K. 331, Mutopia #108)
  1 grieg.lz   Grieg, Nell'antro del re della montagna (arrangements.py)
  2 toccata.lz Bach, Toccata BWV 565 (arrangements.py)
  3 bee.lz     Rimsky-Korsakov, Il volo del calabrone (il driver ricomincia al passo 464)
Ogni brano ha 3 voci da 512 passi (semicrome). Nota = 1..60, cioe' MIDI 32..91.

Un .lz contiene tre flussi, scompattati uno dopo l'altro da ay_set_song:
  1. accordi: un numero per passo, 0 = basso e accompagnamento non attaccano
  2. tema: 0 = pausa, 1 = tenuta, altrimenti nota - nota precedente + 64 (la prima da 32)
  3. tabella degli accordi: 64 note del basso, poi quelle dell'accompagnamento
     (0 = la voce non attacca, 1 = raddoppia il tema un'ottava sotto)
Basso e accompagnamento non hanno pause: ogni nota risuona fino al prossimo attacco.

Formato LZ (ay_unpack in src/ay_unpack.asm):
  0..188     il byte stesso
  189..254   copia (n - 187) byte, 2..67, da (byte seguente + 1) posti piu' indietro
  255        fine del flusso
"""
import os
import struct

import arrangements


def read_vlq(data, pos):
    val = 0
    while True:
        b = data[pos]
        pos += 1
        val = (val << 7) | (b & 0x7F)
        if not (b & 0x80):
            return val, pos


def parse_midi(path):
    with open(path, "rb") as f:
        raw = f.read()
    assert raw[:4] == b"MThd"
    hlen, fmt, ntrk, ppq = struct.unpack(">IHHH", raw[4:14])
    pos = 8 + hlen
    tracks = []
    for _ in range(ntrk):
        assert raw[pos : pos + 4] == b"MTrk"
        tlen = struct.unpack(">I", raw[pos + 4 : pos + 8])[0]
        pos += 8
        end = pos + tlen
        tick = 0
        running = 0
        active = {}
        notes = []
        while pos < end:
            dt, pos = read_vlq(raw, pos)
            tick += dt
            b = raw[pos]
            if b == 0xFF:
                pos += 1
                _mtype = raw[pos]
                pos += 1
                mlen, pos = read_vlq(raw, pos)
                pos += mlen
            elif b in (0xF0, 0xF7):
                pos += 1
                slen, pos = read_vlq(raw, pos)
                pos += slen
            else:
                if b & 0x80:
                    running = b
                    pos += 1
                cmd = running & 0xF0
                if cmd in (0xC0, 0xD0):
                    pos += 1
                else:
                    d1 = raw[pos]
                    d2 = raw[pos + 1]
                    pos += 2
                    if cmd == 0x90 and d2 > 0:
                        if d1 in active:
                            notes.append((active.pop(d1), tick, d1))
                        active[d1] = tick
                    elif cmd == 0x80 or (cmd == 0x90 and d2 == 0):
                        if d1 in active:
                            notes.append((active.pop(d1), tick, d1))
        for p, st in active.items():
            notes.append((st, tick, p))
        tracks.append(notes)
        pos = end
    return ppq, tracks


def sample_mono(notes, start_tick, step_ticks, num_steps, pick="high"):
    """Lista di (nota MIDI o 0, attacco) per passo."""
    out = []
    for s in range(num_steps):
        t0 = start_tick + s * step_ticks
        t1 = t0 + step_ticks
        onsets = [p for st, en, p in notes if t0 <= st < t1]
        if onsets:
            out.append((max(onsets) if pick == "high" else min(onsets), True))
            continue
        tm = t0 + step_ticks // 2
        held = [p for st, en, p in notes if st <= tm < en]
        if held:
            p = max(held) if pick == "high" else min(held)
            out.append((p, not out or out[-1][0] != p))
        else:
            out.append((0, False))
    return out


def midi_to_idx(pitch, octave_shift=0, base=32, max_idx=60):
    if pitch <= 0:
        return 0
    idx = (pitch + octave_shift) - base + 1
    while idx < 1:
        idx += 12
    while idx > max_idx:
        idx -= 12
    return idx


def attacks(voice, octave_shift=0):
    """Solo gli attacchi: nota 1..60, oppure 0."""
    return [midi_to_idx(p, octave_shift) if attack and p else 0 for p, attack in voice]


def lead_steps(voice):
    """(nota o 0, attacco) -> 0 pausa, -1 tenuta, 1..60 attacco."""
    return [0 if not p else midi_to_idx(p) if attack else -1 for p, attack in voice]


def pack(data):
    """LZ con scelta ottima dei comandi (programmazione dinamica dalla fine)."""
    assert all(b < 189 for b in data)
    n = len(data)
    cost = [0] * (n + 1)
    step = [None] * n
    for i in range(n - 1, -1, -1):
        best = (1 + cost[i + 1], 1, 0)
        for off in range(1, min(256, i) + 1):
            m = 0
            while m < 67 and i + m < n and data[i + m] == data[i + m - off]:
                m += 1
                if m >= 2 and 2 + cost[i + m] < best[0]:
                    best = (2 + cost[i + m], m, off)
        cost[i] = best[0]
        step[i] = best[1:]
    out = bytearray()
    i = 0
    while i < n:
        k, off = step[i]
        if off:
            out += bytes((k + 187, off - 1))
        else:
            out.append(data[i])
        i += k
    out.append(255)
    return bytes(out)


def write_song(out_dir, name, bass, lead, mel):
    prev = 32
    diff = []
    for l in lead:
        if l > 0:
            diff.append(l - prev + 64)
            assert diff[-1] >= 2
            prev = l
        else:
            diff.append(-l)
    assert 1 not in mel
    doubled = [1 if m and l > 0 and m == l - 12 else m for l, m in zip(lead, mel)]
    packed = None
    for acc in (mel, doubled):  # il codice "raddoppia" serve solo se accorcia
        pairs = list(zip(bass, acc))
        chords = [(0, 0)] + sorted(set(pairs) - {(0, 0)})
        if len(chords) > 64:
            continue
        table = [b for b, m in chords] + [0] * (64 - len(chords)) + [m for b, m in chords]
        data = pack([chords.index(p) for p in pairs]) + pack(diff) + pack(table)
        if packed is None or len(data) < len(packed):
            packed, count = data, len(chords) - 1
    assert packed, f"{name}: troppi accordi"
    with open(os.path.join(out_dir, name + ".lz"), "wb") as f:
        f.write(packed)
    print(f"{name:8s}: {count:2d} accordi, {len(packed)} byte (invece di {3 * len(lead)})")


def convert_pair(mid_path, out_dir, name, num_steps=512):
    ppq, tracks = parse_midi(mid_path)
    step_ticks = ppq // 4
    rh = sample_mono(tracks[1], 0, step_ticks, num_steps, pick="high")
    lh_hi = sample_mono(tracks[2], 0, step_ticks, num_steps, pick="high")
    lh_lo = sample_mono(tracks[2], 0, step_ticks, num_steps, pick="low")
    # basso +1 ottava per presenza chiara sull'AY
    write_song(out_dir, name, attacks(lh_lo, 12), lead_steps(rh), attacks(lh_hi))


def write_arrangement(out_dir, name, voices):
    bass, lead, mel = voices
    num = lambda x: x - 31 if isinstance(x, int) and x else 0
    write_song(out_dir, name, [num(x) for x in bass], [-1 if x == "-" else num(x) for x in lead],
               [num(x) for x in mel])


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    tools = os.path.join(root, "tools")
    out_dir = os.path.join(root, "src")

    convert_pair(os.path.join(tools, "rondo_alla_turca.mid"), out_dir, "rondo")
    write_arrangement(out_dir, "grieg", arrangements.grieg())
    ppq, tracks = parse_midi(os.path.join(tools, "gyruss_arcade.mid"))
    step_ticks = ppq // 4
    start = 8 * 16 * step_ticks  # salta intro/rumore; T1 era la traccia batteria!
    # T3 = vera melodia Gyruss (ottava originale), T4 = controcanto, basso azzerato (no_bass)
    rh = sample_mono(tracks[3], start, step_ticks, 512, pick="high")
    lh = sample_mono(tracks[4], start, step_ticks, 512, pick="high")
    bs = [0] * 512
    write_song(out_dir, "toccata_nobass", bs, lead_steps(rh), attacks(lh))
    convert_pair(os.path.join(tools, "bumblebee.mid"), out_dir, "bee")

    # Rigenera tabella periodi AY-3-8912 (1.7734 MHz): MIDI 32..91
    AY_CLOCK = 1773400.0
    periods = []
    for i in range(60):
        midi_note = 32 + i
        freq = 440.0 * (2.0 ** ((midi_note - 69) / 12.0))
        per = max(1, min(4095, int(round(AY_CLOCK / (16.0 * freq)))))
        periods.append(per)

    tab_path = os.path.join(out_dir, "ay_periods.asm")
    with open(tab_path, "w") as f:
        f.write("; Periodi AY-3-8912 per MIDI 32..91 (generati da tools/convert_classics.py)\n")
        f.write("ay_note_lo:\n")
        for i in range(0, 60, 12):
            f.write("        db " + ", ".join(f"${p & 0xFF:02X}" for p in periods[i : i + 12]) + "\n")
        f.write("ay_note_hi:\n")
        for i in range(0, 60, 12):
            f.write("        db " + ", ".join(f"${(p >> 8) & 0xFF:02X}" for p in periods[i : i + 12]) + "\n")


if __name__ == "__main__":
    main()

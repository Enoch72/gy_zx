#!/usr/bin/env bash
# Compila il prototipo -> build/zx_gyryss.tap + .sym, poi controlla la mappa della memoria
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
"${PYTHON:-python3}" tools/gen_data.py
"${PYTHON:-python3}" tools/build_overlay.py
"${PYTHON:-python3}" - <<'P'
import re, sys
s = {m[1]: int(m[2], 16) for m in re.finditer(r'^(\w+)\s+EQU\s+0([0-9A-F]+)H', open('build/zx_gyryss.sym').read(), re.M)}
ok = True
for name, start, limit in (('contended_end', 0x6000, 0x7B00), ('code_end', 0x8000, 0x9A20),
                           ('ay_tables_end', 0xDE00, 0xDF00), ('chance_end', 0xDE80, 0xDF00),
                           ('upper_end', 0xDF00, 0xF890), ('buzz_end', 0xF900, 0xF9F9),
                           ('ay_sfx_end', 0xFB01, 0xFC00)):
    if name not in s:
        continue
    free = limit - s[name]
    ok &= free >= 0
    print('  %-14s $%04X  usati %5d, liberi %5d' % (name, s[name], s[name] - start, free))
sys.exit(0 if ok else 'ERRORE: memoria sovrapposta')
P
echo "Fatto! Apri build/zx_gyryss.tap in un emulatore ZX Spectrum."

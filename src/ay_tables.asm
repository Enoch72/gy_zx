; =====================================================================
; ay_tables.asm - Strumenti, percussioni ed effetti del driver ay.asm
;   Tutto in una sola pagina: il driver somma gli indici al solo byte basso.
; =====================================================================
; Inviluppi: volume frame per frame. Posti 0-23 = nota (il 23 resta finche' e' tenuta),
; posti 24-31 = rilascio, da una pausa in poi.
env_piano:                      ; attacco secco, poi decade fino a un filo di suono
        db 13, 15, 14, 13, 12, 12, 11, 11, 10, 10,  9,  9
        db  8,  8,  8,  7,  7,  7,  6,  6,  6,  6,  5,  5
        db  5,  4,  3,  2,  1,  0,  0,  0
env_pluck:                      ; pizzicato, si spegne da solo
        db 11, 12, 11, 10,  9,  8,  7,  6,  6,  5,  5,  4
        db  4,  3,  3,  3,  2,  2,  2,  1,  1,  1,  0,  0
bz_no_drums:                    ; 8 zeri: usati anche come percussioni assenti
        db  0,  0,  0,  0,  0,  0,  0,  0
env_bass:                       ; basso pizzicato, piu' lungo
        db 13, 14, 13, 12, 11, 10,  9,  8,  8,  7,  7,  6
        db  6,  5,  5,  4,  4,  3,  3,  2,  2,  1,  1,  0
        db  0,  0,  0,  0,  0,  0,  0,  0

ay_vib:                         ; vibrato, sommato al periodo
        db 0, 1, 1, 1, 0, -1, -1, -1

; Percussioni rimosse (Toccata no_bass usa solo melodie)

ay_lvl_notes:                   ; arpeggio di fine livello (periodi, Do5 -> Do7)
        db 212, 168, 141, 106, 84, 71, 53, 71, 53, 42, 53, 53
ay_fan_notes:                   ; fanfara arrivo pianeta (C5 E5 G5 C6, G5 C6 E6 G6, E6 G6 C6 G6)
        db 212, 168, 141, 106, 141, 106, 84, 71, 84, 71, 106, 71

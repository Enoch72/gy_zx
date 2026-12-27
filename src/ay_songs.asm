; =====================================================================
; ay_songs.asm - Brani compressi e il loro elenco (org AY_SONGS)
;   Elenco in una sola pagina; formato dei dati in tools/convert_classics.py
; =====================================================================

; Un brano: dati compressi, poi per basso, tema e accompagnamento: inviluppo, modi; infine
; tempo (passi ogni 50 frame), percussioni e numero di passi prima di ricominciare (max 512)
;   modi: bit 0 = attacco un'ottava sopra, bit 1 = vibrato
ay_songs:
        dw SONG_TOCCATA
        dw env_bass
        db 0
        dw env_piano
        db 0
        dw env_pluck
        db 0
        db 11, low bz_no_drums  ; ~165-170 BPM, senza percussioni
        dw 512
; Brano 1: Chance Stage (bonus vivace e leggero, 128 passi in loop)
        dw SONG_CHANCE_DATA
        dw env_bass
        db 0
        dw env_pluck
        db 0
        dw env_pluck
        db 0
        db 10, low bz_no_drums  ; Gyruss Bonus Stage autentico (~150 BPM, 256 passi)
        dw 256
AY_SONG_SIZE    equ 15          ; ay_set_song moltiplica per 15
ay_songs_end:                   ; deve restare nella stessa pagina

SONG_TOCCATA:                   ; Gyruss arcade (Bach BWV 565, versione no_bass scelta)
        incbin "toccata_nobass.lz"
songs_end:                      ; deve restare sotto lo stack

; Generato da tools/gen_data.py: non modificare
; Tratto: fotogrammi, dr, dang (8.8, per fotogramma), direzione rispetto al raggio
; (256 = giro completo). Fotogrammi 0 = fine
entry0a:
        db 47
        dw $FF3C, $0110
        db $4C
        db 83
        dw $FFED, $01CF
        db $41
        db 69
        dw $FF56, $014E
        db $50
        db 0
entry0b:
        db 47
        dw $FF3C, $FEF0
        db $B4
        db 83
        dw $FFED, $FE31
        db $BF
        db 69
        dw $FF56, $FEB2
        db $B0
        db 0
entry1a:
        db 41
        dw $FF13, $FF06
        db $B1
        db 55
        dw $FFD1, $FEBA
        db $BD
        db 47
        dw $FF9E, $00DA
        db $4C
        db 50
        dw $FF90, $0166
        db $4D
        db 0
entry1b:
        db 41
        dw $FF13, $00FA
        db $4F
        db 55
        dw $FFD1, $0146
        db $43
        db 47
        dw $FF9E, $FF26
        db $B4
        db 50
        dw $FF90, $FE9A
        db $B3
        db 0
entry2a:
        db 50
        dw $FF3D, $0148
        db $4A
        db 124
        dw $FFD7, $01DB
        db $42
        db 69
        dw $FF89, $0198
        db $4B
        db 0
entry2b:
        db 50
        dw $FF3D, $FEB8
        db $B6
        db 124
        dw $FFD7, $FE25
        db $BE
        db 69
        dw $FF89, $FE68
        db $B5
        db 0
entry3a:
        db 41
        dw $FF06, $00FA
        db $50
        db 41
        dw $FFC2, $FE4B
        db $BD
        db 47
        dw $FFD4, $01B4
        db $43
        db 55
        dw $FF75, $FEBA
        db $B0
        db 0
entry3b:
        db 41
        dw $FF06, $FF06
        db $B0
        db 41
        dw $FFC2, $01B5
        db $43
        db 47
        dw $FFD4, $FE4C
        db $BD
        db 55
        dw $FF75, $0146
        db $50
        db 0
entry_list:
        dw entry0a, entry0b, entry1a, entry1b, entry2a, entry2b, entry3a, entry3b
attack0a:
        db 44
        dw $00AF, $00AF
        db $1B
        db 35
        dw $00E9, $0125
        db $2C
        db 44
        dw $0000, $0197
        db $40
        db 35
        dw $FF34, $00DB
        db $56
        db 58
        dw $FFA8, $00B1
        db $53
        db 0
attack0b:
        db 44
        dw $00AF, $FF51
        db $E5
        db 35
        dw $00E9, $FEDB
        db $D4
        db 44
        dw $0000, $FE69
        db $C0
        db 35
        dw $FF34, $FF25
        db $AA
        db 58
        dw $FFA8, $FF4F
        db $AD
        db 0
attack1a:
        db 58
        dw $007C, $00DD
        db $26
        db 29
        dw $00F6, $0161
        db $2D
        db 44
        dw $0023, $FE2F
        db $C2
        db 44
        dw $FF5D, $FEA3
        db $B4
        db 58
        dw $FFBA, $0058
        db $5B
        db 0
attack1b:
        db 58
        dw $007C, $FF23
        db $DA
        db 29
        dw $00F6, $FE9F
        db $D3
        db 44
        dw $0023, $01D1
        db $3E
        db 44
        dw $FF5D, $015D
        db $4C
        db 58
        dw $FFBA, $FFA8
        db $A5
        db 0
attack2a:
        db 44
        dw $00DD, $FF51
        db $E8
        db 35
        dw $00B0, $0092
        db $26
        db 35
        dw $FF7C, $01B7
        db $47
        db 35
        dw $0084, $0125
        db $35
        db 72
        dw $FF40, $00D5
        db $59
        db 0
attack2b:
        db 44
        dw $00DD, $00AF
        db $18
        db 35
        dw $00B0, $FF6E
        db $DA
        db 35
        dw $FF7C, $FE49
        db $B9
        db 35
        dw $0084, $FEDB
        db $CB
        db 72
        dw $FF40, $FF2B
        db $A7
        db 0
attack3a:
        db 35
        dw $00B0, $FFB7
        db $F5
        db 72
        dw $0072, $02C7
        db $3B
        db 35
        dw $002B, $0125
        db $3D
        db 72
        dw $FF4E, $006B
        db $65
        db 0
attack3b:
        db 35
        dw $00B0, $0049
        db $0B
        db 72
        dw $0072, $FD39
        db $C5
        db 35
        dw $002B, $FEDB
        db $C3
        db 72
        dw $FF4E, $FF95
        db $9B
        db 0
attack_list:
        dw attack0a, attack0b, attack1a, attack1b, attack2a, attack2b, attack3a, attack3b

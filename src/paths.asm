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
        db 50
        dw $FFD7, $FE66
        db $BE
        db 47
        dw $FF9E, $FEB9
        db $B8
        db 50
        dw $FF85, $FF00
        db $AD
        db 0
entry1b:
        db 41
        dw $FF13, $00FA
        db $4F
        db 50
        dw $FFD7, $019A
        db $42
        db 47
        dw $FF9E, $0147
        db $48
        db 50
        dw $FF85, $0100
        db $53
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
        db 44
        dw $FFD2, $01D1
        db $42
        db 47
        dw $FFB3, $017D
        db $45
        db 55
        dw $FF87, $00E9
        db $53
        db 0
entry3b:
        db 41
        dw $FF06, $FF06
        db $B0
        db 44
        dw $FFD2, $FE2F
        db $BE
        db 47
        dw $FFB3, $FE83
        db $BB
        db 55
        dw $FF87, $FF17
        db $AD
        db 0
entry_list:
        dw entry0a, entry0b, entry1a, entry1b, entry2a, entry2b, entry3a, entry3b
attack0a:
        db 38
        dw $00D8, $00CA
        db $1A
        db 35
        dw $00DB, $0125
        db $2E
        db 44
        dw $0000, $0197
        db $40
        db 35
        dw $FF33, $00DB
        db $56
        db 52
        dw $FF9E, $00C5
        db $53
        db 0
attack0b:
        db 38
        dw $00D8, $FF36
        db $E6
        db 35
        dw $00DB, $FEDB
        db $D2
        db 44
        dw $0000, $FE69
        db $C0
        db 35
        dw $FF33, $FF25
        db $AA
        db 52
        dw $FF9E, $FF3B
        db $AD
        db 0
attack1a:
        db 38
        dw $00D8, $010D
        db $20
        db 32
        dw $00D0, $0190
        db $32
        db 44
        dw $0017, $01D1
        db $3F
        db 38
        dw $FF51, $0151
        db $4D
        db 49
        dw $FFA2, $009D
        db $55
        db 0
attack1b:
        db 38
        dw $00D8, $FEF3
        db $E0
        db 32
        dw $00D0, $FE70
        db $CE
        db 44
        dw $0017, $FE2F
        db $C1
        db 38
        dw $FF51, $FEAF
        db $B3
        db 49
        dw $FFA2, $FF63
        db $AB
        db 0
attack2a:
        db 38
        dw $0100, $FF36
        db $E8
        db 32
        dw $00C0, $FEC0
        db $CE
        db 35
        dw $FF8B, $FE49
        db $BA
        db 35
        dw $0075, $FE92
        db $C7
        db 58
        dw $FF12, $FEF7
        db $A7
        db 0
attack2b:
        db 38
        dw $0100, $00CA
        db $18
        db 32
        dw $00C0, $0140
        db $32
        db 35
        dw $FF8B, $01B7
        db $46
        db 35
        dw $0075, $016E
        db $39
        db 58
        dw $FF12, $0109
        db $59
        db 0
attack3a:
        db 35
        dw $00CD, $0092
        db $14
        db 67
        dw $0073, $02B0
        db $3B
        db 35
        dw $001C, $016E
        db $3E
        db 55
        dw $FF17, $00BA
        db $5F
        db 0
attack3b:
        db 35
        dw $00CD, $FF6E
        db $EC
        db 67
        dw $0073, $FD50
        db $C5
        db 35
        dw $001C, $FE92
        db $C2
        db 55
        dw $FF17, $FF46
        db $A1
        db 0
attack_list:
        dw attack0a, attack0b, attack1a, attack1b, attack2a, attack2b, attack3a, attack3b

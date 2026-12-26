"""Arrangiamenti a 3 voci (512 passi) usati da convert_classics.py:
  - toccata(): Bach, Toccata e fuga BWV 565. Melodia dal MIDI, accordi, basso e raccordi nostri.
  - grieg():   Grieg, Nell'antro del re della montagna. Tema trascritto a mano, finale nostro.
Restituiscono (basso, tema, accompagnamento): liste di note MIDI, '-' = tenuta, 0 = niente.
"""
NOTE = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}


def P(s):
    return NOTE[s[:-1]] + 12 * (int(s[-1]) + 1)


def T(s):
    return [x if x == "-" else P(x) for x in s.replace("|", " ").split()]


def toccata(rh, passo):
    """rh = note (inizio, fine, altezza) della mano destra, passo = tick per semicroma."""
    def midi(b):  # battuta b del MIDI: nota piu' alta, le pause diventano tenute
        r = []
        for s in range(b * 16, b * 16 + 16):
            o = [p for a, e, p in rh if s * passo <= a < (s + 1) * passo]
            r.append(max(o) if o else "-")
        return r

    def up(b, k):
        return [x if isinstance(x, str) else x + k for x in b]

    def fill(b, s, at=8):
        return b[:at] + T(s)

    tema=T('A5 G5 A5 - - - - - G5 F5 E5 D5 C#5 - - -');ris=T('D5 - - - - - - - - - - - - - - -')
    S=[ # (melodia, 4 accordi da un quarto)
     (tema,'Dm Dm Gm A7'),(fill(ris,'- - A4 - D5 - F5 -'),'Dm Dm Dm Dm'),
     (up(tema,-12),'Dm Dm Gm A7'),(fill(up(ris,-12),'- - F4 A4 D5 F5 A5 -'),'Dm Dm Dm Dm'),
     (midi(3),'A7 A7 A7 A7'),(fill(midi(4),'- - A4 - C#5 - E5 -'),'Gm A7 A7 A7'),
     (midi(5),'A7 A7 A7 A7'),(fill(midi(6),'- - G5 - F5 - E5 -'),'Gm A7 A7 A7'),
     (midi(7),'C7 Dm C7 Bb'),(midi(8),'A7 Gm F C7'),(fill(midi(9),'A#4 - A4 G4 E4 G4 A4 C#5'),'Dm A7 C#o A7'),(T('D5 - A4 - F4 - A4 - D5 - F5 - A5 - - -'),'Dm Dm Dm Dm'),
     (T('D5 - - - A4 - D5 - E5 F5 D5 E5 F5 G5 E5 F5'),'Dm Dm Dm Dm'),(midi(12),'Dm Gm Dm A7'),(midi(13),'Dm Dm Dm A7'),(T('D4 F4 A4 D5 F5 D5 A4 F4 E4 G4 A#4 C#5 E5 C#5 A#4 G4'),'Dm Dm C#o A7'),
     (midi(22),'C#o C#o C#o C#o'),(midi(23),'C#o C#o C#o C#o'),(midi(24),'A7 A7 A7 A7'),(midi(25),'A7 A7 C#o A7'),
     (midi(39),'Dm Dm Dm A7'),(midi(40),'Dm Dm Dm D7'),(midi(41),'Gm Gm C7 C7'),(midi(42),'F F Bb Bb'),
     (midi(43),'Gm C#o A7 A7'),(midi(44),'Dm Dm A7 Dm'),(midi(45),'A7 Dm A7 Dm'),(midi(46),'Dm Dm A7 A7'),
     (midi(105),'Dm Dm Dm Dm'),(midi(106),'Dm Dm Dm Dm'),(midi(107),'Dm Dm Dm Dm'),(T('A5 A4 E5 A4 F5 A4 G5 A4 A5 - - - A4 C#5 E5 G5'),'A7 Dm A7 A7')]
    assert len(S)==32
    # accordo: basso, terza, quinta (registro centrale), classi ammesse
    CH={'Dm':(38,'F4 A4','D F A'),'Gm':(43,'A#3 D4','G A# D'),'A7':(45,'C#4 E4','A C# E G A#'),'C7':(36,'E4 G4','C E G A#'),'Bb':(46,'D4 F4','A# D F'),
       'F':(41,'A3 C4','F A C'),'C#o':(37,'E4 G4','C# E G A#'),'D7':(38,'F#4 A4','D F# A C')}
    # Crescendo barocco serio (senza percussioni):
    #   battute  0- 3: solo tema (una voce)
    #   battute  4- 7: tema + raddoppio/controcanto (due voci, pedale muto)
    #   battute  8-11: entra il pedale d'organo grave (tre voci)
    #   battute 12-15: sviluppo contrappuntistico a tre voci
    #   battute 16-19: tensione diminuita a piena registrazione (raddoppio d'ottava + pedale)
    #   battute 20-31: pieno d'organo e cadenza finale su Re minore
    lead=[];bass=[0]*512;acc=[0]*512
    for b,(m,h) in enumerate(S):
      assert len(m)==16,b
      lead+=m
      if b<4:                    # 1 voce: solo tema
        continue
      for q,k in enumerate(h.split()):
        r,t,pc=CH[k];t3,t5=map(P,t.split());s=b*16+q*4;r+=12 if r<39 else 0
        if b>=8:                 # pedale d'organo serio (entra da battuta 8)
          if b<12:               # solenne sui tempi forti (minime/semibrevi)
            if q%2==0:bass[s]=r
          elif b<20:             # pedale sui quarti
            bass[s]=r
          else:                  # pieno d'organo: pedale + rinforzo all'ottava sul levare
            bass[s]=r
            if q%2==1:bass[s+2]=r+12
        if b>=12 and not(16<=b<20):  # accompagnamento armonico d'organo (no raddoppio)
          acc[s]=t5-12 if b<20 else t3
          if b>=20:acc[s+2]=t5
      if 4<=b<8 or 16<=b<20:     # 2 voci (battute 4-7) e piena tensione (16-19): raddoppio d'ottava
        for i,x in enumerate(m):acc[b*16+i]=0 if isinstance(x,str) else x-12
    return bass, lead, acc


def grieg():
    # temi in crome (8 per battuta), '-' = tenuta
    A='B4 C#5 D5 E5 F#5 D5 F#5 - | F5 C#5 F5 - E5 C5 E5 - | B4 C#5 D5 E5 F#5 D5 F#5 B5 | A5 F#5 D5 F#5 A5 - - -'
    B='F#5 G#5 A#5 B5 C#6 A#5 C#6 - | D6 A#5 D6 - C#6 A#5 C#6 - | F#5 G#5 A#5 B5 C#6 A#5 C#6 - | D6 A#5 D6 - C#6 - - -'
    HA='Bm Bm Bm Bm C# C# C C Bm Bm Bm Bm D D D D'.split();HB='F# F# F# F# F#+ F#+ F# F# F# F# F# F# F#+ F#+ F# F#'.split()
    def cr(t):return [x if x=='-' else P(x) for x in t.replace('|',' ').split()]
    def plain(t):return [y for x in cr(t) for y in(x,'-')]
    def dop(t,k=0):           # ogni croma ribattuta in semicrome
      o=[];p=0
      for x in cr(t):
        p=p if x=='-' else x;o+=[p,p+k]
      return o
    coda=T('''B5 - - - F#5 G5 F#5 E5 D5 E5 D5 C#5 B4 C#5 D5 E5 | B5 - - - F#5 G5 F#5 E5 D5 E5 D5 C#5 B4 C#5 D5 E5
     F#5 F#5 D5 D5 F#5 F#5 - - F5 F5 C#5 C#5 F5 F5 - - | E5 E5 C5 C5 E5 E5 - - F#5 F#5 A#4 A#4 F#5 F#5 - -
     B5 - - - F#5 G5 F#5 E5 D5 E5 D5 C#5 B4 C#5 D5 E5 | B5 - - - F#5 G5 F#5 E5 D5 E5 D5 C#5 B4 C#5 D5 E5
     F#5 B4 F#5 B4 G5 B4 G5 B4 A5 C#5 A5 C#5 A#5 C#5 A#5 C#5 | B5 - - - B5 - - - B5 F#5 D5 B4 A#4 C#5 F#5 A#5''')
    HC='Bm Bm Bm Bm Bm Bm Bm Bm Bm Bm C# C# C C F# F# Bm Bm Bm Bm Bm Bm Bm Bm Bm Em D F# Bm Bm Bm F#'.split()
    parti=[(plain(A),HA,0),(dop(A),HA,1),(plain(B),HB,0),(dop(B),HB,1),(dop(A,-12),HA,1),(dop(A),HA,1),(coda,HC,1)]
    CH={'Bm':(47,'D4 F#4','B D F#'),'C#':(49,'F4 G#4','C# F G#'),'C':(48,'E4 G4','C E G'),'D':(50,'F#4 A4','D F# A'),'F#':(42,'A#3 C#4','F# A# C#'),'F#+':(42,'A#3 D4','F# A# D'),'Em':(52,'E4 G4','E G B')}
    lead=[];harm=[]
    for m,h,v in parti:
      assert len(m)==len(h)*4,(len(m),len(h));lead+=m;harm+=[(k,v) for k in h]
    assert len(lead)==512
    bass=[0]*512;acc=[0]*512
    for q,(k,v) in enumerate(harm):
      r,t,pc=CH[k];t3,t5=map(P,t.split());s=q*4;five=r+7 if k!='F#+' else r+8
      lo=r if q%2==0 else five-(12 if five>54 else 0)     # fondamentale e quinta, come nell'originale
      for d,b,a in((0,lo,t5),(2,r+12,t3))+(((3,r+12,t5),) if v and q%2 else ()):bass[s+d]=b;acc[s+d]=a
    return bass, lead, acc

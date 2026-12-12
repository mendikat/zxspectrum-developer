; =====================================================================
;  STRUGGLE - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde STRUGGLE.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara el generador de numeros al azar
;    49155  juega una partida completa; devuelve en BC los puntos / 10
;    49158  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;    49160  dibuja la nave, los objetivos y los enemigos en la presentacion
;    49163  dibuja el motivo de la portada (figuras del juego)
;
;  La nave vuela hacia la derecha sobre un terreno que se desplaza solo.
;  Dispara hacia delante (Z) y suelta bombas (X). Hay que atravesar cinco
;  zonas y destruir la base de la sexta:
;    1  montanas con cohetes que despegan al acercarse la nave
;    2  platillos volantes en ondas que persiguen la altura de la nave
;    3  meteoros que cruzan muy deprisa: no se pueden destruir
;    4  cueva con techo y suelo; los cohetes despegan
;    5  pasillos con paredes a escalones
;    6  la base aparece cada 40 columnas hasta que se destruye
;  La barra de la fila 1 numera las zonas: la actual en rojo.
;  El fuel se gasta solo; los depositos que se destruyen lo rellenan.
;  Sin fuel la nave cae. Al perder una vida se repite la zona desde
;  el principio. Destruida la base se empieza otro nivel, mas dificil.
;
;  Pantalla en celdas: fila 0 marcador, fila 1 zonas, filas 2-21 zona de
;  juego, fila 22 fuel, fila 23 vidas y nivel.
;  El terreno se desplaza una celda cada tres pasos y se dibuja en la
;  columna 31 a partir de las alturas que da el generador. Las celdas
;  del cielo son brillantes y las del terreno y los objetos no: asi
;  saben los sprites donde pueden pintar su color y donde chocan.
;  El juego avanza a 25 pasos por segundo.
; =====================================================================

FLOOR   EQU $F000       ; 32 bytes: fila del suelo en cada columna
CEIL    EQU $F020       ; 32 bytes: ultima fila del techo (1 = no hay)
OBJS    EQU $F040       ; objetos del suelo: NOBJ x 4 bytes
NOBJ    EQU 16
SPRS    EQU $F100       ; sprites: NSPR x 16 bytes
NSPR    EQU 14

SKY     EQU $47         ; celda de cielo (brillante)
SHIPAT  EQU $45         ; color de la nave
BASEAT  EQU $86         ; la base parpadea
FUELMAX EQU 216         ; 27 celdas de 8 pixeles
FUELC   EQU 5           ; primera columna de la barra de fuel
FUELN   EQU 27          ; celdas de la barra
PLEN    EQU 224         ; columnas de cada zona
SCRT    EQU 3           ; pasos entre desplazamientos del terreno
SHX0    EQU 16          ; salida de la nave (x)

; Objeto (IX): +0 tipo (0 no hay, 1 cohete, 2 deposito, 3 radar,
; 4 base), +1 columna (la de la izquierda), +2 fila de arriba
; Sprite (IX): +0 tipo (0 libre, 1 laser, 2 bomba, 3 cohete, 4 platillo,
; 5 meteoro, 6 explosion), +1 x, +2 y, +3 altura media del platillo,
; +4 edad o cuenta, +5 se mueve con el terreno, +6 dibujado,
; +7 x y +8 y donde se dibujo, +9/+10 dibujo, +11 ancho en bytes, +12 alto

        ORG 49152
        jp setup
        jp game
hiscore: dw 0
        jp titlegfx
        jp titleart     ; 49163: dibuja el motivo de la portada
; ---- TITLEART BEGIN (motivo de la portada; generado por un script: no editar a mano)
; Dibuja las figuras de tadat: y (pixel), columna, ancho (bytes),
; alto (filas), atributo y los datos; 255 termina. Cada figura esta
; dentro de una fila de caracteres y se dibuja con OR.
titleart: ld hl,tadat
tar1:   ld a,(hl)
        cp 255
        ret z
        ld (tary),a
        ld d,a
        inc hl
        ld a,(hl)
        ld (tarx),a
        inc hl
        ld a,(hl)
        ld (tarw),a
        inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        ld (tarat),a
        inc hl
tar2:   push de
        ld a,d                  ; DE = direccion de pantalla de (tarx, D)
        rra
        rra
        rra
        and $18
        ld b,a
        ld a,d
        and 7
        or b
        or $40
        ld b,a
        ld a,d
        rla
        rla
        and $E0
        ld e,a
        ld a,(tarx)
        or e
        ld e,a
        ld d,b
        ld a,(tarw)
        ld b,a
tar3:   ld a,(de)
        or (hl)
        ld (de),a
        inc hl
        inc e
        djnz tar3
        pop de
        inc d
        dec c
        jr nz,tar2
        push hl
        ld a,(tary)             ; atributo de la fila de caracteres
        and $F8
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld a,(tarx)
        or l
        ld l,a
        ld a,h
        or $58
        ld h,a
        ld a,(tarw)
        ld b,a
        ld a,(tarat)
tar4:   ld (hl),a
        inc l
        djnz tar4
        pop hl
        jr tar1
tary:   db 0
tarx:   db 0
tarw:   db 0
tarat:  db 0
tadat:
        db 105,1,4,7,$45
        db $C0,$00,$00,$00,$E3,$C0,$00,$00,$7F,$FC,$00,$00,$FF,$FF,$03,$E0
        db $7F,$F8,$00,$00,$E0,$00,$00,$00,$C0,$00,$00,$00
        db 106,12,2,6,$44
        db $07,$E0,$1B,$D8,$7F,$FE,$DB,$6D,$7F,$FE,$1F,$F8
        db 104,23,2,8,$42
        db $1E,$40,$7F,$12,$F7,$C8,$FF,$F2,$FD,$F9,$FF,$C8,$7F,$12,$1E,$40
        db 113,6,1,2,$45
        db $C0,$C0
        db 112,12,2,2,$44
        db $04,$20,$08,$10
        db 121,4,4,7,$47
        db $01,$80,$01,$80,$03,$C0,$03,$C0,$03,$C0,$03,$C0,$02,$40,$02,$40
        db $03,$C0,$03,$C0,$03,$C0,$03,$C0,$03,$C0,$03,$C0
        db 121,9,4,7,$44
        db $00,$01,$00,$00,$00,$01,$A0,$00,$00,$0D,$F0,$00,$00,$0F,$F4,$00
        db $00,$6F,$FE,$00,$00,$7F,$FE,$80,$03,$7F,$FF,$D0
        db 122,15,2,6,$46
        db $07,$E0,$1F,$F8,$7F,$FE,$FF,$FF,$8A,$8B,$BA,$BB
        db 120,18,2,8,$45
        db $40,$00,$20,$30,$10,$70,$08,$F0,$05,$F0,$03,$F0,$07,$F0,$1F,$E0
        db 123,22,3,5,$44
        db $00,$04,$00,$00,$34,$00,$00,$3E,$80,$01,$FF,$80,$01,$FF,$D0
        db 123,27,2,5,$46
        db $01,$80,$01,$80,$03,$C0,$0F,$F0,$1D,$B8
        db 129,0,3,7,$44
        db $00,$08,$00,$00,$4D,$00,$00,$7D,$00,$03,$7F,$A0,$03,$FF,$E0,$1B
        db $FF,$F4,$1F,$FF,$FE
        db 128,4,4,8,$47
        db $03,$C0,$03,$C0,$03,$C0,$03,$C0,$03,$C0,$03,$C0,$07,$E0,$07,$E0
        db $07,$E0,$07,$E0,$0D,$B0,$0D,$B0,$09,$90,$09,$90,$08,$10,$08,$10
        db 128,8,6,8,$44
        db $00,$03,$FF,$FF,$D0,$00,$00,$1F,$FF,$FF,$FA,$00,$00,$1F,$FF,$FF
        db $FA,$00,$00,$FF,$FF,$FF,$FF,$40,$04,$FF,$FF,$FF,$FF,$40,$07,$FF
        db $FF,$FF,$FF,$E8,$27,$FF,$FF,$FF,$FF,$F8,$3F,$FF,$FF,$FF,$FF,$FD
        db 128,15,2,8,$46
        db $9A,$9B,$BA,$BB,$B8,$89,$FF,$FF,$7F,$FE,$20,$04,$20,$04,$FF,$FF
        db 128,18,2,8,$45
        db $3F,$C0,$03,$00,$03,$00,$1F,$E0,$3F,$F0,$67,$98,$67,$98,$FF,$FC
        db 128,21,5,8,$44
        db $00,$0F,$FF,$F0,$00,$00,$0F,$FF,$FA,$00,$00,$7F,$FF,$FE,$00,$00
        db $7F,$FF,$FF,$40,$03,$FF,$FF,$FF,$C0,$03,$FF,$FF,$FF,$E8,$1F,$FF
        db $FF,$FF,$F8,$1F,$FF,$FF,$FF,$FD
        db 128,27,2,8,$46
        db $3F,$FC,$36,$6C,$7F,$FE,$49,$92,$7F,$FE,$FF,$FF,$DB,$DB,$FF,$FF
        db 129,30,2,7,$44
        db $00,$40,$03,$C0,$03,$E0,$03,$E8,$1F,$F8,$1F,$FC,$1F,$FD
        db 136,0,32,8,$44
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db $B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6
        db $DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db $B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6
        db $DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db $B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6
        db $DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db $B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6
        db $DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB
        db 144,0,32,8,$44
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db $B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6
        db $DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db $B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6
        db $DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db $B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6
        db $DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db $B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6
        db $DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db $B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6
        db $DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB
        db $6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D,$B6,$DB,$6D
        db 255
; ---- TITLEART END

; ---------------------------------------------------------------------
;  Utilidades
; ---------------------------------------------------------------------
setup:  ld a,r
        ld l,a
        ld h,$5B
        ld (rseed),hl
        ret

rnd:    push hl
        ld hl,(rseed)
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (rseed),hl
        pop hl
        ret

tabidx: add a,l
        ld l,a
        jr nc,ti1
        inc h
ti1:    ld a,(hl)
        ret

addhla: add a,l
        ld l,a
        ret nc
        inc h
        ret

; B = fila, C = columna -> HL en la pantalla / en los atributos
scraddr: ld a,b
        and $18
        or $40
        ld h,a
        ld a,b
        and 7
        rrca
        rrca
        rrca
        or c
        ld l,a
        ret
attraddr: ld a,b
        rrca
        rrca
        rrca
        ld l,a
        and 3
        or $58
        ld h,a
        ld a,l
        and $E0
        or c
        ld l,a
        ret
; B = y en pixeles, C = columna -> HL
pixaddr: ld a,b
        and 7
        ld h,a
        ld a,b
        rra
        rra
        rra
        and $18
        or h
        or $40
        ld h,a
        ld a,b
        rla
        rla
        and $E0
        or c
        ld l,a
        ret

; A = caracter en B, C (fila, columna); avanza C
printat: push bc
        push de
        push hl
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,$3C00
        add hl,de
        ex de,hl
        call scraddr
        ld b,8
pa1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pa1
        pop hl
        pop de
        pop bc
        inc c
        ret

prints: ld a,(hl)
        or a
        ret z
        call printat
        inc hl
        jr prints

; HL = valor: 5 cifras en B, C
pnum5:  ld de,10000
        call pdig
        ld de,1000
        call pdig
        ld de,100
        call pdig
        ld de,10
        call pdig
        ld a,l
        add a,'0'
        jp printat
pdig:   ld a,'0'
pd1:    or a
        sbc hl,de
        jr c,pd2
        inc a
        jr pd1
pd2:    add hl,de
        jp printat

; A = 0-99: dos cifras en B, C
print2: ld d,'0'-1
p2a:    inc d
        sub 10
        jr nc,p2a
        add a,10+'0'
        ld e,a
        ld a,d
        call printat
        ld a,e
        jp printat

; B = fila, C = columna, E = celdas, A = atributo
fillattr: push af
        call attraddr
        pop af
fa1:    ld (hl),a
        inc hl
        dec e
        jr nz,fa1
        ret

; HL = 8 bytes: dibujo de una celda en B, C con el atributo A
putglyph: push af
        ex de,hl
        call scraddr
        push bc
        ld b,8
pg1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pg1
        pop bc
        call attraddr
        pop af
        ld (hl),a
        ld e,a                  ; en la columna 31 se esconde (tinta y papel
        ld a,c                  ; negros, mismo brillo) y el atributo de
        cp 31                   ; verdad se guarda en colbuf hasta que pasa
        ret nz                  ; a la 30
        push hl
        ld hl,colbuf
        ld a,b
        call addhla
        ld (hl),e
        pop hl
        ld a,e
        and $40
        ld (hl),a
        ret

; ---------------------------------------------------------------------
;  Sprites: dibujo con O exclusivo en cualquier pixel
; ---------------------------------------------------------------------
; HL = dibujo (filas de E bytes), B = y, C = x, D = alto, E = ancho (1-2),
; A = color para las celdas de cielo que tapa (0 no las colorea).
; Con smode = 1 no dibuja: mira si algun pixel cae sobre un pixel de una
; celda no brillante (terreno u objeto); entonces hitf = 1 y hitr, hitc
; dicen la celda.
spr:    ld (scolr),a
        ld (sgp),hl
        ld a,e
        ld (swid),a
        ld a,c
        and 7
        ld (ssh),a
        ld a,c
        rrca
        rrca
        rrca
        and 31
        ld (scol),a
        ld a,b
        ld (sy0),a
        ld a,d
        ld (shgt),a
        ld (sh0),a
        ld a,(smode)            ; camino rapido: dibujo entero en la zona
        or a                    ; de juego y sin mirar choques
        jr nz,spr1
        ld a,(scol)
        cp 30
        jr nc,spr1
        ld a,b
        cp 16
        jr c,spr1
        add a,d
        jr c,spr1
        cp 177
        jr c,sprfast
spr1:   ld a,b
        ld (scury),a
        ld hl,(sgp)
        ld d,(hl)
        inc hl
        ld e,0
        ld a,(swid)
        dec a
        jr z,spr2
        ld e,(hl)
        inc hl
spr2:   ld (sgp),hl
        ld a,b
        cp 16
        jr c,spr6
        cp 176
        jr nc,spr6
        ld c,0
        ld a,(ssh)
        or a
        jr z,spr4
spr3:   srl d
        rr e
        rr c
        dec a
        jr nz,spr3
spr4:   ld a,c
        ld (sb2),a
        ld a,(scol)
        ld c,a
        ld (scc),a
        call pixaddr
        ld a,d
        call spb
        ld a,e
        call spb
        ld a,(sb2)
        call spb
spr6:   ld a,(scury)
        inc a
        ld b,a
        ld hl,shgt
        dec (hl)
        jr nz,spr1
        ld a,(smode)
        or a
        ret nz
        ld a,(scolr)
        or a
        ret z
        jp sprcolour

sprfast: ld a,(scol)
        ld c,a
        call pixaddr
        ld de,(sgp)
        ld a,(shgt)
        ld b,a
sf1:    push bc
        push de
        ld a,(de)
        ld b,a
        ld c,0
        ld a,(swid)
        dec a
        jr z,sf2
        inc de
        ld a,(de)
sf2:    ld e,a
        ld d,b
        ld a,(ssh)
        or a
        jr z,sf4
        ld b,a
sf3:    srl d
        rr e
        rr c
        djnz sf3
sf4:    ld a,(hl)
        xor d
        ld (hl),a
        inc l
        ld a,(hl)
        xor e
        ld (hl),a
        inc l
        ld a,(hl)
        xor c
        ld (hl),a
        dec l
        dec l
        pop de
        inc de
        ld a,(swid)
        dec a
        jr z,sf5
        inc de
sf5:    inc h                   ; una linea mas abajo
        ld a,h
        and 7
        jr nz,sf6
        ld a,l
        add a,32
        ld l,a
        jr c,sf6
        ld a,h
        sub 8
        ld h,a
sf6:    pop bc
        djnz sf1
        ld a,(scolr)
        or a
        ret z
        jp sprcolour

; A = byte del sprite para la direccion HL, columna scc
spb:    or a
        jr z,spb3
        ld c,a
        ld a,(scc)
        cp 32
        jr nc,spb3
        ld a,(smode)
        or a
        jr nz,spb1
        ld a,(hl)
        xor c
        ld (hl),a
        jr spb3
spb1:   ld a,(hl)
        and c
        jr z,spb3
        push hl
        push bc
        ld a,(scury)
        rrca
        rrca
        rrca
        and 31
        ld b,a
        ld a,(scc)
        ld c,a
        call attraddr
        bit 6,(hl)
        jr nz,spb2
        ld a,(hitf)
        or a
        jr nz,spb2
        inc a
        ld (hitf),a
        ld a,b
        ld (hitr),a
        ld a,c
        ld (hitc),a
spb2:   pop bc
        pop hl
spb3:   inc l
        ld a,(scc)
        inc a
        ld (scc),a
        ret

; Colorea las celdas de cielo (brillantes) que ocupa el ultimo sprite
sprcolour: ld a,(sy0)
        rrca
        rrca
        rrca
        and 31
        ld b,a
        ld a,(sy0)
        ld c,a
        ld a,(sh0)
        dec a
        add a,c
        rrca
        rrca
        rrca
        and 31
        sub b
        inc a
        ld d,a
        ld a,(ssh)
        or a
        ld a,(swid)
        jr z,sc0
        inc a
sc0:    ld e,a
scrow:  ld a,b
        cp 2
        jr c,scnext
        cp 22
        jr nc,scnext
        ld a,(scol)
        ld c,a
        push de
        push bc
        call attraddr
        pop bc
sccol:  ld a,c
        cp 32
        jr nc,sc2
        bit 6,(hl)
        jr z,sc1
        ld a,(scolr)
        ld (hl),a
sc1:    inc hl
        inc c
        dec e
        jr nz,sccol
sc2:    pop de
scnext: inc b
        dec d
        jr nz,scrow
        ret

; Como spr, pero solo mira si choca: Z si no hay choque
testspr: ld a,1
        ld (smode),a
        xor a
        ld (hitf),a
        call spr
        xor a
        ld (smode),a
        ld a,(hitf)
        or a
        ret

; ---------------------------------------------------------------------
;  Marcador
; ---------------------------------------------------------------------
drawscore: ld hl,(score)
        ld bc,7
        call pnum5
        ld a,'0'
        jp printat
drawhi: ld hl,(hiscore)
        ld bc,25
        call pnum5
        ld a,'0'
        jp printat

; A = puntos / 10
addscore: ld e,a
        ld d,0
        ld hl,(score)
        add hl,de
        ld (score),hl
        call drawscore
        ld hl,(score)           ; una sola nave mas, a los 10000 puntos
        ld de,(nextx)
        or a
        sbc hl,de
        jr c,as1
        ld hl,$FFFF
        ld (nextx),hl
        ld a,(lives)
        cp 9
        jr nc,as1
        inc a
        ld (lives),a
        call drawlives
        ld bc,40*256+30
        call tone
        ld bc,40*256+20
        call tone
as1:    ld hl,(score)
        ld de,(hiscore)
        or a
        sbc hl,de
        ret c
        ret z
        ld hl,(score)
        ld (hiscore),hl
        jp drawhi

drawlives: ld hl,txtlives
        ld bc,23*256+0
        call prints
        ld a,(lives)
        jp print2

drawvuelta: ld hl,txtvuelta
        ld bc,23*256+24
        call prints
        ld a,(vuelta)
        inc a
        jp print2

; Zonas en la fila 1: las pasadas en verde, la actual en rojo
drawbar: ld hl,txtzones
        ld bc,1*256+1
        call prints
        ld b,0
db1:    ld a,(phase)
        cp b
        ld a,$44
        jr z,db2
        jr nc,db4
        ld a,b
        and 1
        ld a,$4F
        jr z,db4
        ld a,$68
        jr db4
db2:    ld a,$56
db4:    push bc
        ld c,a
        ld a,b
        add a,a
        add a,a
        add a,b
        inc a
        ld b,1
        ld e,c
        ld c,a
        ld a,e
        ld e,5
        call fillattr
        pop bc
        inc b
        ld a,b
        cp 6
        jr nz,db1
        ret

; Barra de fuel en la fila 22: amarilla, roja cuando queda poco
drawfuel: ld a,(fuel)
        ld e,a
        ld c,FUELC
        ld a,$46
        ld (fuelat),a
        ld a,e
        cp 48
        jr nc,df0
        ld a,$42
        ld (fuelat),a
df0:    ld a,e
        cp 8
        jr c,df1
        sub 8
        ld e,a
        ld d,$FF
        jr df2
df1:    ld hl,partab
        call tabidx
        ld d,a
        ld e,0
df2:    ld b,22
        call scraddr
        ld (hl),0
        inc h
        ld b,6
df3:    ld (hl),d
        inc h
        djnz df3
        ld (hl),0
        ld b,22
        call attraddr
        ld a,(fuelat)
        ld (hl),a
        inc c
        ld a,c
        cp FUELC+FUELN
        jr nz,df0
        ret

drawhud: ld hl,txtpts
        ld bc,0
        call prints
        ld hl,txtrec
        ld bc,18
        call prints
        ld hl,txtfuel
        ld bc,22*256+0
        call prints
        ld hl,txtname
        ld bc,23*256+11
        call prints
        ld bc,0
        ld e,6
        ld a,$42
        call fillattr
        ld bc,18
        ld e,6
        ld a,$42
        call fillattr
        ld bc,22*256+0
        ld e,4
        ld a,$46
        call fillattr
        ld bc,23*256+0
        ld e,6
        ld a,$45
        call fillattr
        ld bc,23*256+11
        ld e,8
        ld a,$43
        call fillattr
        ld bc,23*256+24
        ld e,8
        ld a,$45
        call fillattr
        call drawscore
        call drawhi
        call drawlives
        call drawvuelta
        call drawbar
        jp drawfuel

; ---------------------------------------------------------------------
;  Teclado y sonido
; ---------------------------------------------------------------------
; Bits: 0 izquierda (O, 5), 1 derecha (P, 8), 2 arriba (Q, 7),
; 3 abajo (A, 6), 4 dispara (Z, 0), 5 bomba (X, 0), 6 CAPS+ESPACIO,
; 7 ENTER
readkeys: ld c,0
        ld a,$DF
        in a,($FE)
        rra
        jr c,rk1
        set 1,c
rk1:    rra
        jr c,rk2
        set 0,c
rk2:    ld a,$FB
        in a,($FE)
        rra
        jr c,rk3
        set 2,c
rk3:    ld a,$FD
        in a,($FE)
        rra
        jr c,rk4
        set 3,c
rk4:    ld a,$FE
        in a,($FE)
        ld b,a
        rra
        rra
        jr c,rk5
        set 4,c
rk5:    rra
        jr c,rk6
        set 5,c
rk6:    ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,rk7
        set 0,c
rk7:    ld a,$EF
        in a,($FE)
        bit 0,a
        jr nz,rk7a
        ld a,c
        or $30
        ld c,a
        ld a,$EF
        in a,($FE)
rk7a:   bit 2,a
        jr nz,rk8
        set 1,c
rk8:    bit 3,a
        jr nz,rk9
        set 2,c
rk9:    bit 4,a
        jr nz,rk10
        set 3,c
rk10:   ld a,$BF
        in a,($FE)
        rra
        jr c,rk11
        set 7,c
rk11:   ld a,$7F
        in a,($FE)
        rra
        jr c,rk12
        bit 0,b
        jr nz,rk12
        set 6,c
rk12:   ld a,c
        ret

; B = ciclos, C = semiperiodo
tone:   ld a,$10
        out ($FE),a
        ld d,c
tn1:    dec d
        jr nz,tn1
        xor a
        out ($FE),a
        ld d,c
tn2:    dec d
        jr nz,tn2
        djnz tone
        ret
; B = duracion
noise:  call rnd
        and $10
        out ($FE),a
        ld c,10
nz1:    dec c
        jr nz,nz1
        djnz noise
        xor a
        out ($FE),a
        ret

waittick: ld hl,23672
wt1:    ld a,(lastf)
        ld b,a
        ld a,(hl)
        sub b
        cp 2
        jr nc,wt2
        halt
        jr wt1
wt2:    cp 6                    ; el paso con desplazamiento tarda mas:
        jr c,wt3                ; el siguiente recupera el tiempo, pero si
        ld a,(hl)               ; se va muy atras vuelve a empezar la cuenta
        sub 2
        ld (lastf),a
wt3:    ld a,(lastf)
        add a,2
        ld (lastf),a
        ret

waitn:  push bc
        call waittick
        pop bc
        djnz waitn
        ret

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   ld hl,0
        ld (score),hl
        ld hl,1000
        ld (nextx),hl
        ld a,3
        ld (lives),a
        xor a
        ld (phase),a
        ld (vuelta),a
        ld (smode),a
        call clrscr
        call drawhud
gm1:    call startphase
        call ready
gm2:    call waittick
        ld hl,scrtk
        dec (hl)
        jr nz,gm3
        ld (hl),SCRT
        call doscroll
gm3:    call readkeys
        ld (keys),a
        bit 6,a
        jr nz,gend
        bit 7,a
        call nz,pause
        call shipupd
        call sprupd
        call launch
        call spawn
        call shipcoll
        call drawall
        ld a,(dead)
        or a
        jr z,gm5
        call shipdie
        ld hl,lives
        dec (hl)
        call drawlives
        ld a,(lives)
        or a
        jr z,gend
        jr gm1
gm5:    ld a,(basedone)
        or a
        jr z,gm2
        call basewin
        xor a
        ld (phase),a
        ld hl,vuelta
        inc (hl)
        call drawvuelta
        jr gm1
gend:   xor a
        out ($FE),a
        ld bc,(score)
        ret

pause:  ld hl,txtpause
        ld bc,23*256+11
        call prints
pz1:    call readkeys
        bit 7,a
        jr nz,pz1
pz2:    call readkeys
        bit 7,a
        jr z,pz2
pz3:    call readkeys
        bit 7,a
        jr nz,pz3
        ld a,(23672)
        ld (lastf),a
        ld hl,txtname
        ld bc,23*256+11
        jp prints

clrscr: ld hl,$4000
        ld de,$4001
        ld bc,$17FF
        ld (hl),0
        ldir
        ld hl,$5800
        ld de,$5801
        ld bc,$2FF
        ld (hl),SKY
        ldir
        ret

; Borra la zona de juego (filas 2-21)
clrplay: ld b,2
cp1:    ld c,0
        call scraddr
        ld d,8
cp2:    push hl
        ld e,32
cp3:    ld (hl),0
        inc l
        dec e
        jr nz,cp3
        pop hl
        inc h
        dec d
        jr nz,cp2
        inc b
        ld a,b
        cp 22
        jr nz,cp1
        ld hl,$5840
        ld de,$5841
        ld bc,639
        ld (hl),SKY
        ldir
        ret

; Empieza (o repite) la zona actual
startphase: call clrplay
        ld hl,FLOOR
        ld de,FLOOR+1
        ld bc,$1FF
        ld (hl),0
        ldir
        call setparams
        ld a,(pfmax)
        dec a
        ld (gnf),a
        ld a,(pcmax)
        cp 2
        ld a,1
        jr c,st1
        ld a,(pcmin)
        inc a
st1:    ld (gnc),a
        ld hl,0
        ld (pcol),hl
        xor a
        ld (objcool),a
        ld (basepend),a
        ld (dcol),a
        inc a
        ld (prefil),a
        ld a,8                  ; en MUROS, la salida sin escalones
        ld (wallrun),a
st2:    call emitcol
        ld hl,dcol
        inc (hl)
        ld a,(hl)
        cp 32
        jr c,st2
        xor a
        ld (prefil),a
        ld (dead),a
        ld (basedone),a
        ld (shdrawn),a
        ld (lcool),a
        ld (bcool),a
        ld a,SHX0
        ld (sx),a
        ld a,(FLOOR+3)          ; la nave sale entre el techo y el suelo
        ld b,a
        ld a,(CEIL+3)
        add a,b
        and $FE
        add a,a
        add a,a
        sub 4
        ld (sy),a
        ld a,FUELMAX
        ld (fuel),a
        ld a,1
        ld (fuelt),a
        ld a,SCRT
        ld (scrtk),a
        ld a,30
        ld (spawnt),a
        call drawbar
        jp drawfuel

; Copia los datos de la zona y ajusta la dificultad a la vuelta
setparams: ld a,(phase)
        ld l,a
        add a,a
        add a,a
        add a,l
        add a,a
        ld hl,phtab
        call addhla
        ld de,pfmin
        ld bc,10
        ldir
        ld hl,g_fsurf
        ld (gfsurf),hl
        ld hl,g_csurf
        ld (gcsurf),hl
        ld hl,g_int
        ld (gint),hl
        ld a,(phase)
        cp 4
        jr nz,sp1
        ld hl,g_brick
        ld (gfsurf),hl
        ld (gcsurf),hl
        ld (gint),hl
sp1:    cp 5
        jr nz,sp2
        ld a,16
        ld (bcnt),a
sp2:    ld a,(vuelta)
        cp 3
        jr c,sp3
        ld a,3
sp3:    ld b,a
        add a,a
        add a,a
        ld c,a                  ; C = vuelta x 4
        ld a,(phase)
        ld hl,lchtab
        call tabidx
        or a
        jr nz,sp4
        ld a,b                  ; desde la segunda vuelta despegan en todas
        or a
        jr z,sp5
        ld a,4
sp4:    add a,c
sp5:    ld (lchance),a
        ld a,3
        sub b
        cp 2
        jr nc,sp6
        ld a,2
sp6:    ld (fdrain),a
        ld a,20
        sub c
        ld (uforate),a
        ld a,7
        sub b
        ld (metrate),a
        ret

; Musica de salida con la nave quieta
ready:  call drawall
        ld hl,fanfare
rd1:    ld a,(hl)
        or a
        jr z,rd2
        ld c,a
        inc hl
        ld b,(hl)
        inc hl
        push hl
        call tone
        pop hl
        jr rd1
rd2:    ld a,(23672)
        ld (lastf),a
        ret

; ---------------------------------------------------------------------
;  Terreno
; ---------------------------------------------------------------------
; Desplaza la zona de juego una celda a la izquierda y dibuja la nueva
; columna 31
; Los sprites no se borran: se desplazan con la pantalla y, en cuanto
; se ha movido el ultimo tercio que tocan, se vuelven a poner en su sitio
doscroll: call scrprep          ; fila a fila: sus 8 lineas y su color
        ld b,2
dsr:    push bc
        ld c,1
        call scraddr
        ld c,8
dsl:    push bc
        push hl
        ld d,h
        ld e,l
        dec e
        call LDI31
        pop hl
        pop bc
        inc h
        dec c
        jr nz,dsl
        pop bc
        push bc
        ld c,1
        call attraddr
        ld d,h
        ld e,l
        dec e
        call LDI31
        dec de                  ; la columna 30 recibe su color de verdad;
        pop bc                  ; la 31 sigue a oscuras
        push bc
        ld hl,colbuf
        ld a,b
        call addhla
        ld a,(hl)
        ld (de),a
        pop bc
        ld a,b
        ld c,64
        cp 7
        jr z,dsf
        ld c,128
        cp 15
        jr z,dsf
        ld c,0
        cp 21
        jr nz,dsn
dsf:    push bc
        ld a,c
        call fixspr
        pop bc
dsn:    inc b
        ld a,b
        cp 22
        jr nz,dsr
        ld hl,FLOOR+1
        ld de,FLOOR
        ld bc,63
        ldir
        ld ix,OBJS              ; los objetos se mueven con el terreno
        ld b,NOBJ
        ld de,4
ds1:    ld a,(ix+0)
        or a
        jr z,ds2
        dec (ix+1)
        ld a,(ix+1)
        inc a
        jr nz,ds2
        ld (ix+0),0
ds2:    add ix,de
        djnz ds1
        ld ix,SPRS              ; y los sprites pegados al suelo
        ld b,NSPR
        ld de,16
ds3:    ld a,(ix+0)
        or a
        jr z,ds4
        ld a,(ix+5)
        or a
        jr z,ds4
        ld a,(ix+1)
        sub 8
        ld (ix+1),a
        jr nc,ds4
        ld (ix+0),0
ds4:    add ix,de
        djnz ds3
        ld a,31
        ld (dcol),a
        jp emitcol

; Antes de desplazar: borra los sprites que no caben enteros despues
; (x < 8 o x >= 232); los que van con el terreno siguen bien donde
; queden; los demas quedan pendientes de volver a su sitio (dibujado = 2)
scrprep: ld a,(shdrawn)
        or a
        jr z,sq1
        ld a,(shdx)
        call scrfits
        jr c,sq0
        ld a,2
        ld (shdrawn),a
        jr sq1
sq0:    call eraseship
sq1:    ld ix,SPRS
        ld b,NSPR
sq2:    push bc
        ld a,(ix+6)
        or a
        jr z,sq5
        ld a,(ix+7)
        call scrfits
        jr nc,sq3
        call erase1
        jr sq5
sq3:    ld a,(ix+5)
        or a
        jr z,sq4
        ld a,(ix+7)
        sub 8
        ld (ix+7),a
        jr sq5
sq4:    ld (ix+6),2
sq5:    ld de,16
        add ix,de
        pop bc
        djnz sq2
        ret
; Acarreo si el sprite en x = A no puede ir con el desplazamiento: si
; toca la columna 0 (se perderia) o la 31 (se vuelve a dibujar)
scrfits: cp 8
        ret c
        cp 232
        ccf
        ret

; Pone en su sitio los sprites pendientes que acaban antes de la linea A
; (0 = todos)
fixspr: ld (fixlim),a
        ld a,(shdrawn)
        cp 2
        jr nz,fs1
        ld a,(shdy)
        add a,7
        call fixok
        jr nc,fs1
        ld hl,shipg
        ld a,(shdy)
        ld b,a
        ld a,(shdx)
        sub 8
        ld c,a
        ld de,$0802
        ld a,SKY
        call spr
        ld hl,shipg
        ld a,(shdy)
        ld b,a
        ld a,(shdx)
        ld c,a
        ld de,$0802
        ld a,SHIPAT
        call spr
        ld a,1
        ld (shdrawn),a
fs1:    ld ix,SPRS
        ld b,NSPR
fs2:    push bc
        ld a,(ix+6)
        cp 2
        jr nz,fs3
        ld a,(ix+8)
        add a,(ix+12)
        dec a
        call fixok
        jr nc,fs3
        ld l,(ix+9)
        ld h,(ix+10)
        ld b,(ix+8)
        ld a,(ix+7)
        sub 8
        ld c,a
        ld d,(ix+12)
        ld e,(ix+11)
        ld a,SKY
        call spr
        call sprlook
        ld l,(ix+9)
        ld h,(ix+10)
        ld b,(ix+8)
        ld c,(ix+7)
        ld d,(ix+12)
        ld e,(ix+11)
        call spr
        ld (ix+6),1
fs3:    ld de,16
        add ix,de
        pop bc
        djnz fs2
        ret
; Acarreo si la linea A queda antes del limite
fixok:  ld b,a
        ld a,(fixlim)
        or a
        scf
        ret z
        ld c,a
        ld a,b
        cp c
        ret

; La siguiente columna del generador pasa a la columna dcol
emitcol: ld a,(gnf)
        ld (gcf),a
        ld a,(gnc)
        ld (gcc),a
        ld a,(dcol)
        or a
        jr nz,ec1
        ld a,(gcf)
        ld (gpf),a
        ld a,(gcc)
        ld (gpc),a
        jr ec2
ec1:    dec a
        ld hl,FLOOR
        call addhla
        ld a,(hl)
        ld (gpf),a
        ld de,32
        add hl,de
        ld a,(hl)
        ld (gpc),a
ec2:    call genstep
        ld a,(dcol)
        ld hl,FLOOR
        call addhla
        ld a,(gcf)
        ld (hl),a
        ld de,32
        add hl,de
        ld a,(gcc)
        ld (hl),a
        call drawterr
        ld a,(basepend)         ; mitad derecha de un objeto ancho
        or a
        jr z,ec3
        xor a
        ld (basepend),a
        ld a,2
        ld (ohw),a
        ld a,(pendat)
        ld (ohat),a
        ld a,(pendrow)
        ld b,a
        ld a,(dcol)
        ld c,a
        ld hl,(pendg)
        ld a,1
        call objhalf
ec3:    call placeobj
        ld a,(phase)
        cp 5
        jr nz,ec4
        ld hl,bcnt
        inc (hl)
        ld a,(hl)
        cp 40
        ret c
        ld (hl),0
        ret
ec4:    ld hl,(pcol)
        inc hl
        ld (pcol),hl
        ld de,PLEN
        or a
        sbc hl,de
        ret c
        ld hl,0                 ; empieza la zona siguiente
        ld (pcol),hl
        ld hl,phase
        inc (hl)
        call setparams
        jp drawbar

; Calcula la columna siguiente (nf, nc) a partir de la actual
genstep: ld a,(phase)
        cp 4
        jp z,genwall
        ld a,(gnf)
        ld b,a
        ld a,(pfmax)
        cp b
        jr nc,gs1
        dec b
        jr gs3
gs1:    ld a,b
        ld hl,pfmin
        cp (hl)
        jr nc,gs2
        inc b
        jr gs3
gs2:    ld a,(phase)            ; antes de la base el suelo es llano
        cp 5
        jr nz,gs2a
        ld a,(bcnt)
        cp 34
        jr nc,gs3
gs2a:   call rnd
        ld hl,pchg
        cp (hl)
        jr nc,gs3
        call rnd
        rra
        jr c,gsup
        inc b
        ld a,(pfmax)
        cp b
        jr nc,gs3
        dec b
        jr gs3
gsup:   dec b
        ld a,b
        ld hl,pfmin
        cp (hl)
        jr nc,gs3
        inc b
gs3:    ld a,b
        ld (gnf),a
        ld a,(gnc)
        ld c,a
        ld a,(pcmax)
        cp 2
        jr nc,gc1
        ld a,c                  ; sin techo: sube hasta desaparecer
        cp 2
        jr c,gc5
        dec c
        jr gc4
gc1:    cp c
        jr nc,gc2
        dec c
        jr gc4
gc2:    ld a,c
        ld hl,pcmin
        cp (hl)
        jr nc,gc3
        inc c
        jr gc4
gc3:    call rnd
        ld hl,pchg
        cp (hl)
        jr nc,gc4
        call rnd
        rra
        jr c,gcup
        inc c
        ld a,(pcmax)
        cp c
        jr nc,gc4
        dec c
        jr gc4
gcup:   dec c
        ld a,c
        ld hl,pcmin
        cp (hl)
        jr nc,gc4
        inc c
gc4:    ld a,(gnf)               ; deja hueco para pasar
        sub c
        ld hl,pgap
        cp (hl)
        jr nc,gc5
        dec c
        jr nz,gc4
        inc c
gc5:    ld a,c
        ld (gnc),a
        ret

; Zona MUROS: tramos de 3 a 6 columnas con escalones
genwall: ld a,(wallrun)
        or a
        jr z,gw1
        dec a
        ld (wallrun),a
        ret
gw1:    call rnd
        and 3
        add a,2
        ld (wallrun),a
gw2:    call rnd
        and 7
        cp 7
        jr z,gw2
        sub 3
        ld b,a
        ld a,(gnf)
        add a,b
        ld hl,pfmin
        cp (hl)
        jr nc,gw3
        ld a,(hl)
gw3:    ld hl,pfmax
        cp (hl)
        jr c,gw4
        ld a,(hl)
gw4:    ld (gnf),a
        ld b,a
        ld a,(pgap)
        ld c,a
        ld a,b
        sub c
        ld b,a
        call rnd
        and 3
        cp 3
        jr nz,gw5
        xor a
gw5:    ld c,a
        ld a,b
        sub c
        jr c,gw6
        jr nz,gw7
gw6:    ld a,1
gw7:    ld hl,pcmax
        cp (hl)
        jr c,gw8
        ld a,(hl)
gw8:    ld (gnc),a
        ret

; Dibuja la columna dcol
drawterr: ld a,(dcol)
        ld c,a
        ld b,2
dt1:    push bc
        call tglyph
        call putglyph
        pop bc
        inc b
        ld a,b
        cp 22
        jr nz,dt1
        ret

; B = fila: HL = dibujo, A = atributo
tglyph: ld a,(gcc)
        cp b
        jr c,tg2
        ld hl,(gint)
        jr nz,tg1
        ld hl,(gcsurf)
tg1:    ld a,(ptattr)
        ret
tg2:    inc a
        cp b
        jr nz,tg4
        ld e,0                  ; rampa del techo
        ld a,(gnc)
        cp b
        jr nz,tg3a
        inc e
tg3a:   ld a,(gpc)
        cp b
        jr nz,tg3b
        inc e
        inc e
tg3b:   ld hl,cramp
        jr tgramp
tg4:    ld a,(gcf)
        cp b
        jr z,tgfs
        jr c,tgfi
        dec a
        cp b
        jr nz,tgsky
        ld e,0                  ; rampa del suelo
        ld a,(gnf)
        cp b
        jr nz,tg5a
        inc e
tg5a:   ld a,(gpf)
        cp b
        jr nz,tg5b
        inc e
        inc e
tg5b:   ld hl,framp
tgramp: ld a,e
        or a
        jr z,tgsky
        add a,a
        add a,a
        add a,a
        call addhla
        ld a,(ptattr)
        ret
tgfs:   ld hl,(gfsurf)
        ld a,(ptattr)
        ret
tgfi:   ld hl,(gint)
        ld a,(ptattr)
        ret
tgsky:  call rnd                ; cielo, a veces con una estrella
        cp 6
        ld hl,zero32
        ld a,SKY
        ret nc
        ld hl,starg
        push bc
        ld b,8
ts1:    ld (hl),0
        inc hl
        djnz ts1
        call rnd
        and 7
        ld hl,starg
        call addhla
        call rnd
        and 7
        ld b,a
        inc b
        ld a,1
ts2:    rrca
        djnz ts2
        ld (hl),a
        pop bc
        ld hl,starg
        ld a,SKY
        ret

; Pone un objeto en el suelo de la columna dcol (o una base)
placeobj: ld a,(prefil)
        or a
        jr z,po0
        ld a,(dcol)
        cp 18
        ret c
po0:    ld a,(phase)
        cp 5
        jr nz,po1
        ld a,(bcnt)
        cp 38
        jr nz,po1
        ld a,4
        jr poput
po1:    ld a,(objcool)
        or a
        jr z,po2
        dec a
        ld (objcool),a
        ret
po2:    ld a,(phase)
        cp 5
        jr nz,po2a
        ld a,(bcnt)
        cp 30
        ret nc
po2a:   ld a,(gcf)
        ld b,a
        ld a,(gpf)
        cp b
        ret nz
        ld a,(gnf)
        cp b
        ret nz
        ld a,(gcc)
        ld c,a
        ld a,b
        sub c
        cp 4
        ret c
        call rnd
        ld hl,pdens
        cp (hl)
        ret nc
        call rnd
        ld c,a
        ld hl,pmixr
        cp (hl)
        ld a,1
        jr c,poput
        ld a,c
        ld hl,pmixf
        cp (hl)
        ld a,2
        jr c,poput
        ld a,3
poput:  ld (otype),a
        ld ix,OBJS
        ld b,NOBJ
        ld de,4
pp1:    ld a,(ix+0)
        or a
        jr z,pp2
        add ix,de
        djnz pp1
        ret
pp2:    ld a,(otype)
        ld (ix+0),a
        ld a,(dcol)
        ld (ix+1),a
        ld a,(gcf)
        sub 2
        ld (ix+2),a
        ld (pendrow),a
        ld a,3
        ld (objcool),a
        ld a,(otype)
        call objent
        ld (pendg),hl
        ld a,(ohat)
        ld (pendat),a
        ld b,(ix+2)
        ld c,(ix+1)
        xor a
        call objhalf
        ld a,(ohw)
        cp 2
        ret nz
        ld a,1
        ld (basepend),a
        ret

; A = tipo de objeto: HL = dibujo y deja el ancho en ohw y el atributo
; en ohat; A = puntos / 10
objent: dec a
        ld l,a
        add a,a
        add a,a
        add a,l
        ld hl,objtab
        call addhla
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        ld (ohw),a
        inc hl
        ld a,(hl)
        ld (ohat),a
        inc hl
        ld a,(hl)
        ex de,hl
        ret

; Media columna de un objeto: HL dibujo, A mitad (0-1), B fila de
; arriba, C columna; ancho en ohw y atributo en ohat
objhalf: add a,a
        add a,a
        add a,a
        call addhla
        push hl
        ld a,(ohat)
        call putglyph
        pop hl
        ld a,(ohw)
        add a,a
        add a,a
        add a,a
        call addhla
        inc b
        ld a,(ohat)
        call putglyph
        dec b
        ret

; Borra de la pantalla el objeto IX
objerase: ld a,(ix+0)
        call objent
        ld a,(ohw)
        cp 2
        jr nz,oe0
        xor a
        ld (basepend),a
oe0:    ld a,SKY
        ld (ohat),a
        ld b,(ix+2)
        ld c,(ix+1)
        xor a
oe1:    push af
        ld a,c
        cp 32
        jr nc,oe2
        pop af
        push af
        ld hl,zero32
        call objhalf
oe2:    pop af
        inc c
        inc a
        ld hl,ohw
        cp (hl)
        jr c,oe1
        ret

; ---------------------------------------------------------------------
;  Sprites
; ---------------------------------------------------------------------
; Los sprites se quedan en pantalla mientras se mueven: drawall borra
; cada uno justo antes de dibujarlo en su sitio nuevo, y asi no parpadean
eraseall: push ix
        call eraseship
        ld ix,SPRS
        ld b,NSPR
ea2:    push bc
        call erase1
        ld de,16
        add ix,de
        pop bc
        djnz ea2
        pop ix
        ret

eraseship: ld a,(shdrawn)
        or a
        ret z
        xor a
        ld (shdrawn),a
        ld hl,shipg
        ld a,(shdy)
        ld b,a
        ld a,(shdx)
        ld c,a
        ld de,$0802
        ld a,SKY
        jp spr

; Borra el sprite IX si esta dibujado
erase1: ld a,(ix+6)
        or a
        ret z
        ld (ix+6),0
        ld l,(ix+9)
        ld h,(ix+10)
        ld b,(ix+8)
        ld c,(ix+7)
        ld d,(ix+12)
        ld e,(ix+11)
        ld a,SKY
        jp spr

drawall: ld ix,SPRS
        ld b,NSPR
da2:    push bc
        call erase1
        ld a,(ix+0)
        or a
        jr z,da3
        call sprlook
        ld (ix+9),l
        ld (ix+10),h
        ld (ix+11),e
        ld (ix+12),d
        ld c,(ix+1)
        ld (ix+7),c
        ld b,(ix+2)
        ld (ix+8),b
        call spr
        ld (ix+6),1
da3:    ld de,16
        add ix,de
        pop bc
        djnz da2
        call eraseship          ; la nave al final: su color manda
drawship: ld a,(sx)
        ld c,a
        ld (shdx),a
        ld a,(sy)
        ld b,a
        ld (shdy),a
        ld hl,shipg
        ld de,$0802
        ld a,SHIPAT
        call spr
        ld a,1
        ld (shdrawn),a
        ret

; Sprite IX: HL dibujo, D alto, E ancho, A color
sprlook: ld a,(ix+0)
        dec a
        ld l,a
        add a,a
        add a,l
        add a,a
        ld hl,stypes
        call addhla
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld c,(hl)
        pop hl
        ld b,a
        ld a,(ix+0)             ; la bomba se inclina segun cae
        cp 2
        jr z,slb
        ld a,c
        or a
        jr z,sl1
        bit 1,(ix+4)
        jr z,sl1
        call addhla
sl1:    ld a,b
        ret
slb:    ld a,(ix+4)
        cp 4
        jr c,sl1
        ld a,8
        call addhla
        ld a,(ix+4)
        cp 8
        jr c,sl1
        ld a,8
        call addhla
        jr sl1

; Caja de choque del sprite IX en HL (x, y, ancho, alto)
mkbox:  push hl
        ld a,(ix+0)
        dec a
        add a,a
        add a,a
        ld hl,btab
        call addhla
        ex de,hl
        pop hl
        ld a,(de)
        add a,(ix+1)
        ld (hl),a
        inc hl
        inc de
        ld a,(de)
        add a,(ix+2)
        ld (hl),a
        inc hl
        inc de
        ld a,(de)
        ld (hl),a
        inc hl
        inc de
        ld a,(de)
        ld (hl),a
        ret

; Acarreo si se tocan las cajas boxa y boxb
ovl:    ld a,(boxa)
        ld hl,boxb
        sub (hl)
        jr c,ov1
        ld hl,boxb+2
        cp (hl)
        ret nc
        jr ov2
ov1:    neg
        ld hl,boxa+2
        cp (hl)
        ret nc
ov2:    ld a,(boxa+1)
        ld hl,boxb+1
        sub (hl)
        jr c,ov3
        ld hl,boxb+3
        cp (hl)
        ret
ov3:    neg
        ld hl,boxa+3
        cp (hl)
        ret

; IX = sprite libre y a cero (acarreo si no hay)
newspr: ld ix,SPRS
        ld b,NSPR
        ld de,16
ns1:    ld a,(ix+0)
        or (ix+6)
        jr z,ns2
        add ix,de
        djnz ns1
        scf
        ret
ns2:    push ix
        pop hl
        ld b,16
ns3:    ld (hl),0
        inc hl
        djnz ns3
        or a
        ret

; A = tipo: A = cuantos sprites hay de ese tipo
countt: ld c,a
        ld b,NSPR
        ld hl,SPRS
        ld de,16
        xor a
ct1:    push af
        ld a,(hl)
        cp c
        jr nz,ct2
        pop af
        inc a
        push af
ct2:    pop af
        add hl,de
        djnz ct1
        ret

; Explosion en B = y, C = x; A = 1 si va con el terreno
newexp: push af
        push bc
        call newspr
        pop bc
        pop de
        ret c
        ld (ix+0),6
        ld (ix+1),c
        ld (ix+2),b
        ld (ix+4),10
        ld (ix+5),d
        ret

; ---------------------------------------------------------------------
;  Nave
; ---------------------------------------------------------------------
shipupd: ld a,(keys)
        ld c,a
        ld a,(fuel)
        or a
        jr nz,su1
        ld hl,sy                ; sin gasolina cae
        inc (hl)
        jr su3
su1:    bit 2,c
        jr z,su2
        ld a,(sy)
        cp 18
        jr c,su2
        sub 2
        ld (sy),a
su2:    bit 3,c
        jr z,su3
        ld a,(sy)
        cp 167
        jr nc,su3
        add a,2
        ld (sy),a
su3:    bit 0,c
        jr z,su4
        ld a,(sx)
        cp 2
        jr c,su4
        sub 2
        ld (sx),a
su4:    bit 1,c
        jr z,su5
        ld a,(sx)
        cp 120
        jr nc,su5
        add a,2
        ld (sx),a
su5:    ld hl,lcool
        ld a,(hl)
        or a
        jr z,su6
        dec (hl)
su6:    ld hl,bcool
        ld a,(hl)
        or a
        jr z,su7
        dec (hl)
su7:    ld a,(pkeys)            ; disparo y bomba: solo al pulsar, no
        cpl                     ; dejandolo pulsado
        ld b,a
        ld a,(keys)
        ld (pkeys),a
        and b
        ld (ekeys),a
        bit 4,a                 ; laser
        jr z,su8
        ld a,(lcool)
        or a
        jr nz,su8
        ld a,1
        call countt
        cp 2
        jr nc,su8
        call newspr
        jr c,su8
        ld (ix+0),1
        ld a,(sx)
        add a,16
        ld (ix+1),a
        ld a,(sy)
        add a,4
        ld (ix+2),a
        ld a,8
        ld (lcool),a
        ld bc,4*256+14
        call tone
su8:    ld a,(ekeys)            ; bomba
        bit 5,a
        jr z,su9
        ld a,(bcool)
        or a
        jr nz,su9
        ld a,2
        call countt
        cp 2
        jr nc,su9
        call newspr
        jr c,su9
        ld (ix+0),2
        ld a,(sx)
        add a,4
        ld (ix+1),a
        ld a,(sy)
        add a,7
        ld (ix+2),a
        ld a,12
        ld (bcool),a
        ld bc,4*256+40
        call tone
su9:    ld hl,fuelt             ; gasolina
        dec (hl)
        ret nz
        ld a,(fdrain)
        ld (hl),a
        ld a,(fuel)
        or a
        ret z
        dec a
        ld (fuel),a
        call drawfuel
        ld a,(fuel)
        cp 40
        ret nc
        and 3
        ret nz
        ld bc,20*256+40
        jp tone

; Choques de la nave con el terreno, los objetos y los enemigos
shipcoll: call eraseship
        ld a,(sy)
        cp 169
        jr nc,scdead
        ld b,a
        ld a,(sx)
        ld c,a
        ld hl,shipg
        ld de,$0802
        call testspr
        push af
        call drawship           ; enseguida otra vez a la vista
        pop af
        jr nz,scdead
        ld a,(sx)
        add a,2
        ld (boxa),a
        ld a,(sy)
        inc a
        ld (boxa+1),a
        ld a,12
        ld (boxa+2),a
        ld a,6
        ld (boxa+3),a
        ld ix,SPRS
        ld b,NSPR
cs1:    push bc
        ld a,(ix+0)
        cp 3
        jr c,cs2
        cp 6
        jr nc,cs2
        ld hl,boxb
        call mkbox
        call ovl
        jr nc,cs2
        pop bc
scdead: ld a,1
        ld (dead),a
        ret
cs2:    ld de,16
        add ix,de
        pop bc
        djnz cs1
        ret

shipdie: call eraseall
        ld b,16
sd1:    push bc
        ld a,b
        and 2
        add a,a
        add a,a
        ld hl,expg
        call addhla
        push hl
        ld a,(sy)
        ld b,a
        ld a,(sx)
        ld c,a
        ld de,$0801
        ld a,$42
        call spr
        pop hl
        push hl
        ld a,(sy)
        ld b,a
        ld a,(sx)
        add a,8
        ld c,a
        ld de,$0801
        ld a,$46
        call spr
        ld b,60
        call noise
        call waittick
        call waittick
        pop hl
        push hl
        ld a,(sy)
        ld b,a
        ld a,(sx)
        ld c,a
        ld de,$0801
        ld a,SKY
        call spr
        pop hl
        ld a,(sy)
        ld b,a
        ld a,(sx)
        add a,8
        ld c,a
        ld de,$0801
        ld a,SKY
        call spr
        pop bc
        djnz sd1
        ld b,25
        jp waitn

; La base ha caido: explosiones, mensaje y premio
basewin: ld b,30
bw1:    push bc
        call waittick
        call eraseall
        call sprupd
        call drawall
        pop bc
        push bc
        ld a,b
        and 7
        out ($FE),a
        ld b,30
        call noise
        pop bc
        djnz bw1
        call eraseall
        xor a
        out ($FE),a
        ld hl,txtwin
        ld bc,11*256+9
        call prints
        ld bc,11*256+9
        ld e,14
        ld a,$56
        call fillattr
        ld a,200
        call addscore
        ld hl,fanfare
bw2:    ld a,(hl)
        or a
        jr z,bw3
        ld c,a
        inc hl
        ld b,(hl)
        inc hl
        push hl
        call tone
        pop hl
        jr bw2
bw3:    ld b,75
        jp waitn

; ---------------------------------------------------------------------
;  Movimiento de los sprites
; ---------------------------------------------------------------------
sprupd: ld ix,SPRS
        ld b,NSPR
su_1:   push bc
        ld a,(ix+0)
        or a
        jr z,su_2
        dec a
        add a,a
        ld hl,updtab
        call addhla
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call jphl
su_2:   ld de,16
        add ix,de
        pop bc
        djnz su_1
        ret
jphl:   jp (hl)

freeit: ld (ix+0),0
        ret

uplaser: ld a,(ix+1)
        add a,8
        cp 240
        jr nc,freeit
        ld (ix+1),a
        ld c,a
        ld b,(ix+2)
        ld hl,laserg
        ld de,$0101
        call testspr
        jr z,ul1
        call objhitc
        jr freeit
ul1:    ld hl,boxa
        call mkbox
        call hitenemy
        ret nc
        jr freeit

upbomb: ld a,(ix+4)
        cp 11
        jr nc,ub0
        inc (ix+4)
ub0:    ld hl,bvx
        call tabidx
        add a,(ix+1)
        cp 244
        jr nc,freeit
        ld (ix+1),a
        ld a,(ix+4)
        ld hl,bvy
        call tabidx
        add a,(ix+2)
        cp 172
        jr nc,freeit
        ld (ix+2),a
        call sprlook
        ld b,(ix+2)
        ld c,(ix+1)
        call testspr
        jr z,ub1
        call objhitc
        jr c,freeit
        ld a,(ix+2)             ; contra el suelo: explota
        ld b,a
        ld c,(ix+1)
        ld (ix+0),6
        ld (ix+4),8
        ld (ix+5),1
        ld b,20
        jp noise
ub1:    ld hl,boxa
        call mkbox
        call hitenemy
        ret nc
        jp freeit

uprock: inc (ix+4)
        ld a,(ix+4)
        ld b,2
        cp 10
        jr c,ur1
        inc b
        cp 25
        jr c,ur1
        inc b
ur1:    ld a,(ix+2)
        sub b
        jp c,freeit
        cp 16
        jp c,freeit
        ld (ix+2),a
        ret

upufo:  inc (ix+4)
        ld a,(ix+1)
        sub 2
        jp c,freeit
        ld (ix+1),a
        ld a,(sy)               ; la altura media persigue a la nave
        cp (ix+3)
        jr z,uu2
        jr c,uu1
        ld a,(ix+3)
        cp 150
        jr nc,uu2
        inc (ix+3)
        jr uu2
uu1:    ld a,(ix+3)
        cp 31
        jr c,uu2
        dec (ix+3)
uu2:    ld a,(ix+4)
        and 15
        ld hl,sintab
        call tabidx
        add a,(ix+3)
        ld (ix+2),a
        ret

upmet:  inc (ix+4)
        ld a,(ix+1)
        sub 5
        jp c,freeit
        ld (ix+1),a
        ret

upexp:  dec (ix+4)
        jp z,freeit
        ret

; Con la caja boxa: acarreo si toca un enemigo (y lo destruye, salvo
; los meteoros)
hitenemy: push ix
        ld ix,SPRS
        ld b,NSPR
he1:    push bc
        ld a,(ix+0)
        cp 3
        jr c,he3
        cp 6
        jr nc,he3
        ld hl,boxb
        call mkbox
        call ovl
        jr nc,he3
        ld a,(ix+0)
        cp 5
        call nz,killen
        pop bc
        pop ix
        scf
        ret
he3:    ld de,16
        add ix,de
        pop bc
        djnz he1
        pop ix
        or a
        ret

; El enemigo IX explota
killen: ld a,(ix+0)
        cp 3
        ld a,8
        jr z,ke1
        ld a,(ix+1)
        add a,4
        ld (ix+1),a
        ld a,10
ke1:    ld (ix+0),6
        ld (ix+4),10
        call addscore
        ld b,40
        jp noise

; Lo que hay en la celda hitr, hitc: acarreo si era un objeto (y lo
; destruye)
objhitc: push ix
        ld ix,OBJS
        ld b,NOBJ
oh1:    push bc
        ld a,(ix+0)
        or a
        jr z,oh2
        call objent
        ld a,(hitc)
        sub (ix+1)
        jr c,oh2
        ld hl,ohw
        cp (hl)
        jr nc,oh2
        ld a,(hitr)
        sub (ix+2)
        jr c,oh2
        cp 2
        jr nc,oh2
        pop bc
        call objkill
        pop ix
        scf
        ret
oh2:    ld de,4
        add ix,de
        pop bc
        djnz oh1
        pop ix
        or a
        ret

; Destruye el objeto IX
objkill: call eraseall
        ld a,(ix+0)
        ld (otype),a
        call objerase
        ld (ix+0),0
        ld a,(ix+1)
        add a,a
        add a,a
        add a,a
        ld (okx),a
        ld a,(ix+2)
        add a,a
        add a,a
        add a,a
        add a,4
        ld (oky),a
        ld a,(otype)
        cp 2
        jr nz,ok1
        ld a,(fuel)             ; deposito: gasolina
        add a,40
        cp FUELMAX
        jr c,ok0
        ld a,FUELMAX
ok0:    ld (fuel),a
        call drawfuel
        ld bc,30*256+25
        call tone
ok1:    ld a,(otype)
        cp 4
        jr nz,ok2
        ld a,1                  ; la base
        ld (basedone),a
        ld a,(oky)
        sub 4
        ld b,a
        ld a,(okx)
        ld c,a
        ld a,1
        call newexp
        ld a,(oky)
        add a,4
        ld b,a
        ld a,(okx)
        add a,8
        ld c,a
        ld a,1
        call newexp
ok2:    ld a,(otype)
        cp 3
        jr nz,ok3
        call rnd                ; radar: 100, 200 o 300
        and 3
        jr nz,ok2a
        inc a
ok2a:   ld b,a
        add a,a
        add a,a
        add a,b
        add a,a
        jr ok4
ok3:    call objent
ok4:    call addscore
        ld a,(oky)
        ld b,a
        ld a,(okx)
        ld c,a
        ld a,1
        call newexp
        ld b,50
        jp noise

; ---------------------------------------------------------------------
;  Enemigos
; ---------------------------------------------------------------------
; Algun cohete del suelo despega si la nave se acerca
launch: ld a,(lchance)
        or a
        ret z
        ld ix,OBJS
        ld b,NOBJ
la1:    push bc
        ld a,(ix+0)
        cp 1
        jr nz,la3
        ld a,(ix+1)
        cp 31
        jr nc,la3
        add a,a
        add a,a
        add a,a
        ld hl,sx
        sub (hl)
        jr c,la3
        cp 16
        jr c,la3
        cp 144
        jr nc,la3
        call rnd
        ld hl,lchance
        cp (hl)
        jr nc,la3
        ld (optr),ix
        call newspr
        jr c,la2
        ld hl,(optr)
        inc hl
        ld a,(hl)
        add a,a
        add a,a
        add a,a
        ld (ix+1),a
        inc hl
        ld a,(hl)
        add a,a
        add a,a
        add a,a
        ld (ix+2),a
        ld (ix+0),3
        ld (ix+5),1
        call eraseall
        ld ix,(optr)
        call objerase
        ld (ix+0),0
        ld bc,10*256+80
        call tone
la2:    pop bc
        ret
la3:    ld de,4
        add ix,de
        pop bc
        djnz la1
        ret

; Platillos en la zona OVNIS y meteoros en la zona METEO
spawn:  ld a,(phase)
        cp 1
        jr z,sw1
        cp 2
        ret nz
        ld hl,spawnt
        dec (hl)
        ret nz
        ld a,(metrate)
        ld (hl),a
        ld a,5
        call countt
        cp 4
        ret nc
        ld de,20*256+12
        call skyy
        ret c
        push af
        call newspr
        pop bc
        ret c
        ld (ix+0),5
        ld (ix+1),238
        ld (ix+2),b
        ret
sw1:    ld hl,spawnt
        dec (hl)
        ret nz
        ld a,(uforate)
        ld (hl),a
        ld a,4
        call countt
        cp 5
        ret nc
        ld de,32*256+24
        call skyy
        ret c
        push af
        call newspr
        pop bc
        ret c
        ld (ix+0),4
        ld (ix+1),238
        ld (ix+2),b
        ld (ix+3),b
        ret

; Altura al azar por encima del terreno: D = minima, E = margen sobre
; el punto mas alto del suelo; acarreo si no cabe
skyy:   ld hl,FLOOR
        ld b,32
        ld c,21
sk1:    ld a,(hl)
        cp c
        jr nc,sk2
        ld c,a
sk2:    inc hl
        djnz sk1
        ld a,c
        add a,a
        add a,a
        add a,a
        sub e
        ret c
        sub d
        ret c
        inc a
        ld c,a
        call rnd
sk3:    cp c
        jr c,sk4
        sub c
        jr sk3
sk4:    add a,d
        or a
        ret

; ---------------------------------------------------------------------
;  Presentacion: dibujos para la pantalla de BASIC
; ---------------------------------------------------------------------
titlegfx: xor a
        ld (smode),a
        ld hl,tgtab
tgx1:   ld a,(hl)
        or a
        ret z
        ld b,a
        inc hl
        ld c,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        ld (otype),a
        inc hl
        ld a,(hl)
        inc hl
        push hl
        ld h,(hl)
        ld l,a
        ld a,(otype)
        call spr
        pop hl
        inc hl
        jr tgx1

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
; fmin, fmax, cmin, cmax (1 sin techo), cambio, hueco, objetos,
; cohetes, depositos (el resto radares), color del terreno
phtab:  db 12,20,1,1,150,0,130,170,230,$04     ; MONTE
        db 15,20,1,1,70,0,60,90,215,$05        ; OVNIS
        db 15,20,1,1,90,0,60,90,215,$01        ; METEO
        db 12,20,3,9,150,8,90,150,225,$03      ; CUEVA
        db 11,20,2,10,0,7,70,130,225,$02       ; MUROS
        db 17,19,2,5,70,9,40,110,240,$05       ; BASE
lchtab: db 64,0,0,64,32,40

; dibujo, ancho, atributo, puntos / 10
objtab: dw rockg
        db 1,$07,5
        dw fuelg
        db 2,$06,15
        dw radarg
        db 2,$05,10
        dw baseg
        db 2,BASEAT,100

; dibujo, ancho, alto, color, bytes de cada fotograma (0 uno solo)
stypes: dw laserg
        db 1,1,$46,0
        dw bombg
        db 1,8,$43,0
        dw rockg
        db 1,16,$42,0
        dw ufog
        db 2,8,$44,0
        dw metg
        db 2,8,$42,16
        dw expg
        db 1,8,$46,8

; caja de choque: x, y, ancho, alto
btab:   db 0,0,8,1
        db 1,1,6,6
        db 2,0,4,15
        db 1,1,14,6
        db 1,1,13,6
        db 0,0,8,8

updtab: dw uplaser,upbomb,uprock,upufo,upmet,upexp

bvx:    db 3,3,3,2,2,2,1,1,1,0,0,0
bvy:    db 0,1,1,1,2,2,2,3,3,3,4,4
sintab: db 0,5,10,13,14,13,10,5,0,-5,-10,-13,-14,-13,-10,-5
partab: db $00,$80,$C0,$E0,$F0,$F8,$FC,$FE
fanfare: db 60,30,50,30,40,30,30,60,0

; Dibujos de la presentacion: y, x, ancho, alto, color, dibujo
tgtab:  db 48,16,2,8,SHIPAT
        dw shipg
        db 72,20,1,16,$47
        dw rockg
        db 72,136,2,16,$46
        dw fuelgr
        db 104,16,2,16,$45
        dw radargr
        db 104,144,2,8,$44
        dw ufog
        db 136,16,2,8,$42
        dw metg
        db 136,144,2,16,$46
        dw basegr
        db 0

txtpts: db "PUNTOS",0
txtrec: db "RECORD",0
txtfuel: db "FUEL",0
txtname: db "STRUGGLE",0
txtpause: db " PAUSA  ",0
txtlives: db "VIDAS ",0
txtvuelta: db "NIVEL ",0
txtzones: db "  1    2    3    4    5    6   ",0
txtwin: db "BASE DESTRUIDA",0

; Terreno
g_fsurf: db $FF,$FF,$55,$AA,$55,$AA,$55,$AA
g_csurf: db $55,$AA,$55,$AA,$55,$AA,$FF,$FF
g_int:  db $55,$AA,$55,$AA,$55,$AA,$55,$AA
g_brick: db $FF,$80,$80,$80,$FF,$08,$08,$08
framp:  db 0,0,0,0,0,0,0,0
        db $01,$03,$07,$0F,$1F,$3F,$7F,$FF
        db $80,$C0,$E0,$F0,$F8,$FC,$FE,$FF
        db $81,$C3,$E7,$FF,$FF,$FF,$FF,$FF
cramp:  db 0,0,0,0,0,0,0,0
        db $FF,$7F,$3F,$1F,$0F,$07,$03,$01
        db $FF,$FE,$FC,$F8,$F0,$E0,$C0,$80
        db $FF,$FF,$FF,$FF,$FF,$E7,$C3,$81
zero32: ds 32

; Sprites
; @sprite shipg
;|................
;|XX..............
;|XXX...XXXX......
;|.XXXXXXXXXXXXX..
;|XXXXXXXXXXXXXXXX
;|.XXXXXXXXXXXX...
;|XXX.............
;|XX..............
shipg:  db $00,$00,$C0,$00,$E3,$C0,$7F,$FC,$FF,$FF,$7F,$F8,$E0,$00,$C0,$00
; @end
; @sprite laserg
;|XXXXXXXX
laserg: db $FF
; @end
; @sprite bombg
;|........
;|X...XXX.
;|XX.XXXXX
;|.XXXXXXX
;|XX.XXXXX
;|X...XXX.
;|........
;|........
bombg:  db $00,$8E,$DF,$7F,$DF,$8E,$00,$00
; @end
; @sprite bombg2
;|........
;|XX......
;|X.XX....
;|.XXXX...
;|..XXXX..
;|..XXXXX.
;|...XXXX.
;|....XX..
bombg2: db $00,$C0,$B0,$78,$3C,$3E,$1E,$0C
; @end
; @sprite bombg3
;|XX.XX...
;|.XXX....
;|..X.....
;|.XXX....
;|XXXXX...
;|XXXXX...
;|XXXXX...
;|.XXX....
bombg3: db $D8,$70,$20,$70,$F8,$F8,$F8,$70
; @end
; @sprite rockg
;|...XX...
;|..XXXX..
;|..XXXX..
;|..X..X..
;|..XXXX..
;|..XXXX..
;|..XXXX..
;|..XXXX..
;|..XXXX..
;|..XXXX..
;|.XXXXXX.
;|.XXXXXX.
;|XX.XX.XX
;|X..XX..X
;|X......X
;|........
rockg:  db $18,$3C,$3C,$24,$3C,$3C,$3C,$3C,$3C,$3C,$7E,$7E,$DB,$99,$81,$00
; @end
; @tile fuelg
;|................
;|.....XXXXXX.....
;|...XXXXXXXXXX...
;|.XXXXXXXXXXXXXX.
;|XXXXXXXXXXXXXXXX
;|X...X.X.X...X.XX
;|X.XXX.X.X.XXX.XX
;|X..XX.X.X..XX.XX
;|X.XXX.X.X.XXX.XX
;|X.XXX...X...X..X
;|XXXXXXXXXXXXXXXX
;|.XXXXXXXXXXXXXX.
;|..X..........X..
;|..X..........X..
;|XXXXXXXXXXXXXXXX
;|................
fuelg:  db $00,$07,$1F,$7F,$FF,$8A,$BA,$9A,$00,$E0,$F8,$FE,$FF,$8B,$BB,$9B
        db $BA,$B8,$FF,$7F,$20,$20,$FF,$00,$BB,$89,$FF,$FE,$04,$04,$FF,$00
; @end
; @sprite fuelgr
;|................
;|.....XXXXXX.....
;|...XXXXXXXXXX...
;|.XXXXXXXXXXXXXX.
;|XXXXXXXXXXXXXXXX
;|X...X.X.X...X.XX
;|X.XXX.X.X.XXX.XX
;|X..XX.X.X..XX.XX
;|X.XXX.X.X.XXX.XX
;|X.XXX...X...X..X
;|XXXXXXXXXXXXXXXX
;|.XXXXXXXXXXXXXX.
;|..X..........X..
;|..X..........X..
;|XXXXXXXXXXXXXXXX
;|................
fuelgr: db $00,$00,$07,$E0,$1F,$F8,$7F,$FE,$FF,$FF,$8A,$8B,$BA,$BB,$9A,$9B
        db $BA,$BB,$B8,$89,$FF,$FF,$7F,$FE,$20,$04,$20,$04,$FF,$FF,$00,$00
; @end
; @tile radarg
;|..X.............
;|...X.......XX...
;|....X.....XXX...
;|.....X...XXXX...
;|......X.XXXXX...
;|.......XXXXXX...
;|......XXXXXXX...
;|....XXXXXXXX....
;|...XXXXXXXX.....
;|.......XX.......
;|.......XX.......
;|....XXXXXXXX....
;|...XXXXXXXXXX...
;|..XX..XXXX..XX..
;|..XX..XXXX..XX..
;|.XXXXXXXXXXXXXX.
radarg: db $20,$10,$08,$04,$02,$01,$03,$0F,$00,$18,$38,$78,$F8,$F8,$F8,$F0
        db $1F,$01,$01,$0F,$1F,$33,$33,$7F,$E0,$80,$80,$F0,$F8,$CC,$CC,$FE
; @end
; @sprite radargr
;|..X.............
;|...X.......XX...
;|....X.....XXX...
;|.....X...XXXX...
;|......X.XXXXX...
;|.......XXXXXX...
;|......XXXXXXX...
;|....XXXXXXXX....
;|...XXXXXXXX.....
;|.......XX.......
;|.......XX.......
;|....XXXXXXXX....
;|...XXXXXXXXXX...
;|..XX..XXXX..XX..
;|..XX..XXXX..XX..
;|.XXXXXXXXXXXXXX.
radargr:db $20,$00,$10,$18,$08,$38,$04,$78,$02,$F8,$01,$F8,$03,$F8,$0F,$F0
        db $1F,$E0,$01,$80,$01,$80,$0F,$F0,$1F,$F8,$33,$CC,$33,$CC,$7F,$FE
; @end
; @sprite ufog
;|.....XXXXXX.....
;|...XX.XXXX.XX...
;|.XXXXXXXXXXXXXX.
;|XX.XX.XX.XX.XX.X
;|.XXXXXXXXXXXXXX.
;|...XXXXXXXXXX...
;|.....X....X.....
;|....X......X....
ufog:   db $07,$E0,$1B,$D8,$7F,$FE,$DB,$6D,$7F,$FE,$1F,$F8,$04,$20,$08,$10
; @end
; @sprite metg
;|...XXXX..X......
;|.XXXXXXX...X..X.
;|XXXX.XXXXX..X...
;|XXXXXXXXXXXX..X.
;|XXXXXX.XXXXXX..X
;|XXXXXXXXXX..X...
;|.XXXXXXX...X..X.
;|...XXXX..X......
metg:   db $1E,$40,$7F,$12,$F7,$C8,$FF,$F2,$FD,$F9,$FF,$C8,$7F,$12,$1E,$40
; @end
; @sprite metg2
;|...XXXX....X....
;|.XXXXXXX.X...X..
;|XXXX.XXXXX.X..X.
;|XXXXXXXXXXX.X...
;|XXXXXX.XXXXX..X.
;|XXXXXXXXXX.X..X.
;|.XXXXXXX.X...X..
;|...XXXX....X....
metg2:  db $1E,$10,$7F,$44,$F7,$D2,$FF,$E8,$FD,$F2,$FF,$D2,$7F,$44,$1E,$10
; @end
; @sprite expg
;|X..X..X.
;|.X.X.X..
;|..XXX...
;|XXX.XXX.
;|..XXX...
;|.X.X.X..
;|X..X..X.
;|........
expg:   db $92,$54,$38,$EE,$38,$54,$92,$00
; @end
; @sprite expg2
;|.X...X..
;|...X....
;|X.X.X.X.
;|..X.X...
;|X.X.X.X.
;|...X....
;|.X...X..
;|........
expg2:  db $44,$10,$AA,$28,$AA,$10,$44,$00
; @end
; La base en celdas (arriba izquierda, arriba derecha, abajo...)
; @tile baseg
;|................
;|.......XX.......
;|.......XX.......
;|......XXXX......
;|....XXXXXXXX....
;|...XXX.XX.XXX...
;|..XXXXXXXXXXXX..
;|..XX.XX..XX.XX..
;|.XXXXXXXXXXXXXX.
;|.X..X..XX..X..X.
;|.XXXXXXXXXXXXXX.
;|XXXXXXXXXXXXXXXX
;|XX.XX.XXXX.XX.XX
;|XXXXXXXXXXXXXXXX
;|XXXXXXXXXXXXXXXX
;|................
baseg:  db $00,$01,$01,$03,$0F,$1D,$3F,$36,$00,$80,$80,$C0,$F0,$B8,$FC,$6C
        db $7F,$49,$7F,$FF,$DB,$FF,$FF,$00,$FE,$92,$FE,$FF,$DB,$FF,$FF,$00
; @end
; La misma base en filas, para la presentacion
; @sprite basegr
;|................
;|.......XX.......
;|.......XX.......
;|......XXXX......
;|....XXXXXXXX....
;|...XXX.XX.XXX...
;|..XXXXXXXXXXXX..
;|..XX.XX..XX.XX..
;|.XXXXXXXXXXXXXX.
;|.X..X..XX..X..X.
;|.XXXXXXXXXXXXXX.
;|XXXXXXXXXXXXXXXX
;|XX.XX.XXXX.XX.XX
;|XXXXXXXXXXXXXXXX
;|XXXXXXXXXXXXXXXX
;|................
basegr: db $00,$00,$01,$80,$01,$80,$03,$C0,$0F,$F0,$1D,$B8,$3F,$FC,$36,$6C
        db $7F,$FE,$49,$92,$7F,$FE,$FF,$FF,$DB,$DB,$FF,$FF,$FF,$FF,$00,$00
; @end
starg:  ds 8

; 31 LDI para desplazar una linea de la pantalla
LDI31:
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ret

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:  dw 0
lastf:  db 0
score:  dw 0
nextx:  dw 0
lives:  db 0
vuelta: db 0
phase:  db 0
keys:   db 0
dead:   db 0
basedone: db 0
sx:     db 0
sy:     db 0
shdrawn: db 0
shdx:   db 0
shdy:   db 0
lcool:  db 0
pkeys:  db 0
ekeys:  db 0
bcool:  db 0
fuel:   db 0
fuelt:  db 0
fuelat: db 0
fdrain: db 0
lchance: db 0
uforate: db 0
metrate: db 0
spawnt: db 0
scrtk:  db 0
pcol:   dw 0
dcol:   db 0
prefil: db 0
gnf:     db 0
gnc:     db 0
gcf:     db 0
gcc:     db 0
gpf:     db 0
gpc:     db 0
wallrun: db 0
bcnt:   db 0
objcool: db 0
basepend: db 0
fixlim: db 0
colbuf: ds 24
pendrow: db 0
pendg:  dw 0
pendat: db 0
otype:  db 0
okx:    db 0
oky:    db 0
optr:   dw 0
ohw:    db 0
ohat:   db 0
gfsurf: dw 0
gcsurf: dw 0
gint:   dw 0
pfmin:  db 0            ; datos de la zona (10 bytes, en orden)
pfmax:  db 0
pcmin:  db 0
pcmax:  db 0
pchg:   db 0
pgap:   db 0
pdens:  db 0
pmixr:  db 0
pmixf:  db 0
ptattr: db 0
smode:  db 0
scolr:  db 0
sgp:    dw 0
swid:   db 0
ssh:    db 0
scol:   db 0
sy0:    db 0
shgt:   db 0
sh0:    db 0
scury:  db 0
sb2:    db 0
scc:    db 0
hitf:   db 0
hitr:   db 0
hitc:   db 0
boxa:   db 0,0,0,0
boxb:   db 0,0,0,0

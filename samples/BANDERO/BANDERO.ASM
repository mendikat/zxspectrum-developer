; =====================================================================
;  BANDEROMOVIL - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde BANDERO.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara el generador de numeros al azar y los dibujos
;    49155  juega una partida completa; devuelve en BC los puntos / 10
;    49158  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;    49160  dibuja los coches, banderas y obstaculos de la presentacion
;    49163  1 = vidas infinitas (para probar), 0 = normal
;    49164  dibuja el motivo de la portada (figuras del juego)
;
;  El coche recorre un barrio de 32 x 32 manzanas que se ve por una
;  ventana de 24 x 24 caracteres; el resto de la pantalla es el panel,
;  con un radar de todo el barrio. Hay que recoger las 10 banderas de
;  cada ronda: cada una vale mas que la anterior (100, 200... 1000) y la
;  bandera de cuadros dobla los puntos de las que se cojan despues. Los
;  coches perseguidores van a por el jugador; el humo los deja tontos un
;  rato. Las rocas matan. La gasolina se acaba: sin ella el coche va a
;  media marcha. La gasolinera (desde la ronda 2) llena el deposito. Lo
;  que sobra al acabar la ronda son puntos. Una vida mas a los 20000.
;  Las rondas van de tres en tres: tras dos normales viene una
;  contrarreloj (3, 6, 9...) sin perseguidores ni rocas, en la que el
;  coche va mas deprisa y la barra es de tiempo; si se acaba, la ronda
;  termina sin perder vida. Cada serie de tres rondas tiene sus colores
;  (tabla palette): verano, nieve y noche.
;
;  El mapa es de celdas de 2 x 2 caracteres (16 x 16 pixeles). Los
;  coches miden una celda y avanzan de caracter en caracter: solo giran
;  cuando estan justo encima de una celda (posicion par). Cada paso del
;  juego dura STEPF cuadros: el coche avanza un caracter y la ventana se
;  dibuja entera, fila a fila, poniendo los coches en cuanto su fila de
;  abajo esta dibujada para que no parpadeen.
; =====================================================================

CHARMAP EQU $E000       ; 64 x 64 caracteres del barrio: numero de dibujo
GLY     EQU $F0         ; dibujos traspuestos: byte n del dibujo g en
GATTR   EQU $F8         ; (GLY+n)*256+g; su atributo en GATTR*256+g
MAP     EQU $F900       ; 32 x 32 celdas: 0 calle, 1 manzana, 2 bandera,
                        ; 3 roca, 4 gasolinera, 5 bandera de cuadros
ENEM    EQU $FD00       ; perseguidores: NEMAX x 16 bytes
NEMAX   EQU 7
SMOKE   EQU $FD80       ; humo: NSMK x 4 bytes (+0 vida, +1 x, +2 y)
NSMK    EQU 4
SPRL    EQU $FDA0       ; dibujos de un paso: 16 x 5 bytes (fila, columna,
                        ; dibujo, atributo)

STEPF   EQU 4           ; cuadros por paso (12,5 pasos por segundo)
STX     EQU 13          ; celda de salida del jugador
STY     EQU 28
FUELMAX EQU 64          ; deposito lleno (64 pixeles de barra)
FUELRATE EQU 16         ; pasos por cada unidad de gasolina
TIMERATE EQU 7         ; pasos por cada unidad de tiempo (contrarreloj)
BONSPD  EQU 24          ; velocidad en la contrarreloj (16 = normal)
SMKT    EQU 30          ; pasos que dura el humo
SMKCD   EQU 6           ; pasos entre dos humos
STUNT   EQU 40          ; pasos que se queda tonto un perseguidor
WISHT   EQU 6           ; pasos que se recuerda un giro pedido
NFLAGS  EQU 10
EXTRA   EQU 80          ; probabilidad (de 256) de calles de mas

ROADA   EQU $30         ; calle: papel amarillo
WALLA   EQU $20         ; manzana: papel verde
FLAGA   EQU $33
DFLAGA  EQU $B2         ; bandera de cuadros: parpadea
ROCKA   EQU $30
GASA    EQU $31
PCARA   EQU $31         ; coche del jugador, azul
ECARA   EQU $32         ; perseguidores, rojos
SMOKEA  EQU $37
EXPLA   EQU $B2
RADARA  EQU $4F
MSGA    EQU $46

; Perseguidor (IX): +0 estado (0 no hay, 1 espera para salir, 2 conduce,
; 3 tonto), +1 x, +2 y (en caracteres), +3 sentido (0 arriba, 1 derecha,
; 2 abajo, 3 izquierda), +4 acumulador de velocidad, +5 cuenta del
; estado, +6 x, +7 y de salida

        ORG 49152
        jp setup
        jp game
hiscore: dw 0
        jp titlegfx
inflives: db 0                ; 49163: 1 = vidas infinitas (para probar)
        jp titleart     ; 49164: dibuja el motivo de la portada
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
        db 104,0,32,8,$60
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07
        db $E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07
        db $18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18
        db $18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18
        db $04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20
        db $04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20
        db $02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43
        db $02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43
        db $02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44
        db $02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44
        db $01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80
        db $01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80
        db $01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80
        db $01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80
        db 112,0,32,7,$60
        db $03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80
        db $03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80
        db $05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80
        db $05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80
        db $0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40
        db $0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40
        db $56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40
        db $56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40
        db $AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A
        db $AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A
        db $B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A
        db $B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A
        db $E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07
        db $E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07
        db 120,0,1,1,$70
        db $00
        db 121,1,2,7,$72
        db $1C,$1C,$1C,$1C,$3F,$FE,$40,$01,$57,$7B,$45,$49,$57,$4B
        db 120,3,3,1,$70
        db $00,$00,$00
        db 121,6,2,7,$72
        db $1C,$1C,$1C,$1C,$3F,$FE,$40,$01,$57,$7B,$45,$49,$57,$4B
        db 120,8,3,1,$70
        db $00,$00,$00
        db 121,11,3,7,$77
        db $03,$18,$00,$0C,$A6,$00,$15,$55,$00,$2A,$AA,$00,$55,$55,$00,$2A
        db $AA,$80,$55,$55,$00
        db 120,14,1,1,$70
        db $00
        db 121,15,2,7,$71
        db $3C,$3C,$3C,$3C,$48,$10,$5F,$F8,$7E,$1E,$55,$E3,$5D,$37
        db 120,17,4,1,$70
        db $00,$00,$00,$00
        db 120,21,2,8,$73
        db $18,$00,$1F,$00,$1B,$E0,$19,$FC,$1B,$FF,$1F,$F8,$1F,$C0,$1E,$00
        db 121,23,6,7,$70
        db $00,$00,$01,$C0,$00,$00,$00,$00,$0F,$F0,$00,$00,$00,$00,$1D,$FC
        db $00,$00,$00,$00,$1B,$FE,$00,$00,$00,$00,$37,$F7,$00,$00,$00,$00
        db $3F,$EF,$00,$00,$00,$00,$7F,$EF,$80,$00
        db 120,29,3,8,$72
        db $1F,$FF,$80,$1C,$CC,$80,$1C,$CC,$80,$13,$33,$80,$13,$33,$80,$1C
        db $CC,$80,$1C,$CC,$80,$13,$33,$80
        db 128,0,1,1,$70
        db $00
        db 128,1,2,7,$72
        db $57,$4B,$45,$49,$57,$7B,$40,$01,$3F,$FE,$1C,$1C,$1C,$1C
        db 128,3,3,1,$70
        db $00,$00,$00
        db 128,6,2,7,$72
        db $57,$4B,$45,$49,$57,$7B,$40,$01,$3F,$FE,$1C,$1C,$1C,$1C
        db 128,8,3,1,$70
        db $00,$00,$00
        db 128,11,3,6,$77
        db $2A,$AA,$80,$55,$55,$00,$2A,$AA,$00,$15,$55,$00,$0D,$56,$00,$03
        db $18,$00
        db 128,14,1,1,$70
        db $00
        db 128,15,2,7,$71
        db $5D,$37,$55,$E3,$7E,$1E,$5F,$F8,$48,$10,$3C,$3C,$3C,$3C
        db 128,17,4,1,$70
        db $00,$00,$00,$00
        db 128,21,2,7,$73
        db $18,$00,$18,$00,$18,$00,$18,$00,$18,$00,$3C,$00,$7E,$00
        db 128,23,6,6,$70
        db $00,$00,$7D,$FF,$80,$00,$00,$00,$7B,$FB,$80,$00,$00,$00,$7F,$FB
        db $80,$00,$00,$00,$3F,$FF,$00,$00,$00,$00,$1F,$FE,$00,$00,$00,$00
        db $07,$F8,$00,$00
        db 128,29,3,7,$72
        db $13,$33,$80,$1F,$FF,$80,$10,$00,$00,$10,$00,$00,$10,$00,$00,$38
        db $00,$00,$7C,$00,$00
        db 136,0,32,8,$60
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07
        db $E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07
        db $18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18
        db $18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18,$18
        db $04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20
        db $04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20,$04,$20
        db $02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43
        db $02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43,$02,$43
        db $02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44
        db $02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44,$02,$44
        db $01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80
        db $01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80
        db $01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80
        db $01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80,$01,$80
        db 144,0,32,7,$60
        db $03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80
        db $03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80,$03,$80
        db $05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80
        db $05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80,$05,$80
        db $0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40
        db $0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40,$0A,$40
        db $56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40
        db $56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40,$56,$40
        db $AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A
        db $AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A,$AC,$2A
        db $B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A
        db $B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A,$B8,$1A
        db $E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07
        db $E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07,$E0,$07
        db 255
; ---- TITLEART END

; ---------------------------------------------------------------------
;  Utilidades
; ---------------------------------------------------------------------
setup:  ld a,r
        ld l,a
        ld h,$5B
        ld (rseed),hl
        jp mkglyphs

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

; A = n -> A al azar de 0 a n-1
rndn:   push bc
        push de
        push hl
        ld e,a
        ld d,0
        call rnd
        ld hl,0
        ld b,8
rn1:    add hl,hl
        rla
        jr nc,rn2
        add hl,de
rn2:    djnz rn1
        ld a,h
        pop hl
        pop de
        pop bc
        ret

tabidx: add a,l
        ld l,a
        jr nc,ti1
        inc h
ti1:    ld a,(hl)
        ret

absa:   or a
        ret p
        neg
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

; HL = 8 bytes: dibujo de un caracter en B, C con el atributo A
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
        ret

; DE = 32 bytes (los cuatro caracteres) en B, C con el atributo A
puttile: ld (sattr),a
        call pt1
        inc c
        call pt1
        dec c
        inc b
        call pt1
        inc c
pt1:    push bc
        call scraddr
        ld b,8
pt2:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pt2
        pop bc
        call attraddr
        ld a,(sattr)
        ld (hl),a
        ret

; Dibujo de 16 x 16 (16 filas de 2 bytes en DE) mezclado con lo que
; haya en la fila B, columna C (pueden ser -1), atributo A. No pinta
; fuera de las filas 0-23 ni de las columnas 0 a clipw-1.
drawspr: ld (sattr),a
        call dshalf
        inc b
        ld hl,16
        add hl,de
        ex de,hl
dshalf: ld a,b
        cp 24
        ret nc
        push de
        call dschar
        inc de
        inc c
        call dschar
        dec c
        pop de
        ret
dschar: ld a,(clipw)
        ld l,a
        ld a,c
        cp l
        ret nc
        push bc
        push de
        call scraddr
        ld b,8
dsc1:   ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc de
        inc h
        djnz dsc1
        pop de
        pop bc
        call attraddr
        ld a,(sattr)
        ld (hl),a
        ret

; ---------------------------------------------------------------------
;  Tabla de dibujos del barrio (se prepara una vez)
; ---------------------------------------------------------------------
; A = numero de dibujo, HL = 8 bytes, C = atributo; HL avanza
putgl:  ld e,a
        ld d,GLY
        ld b,8
pgl1:   ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz pgl1
        ld a,c
        ld (de),a
        ret
; A = primer dibujo, HL = 32 bytes, C = atributo: los cuatro caracteres
puttl:  ld b,4
ptl1:   push af
        push bc
        call putgl
        pop bc
        pop af
        inc a
        djnz ptl1
        ret

mkglyphs: ld hl,GLY*256
        ld de,GLY*256+1
        ld bc,$07FF
        ld (hl),0
        ldir
        ld hl,GATTR*256
        ld de,GATTR*256+1
        ld bc,$00FF
        ld a,(roadp)
        ld (hl),a
        ldir
        ld a,(roadp)
        or 3
        ld c,a
        ld a,4
        ld hl,flagt
        call puttl
        ld a,(roadp)
        ld c,a
        ld a,8
        ld hl,rockt
        call puttl
        ld a,(roadp)
        or 1
        ld c,a
        ld a,12
        ld hl,gast
        call puttl
        ld a,(roadp)
        or $82
        ld c,a
        ld a,32
        ld hl,dflagt
        call puttl
; Manzanas: 16 + cuarto * 4 + calle arriba/abajo * 2 + calle al lado:
; el arbusto con el bordillo en los lados que dan a la calle
        xor a
        ld (wq),a
mw1:    ld a,(wq)
        add a,a
        add a,a
        add a,a
        ld hl,busht
        add a,l
        ld l,a
        jr nc,mw1a
        inc h
mw1a:   ld (wsrc),hl
        xor a
        ld (wvh),a
mw2:    ld hl,(wsrc)
        ld de,wtmp
        ld bc,8
        ldir
        ld a,(wvh)
        bit 1,a
        jr z,mw3
        ld a,(wq)
        cp 2
        ld hl,wtmp
        jr c,mw2a
        ld hl,wtmp+7
mw2a:   ld (hl),$FF
mw3:    ld a,(wvh)
        bit 0,a
        jr z,mw4
        ld a,(wq)
        and 1
        ld c,$80
        jr z,mw3a
        ld c,$01
mw3a:   ld hl,wtmp
        ld b,8
mw3b:   ld a,(hl)
        or c
        ld (hl),a
        inc hl
        djnz mw3b
mw4:    ld a,(wq)
        add a,a
        add a,a
        ld b,a
        ld a,(wvh)
        add a,b
        add a,16
        push af
        ld a,(wallat)
        ld c,a
        pop af
        ld hl,wtmp
        call putgl
        ld hl,wvh
        inc (hl)
        ld a,(hl)
        cp 4
        jr c,mw2
        ld hl,wq
        inc (hl)
        ld a,(hl)
        cp 4
        jr c,mw1
        ret

; ---------------------------------------------------------------------
;  Mapa
; ---------------------------------------------------------------------
; B = fila, C = columna de celda -> HL en MAP
mapaddr: ld a,b
        rrca
        rrca
        rrca
        ld h,a
        and $E0
        or c
        ld l,a
        ld a,h
        and 3
        add a,MAP/256
        ld h,a
        ret

; A = celda en B, C (fuera del barrio es manzana)
cellat: ld a,b
        cp 32
        jr nc,cwall
        ld a,c
        cp 32
        jr nc,cwall
        push hl
        call mapaddr
        ld a,(hl)
        pop hl
        ret
cwall:  ld a,1
        ret

; B, C celda -> HL en CHARMAP (caracter de arriba a la izquierda)
cmaddr: ld a,b
        and 1
        rrca
        ld l,a
        ld a,c
        add a,a
        or l
        ld l,a
        ld a,b
        rra
        and $7F
        add a,CHARMAP/256
        ld h,a
        ret

; B, C, A = tipo: cambia la celda y sus caracteres
setcell: push af
        call mapaddr
        pop af
        ld (hl),a
; Pone en CHARMAP los cuatro caracteres de la celda B, C
cellgl: push bc
        call cellat
        cp 1
        jr z,cgw
        ld hl,gbase
        call tabidx
        ld hl,gtmp
        ld (hl),a
        inc hl
        or a
        jr z,cg1
        inc a
cg1:    ld (hl),a
        inc hl
        jr z,cg2
        inc a
cg2:    ld (hl),a
        inc hl
        jr z,cg3
        inc a
cg3:    ld (hl),a
        jr cgput
cgw:    ld e,0
        dec b
        call cellat
        inc b
        cp 1
        jr z,w1
        set 0,e
w1:     inc b
        call cellat
        dec b
        cp 1
        jr z,w2
        set 1,e
w2:     dec c
        call cellat
        inc c
        cp 1
        jr z,w3
        set 2,e
w3:     inc c
        call cellat
        dec c
        cp 1
        jr z,w4
        set 3,e
w4:     ld a,e
        and 1
        add a,a
        ld d,a                  ; calle arriba * 2
        ld a,e
        rrca
        rrca
        and 1
        ld h,a                  ; calle a la izquierda
        ld a,e
        rrca
        rrca
        rrca
        and 1
        ld l,a                  ; calle a la derecha
        ld a,e
        and 2
        ld e,a                  ; calle abajo * 2
        ld a,16
        add a,d
        add a,h
        ld (gtmp),a
        ld a,20
        add a,d
        add a,l
        ld (gtmp+1),a
        ld a,24
        add a,e
        add a,h
        ld (gtmp+2),a
        ld a,28
        add a,e
        add a,l
        ld (gtmp+3),a
cgput:  pop bc
        push bc
        call cmaddr
        ld a,(gtmp)
        ld (hl),a
        inc l
        ld a,(gtmp+1)
        ld (hl),a
        ld de,63
        add hl,de
        ld a,(gtmp+2)
        ld (hl),a
        inc l
        ld a,(gtmp+3)
        ld (hl),a
        pop bc
        ret

buildcm: ld b,0
bc1:    ld c,0
bc2:    call cellgl
        inc c
        ld a,c
        cp 32
        jr c,bc2
        inc b
        ld a,b
        cp 32
        jr c,bc1
        ret

; B, C movidos una celda en el sentido A
stepd:  push de
        push hl
        ld e,a
        ld hl,dxt
        call tabidx
        add a,c
        ld c,a
        ld a,e
        ld hl,dyt
        call tabidx
        add a,b
        ld b,a
        ld a,e
        pop hl
        pop de
        ret

; Abre la calle de dos celdas que sale del cruce B, C en el sentido A
openl:  push bc
        call stepd
        push af
        call mapaddr
        ld (hl),0
        pop af
        call stepd
        call mapaddr
        ld (hl),0
        pop bc
        ret

; A = distancia (en celdas) de B, C a la salida
dist:   push de
        ld a,c
        sub STX
        call absa
        ld e,a
        ld a,b
        sub STY
        call absa
        add a,e
        pop de
        ret

; Cruce al azar: B, C
rndnode: ld a,10
        call rndn
        ld b,a
        add a,a
        add a,b
        inc a
        ld b,a
        ld a,10
        call rndn
        ld c,a
        add a,a
        add a,c
        inc a
        ld c,a
        ret

; Hace el barrio de la ronda
genmap: ld hl,MAP
        ld de,MAP+1
        ld bc,1023
        ld (hl),1
        ldir
; Cruces en 1, 4, 7... 28
        ld b,1
gn1:    ld c,1
gn2:    call mapaddr
        ld (hl),0
        inc c
        inc c
        inc c
        ld a,c
        cp 30
        jr c,gn2
        inc b
        inc b
        inc b
        ld a,b
        cp 30
        jr c,gn1
; Laberinto en arbol: cada cruce abre hacia arriba o a la derecha
        ld b,1
gn3:    ld c,1
gn4:    ld a,b
        cp 1
        jr nz,gn5
        ld a,c
        cp 28
        jr z,gn7
        ld a,1
        jr gn6
gn5:    ld a,c
        cp 28
        ld a,0
        jr z,gn6
        call rnd
        and 1
gn6:    call openl
gn7:    inc c
        inc c
        inc c
        ld a,c
        cp 30
        jr c,gn4
        inc b
        inc b
        inc b
        ld a,b
        cp 30
        jr c,gn3
; Calles de mas, para que haya vueltas
        ld b,1
gn8:    ld c,1
gn9:    ld a,c
        cp 28
        jr z,gn10
        call rnd
        cp EXTRA
        ld a,1
        call c,openl
gn10:   ld a,b
        cp 28
        jr z,gn11
        call rnd
        cp EXTRA
        ld a,2
        call c,openl
gn11:   inc c
        inc c
        inc c
        ld a,c
        cp 30
        jr c,gn9
        inc b
        inc b
        inc b
        ld a,b
        cp 30
        jr c,gn8
; Sin callejones: el cruce con una sola calle abre otra
        ld b,1
gn12:   ld c,1
gn13:   ld e,0
        xor a
gn14:   push af
        call stepd
        call cellat
        or a
        jr nz,gn15
        inc e
gn15:   pop af
        push af
        xor 2                   ; vuelve
        call stepd
        pop af
        inc a
        cp 4
        jr c,gn14
        ld a,e
        cp 2
        jr nc,gn18
        call rnd
        and 3
        ld e,4
gn16:   push af
        push bc
        call stepd
        call stepd
        call stepd
        ld a,b
        cp 29
        jr nc,gn17
        ld a,c
        cp 29
        jr nc,gn17
        pop bc
        pop af
        push af
        call stepd
        call cellat
        ld d,a
        pop af
        push af
        xor 2
        call stepd
        pop af
        push af
        dec d                   ; manzana entre los dos cruces?
        jr nz,gn17b
        call openl
        pop af
        jr gn18
gn17:   pop bc
gn17b:  pop af
        inc a
        and 3
        dec e
        jr nz,gn16
gn18:   inc c
        inc c
        inc c
        ld a,c
        cp 30
        jr c,gn13
        inc b
        inc b
        inc b
        ld a,b
        cp 30
        jr c,gn12
; Rocas en las calles, lejos de la salida
        ld a,(nrock)
        ld (cnt),a
        or a
        jp z,gr4
        ld e,0
gr1:    dec e
        jr z,gr4
        call rndnode
        call rnd
        and 1
        inc a                   ; derecha o abajo
        ld d,a
        push bc
        call stepd
        call cellat
        or a
        jr nz,gr3
        ld a,d
        call stepd
        call cellat
        or a
        jr nz,gr3
        call rnd
        and 1
        jr z,gr2
        ld a,d
        xor 2
        call stepd              ; la primera celda
gr2:    call dist
        cp 6
        jr c,gr3
        call mapaddr
        ld (hl),3
        ld hl,cnt
        dec (hl)
        jr z,gr3b
gr3:    pop bc
        jr gr1
gr3b:   pop bc
gr4:
; Se marcan (bit 7) las calles a las que se llega desde la salida
        ld b,STY
        ld c,STX
        call mapaddr
        set 7,(hl)
fl1:    xor a
        ld (flch),a
        ld hl,MAP+32
        ld bc,1024-64
fl2:    bit 7,(hl)
        jr z,fl3
        push hl
        dec hl
        call flv
        inc hl
        inc hl
        call flv
        ld de,-33
        add hl,de
        call flv
        ld de,64
        add hl,de
        call flv
        pop hl
fl3:    inc hl
        dec bc
        ld a,b
        or c
        jr nz,fl2
        ld a,(flch)
        or a
        jr nz,fl1
; Banderas: la primera es la de cuadros
        ld hl,flags
        ld (flagp),hl
        ld a,NFLAGS
        ld (cnt),a
        ld a,5
        ld (ptype),a
gf1:    ld a,8
        call place
        ld hl,(flagp)
        ld (hl),b
        inc hl
        ld (hl),c
        inc hl
        ld (flagp),hl
        ld a,2
        ld (ptype),a
        ld hl,cnt
        dec (hl)
        jr nz,gf1
; Gasolinera
        ld a,(bonus)
        or a
        jr nz,gg1
        ld a,(round)
        cp 2
        jr c,gg1
        ld a,4
        ld (ptype),a
        ld a,10
        call place
gg1:
; Salida de los perseguidores: cruces lejos del jugador
        ld ix,ENEM
        ld a,NEMAX
        ld (cnt),a
        ld a,6
        ld (ptype),a
ge1:    ld d,0
ge2:    call rndnode
        dec d
        jr z,ge3
        call dist
        cp 16
        jr c,ge2
ge3:    call mapaddr
        ld a,(hl)
        cp $80
        jr nz,ge2
        ld (hl),$86             ; usado
        ld a,c
        add a,a
        ld (ix+6),a
        ld a,b
        add a,a
        ld (ix+7),a
        ld de,16
        add ix,de
        ld hl,cnt
        dec (hl)
        jr nz,ge1
; Se quitan las marcas
        ld hl,MAP
        ld bc,1024
gc1:    ld a,(hl)
        and $7F
        cp 6
        jr nz,gc2
        xor a
gc2:    ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,gc1
        jp buildcm

flv:    ld a,(hl)
        or a
        ret nz
        ld (hl),$80
        ld a,1
        ld (flch),a
        ret

; Pone el tipo ptype en una calle alcanzable a A celdas o mas de la
; salida; devuelve la celda en B, C
place:  ld (pmin),a
        ld e,0
pl0:    dec e
        jr nz,pl0a
        xor a
        ld (pmin),a
pl0a:   call rnd
        and 31
        ld b,a
        call rnd
        and 31
        ld c,a
        call mapaddr
        ld a,(hl)
        cp $80
        jr nz,pl0
        call dist
        push hl
        ld hl,pmin
        cp (hl)
        pop hl
        jr c,pl0
        ld a,(ptype)
        ld (hl),a
        ret

; ---------------------------------------------------------------------
;  Dibujo de la ventana
; ---------------------------------------------------------------------
calccam: ld a,(px)
        call cam1
        ld (camx),a
        ld a,(py)
        call cam1
        ld (camy),a
        ret
cam1:   sub 11
        jr nc,cm1
        xor a
cm1:    cp 41
        ret c
        ld a,40
        ret

; B, C = y, x en el barrio, DE = dibujo, A = atributo: a la lista
addspr: ld (sattr),a
        ld a,(camy)
        ld l,a
        ld a,b
        sub l
        ld b,a
        inc a
        cp 25
        ret nc
        ld a,(camx)
        ld l,a
        ld a,c
        sub l
        ld c,a
        inc a
        cp 25
        ret nc
        ld hl,(sprp)
        ld (hl),b
        inc hl
        ld (hl),c
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(sattr)
        ld (hl),a
        inc hl
        ld (sprp),hl
        ld hl,nspr
        inc (hl)
        ret

render: call calccam
        ld hl,SPRL
        ld (sprp),hl
        xor a
        ld (nspr),a
; humo
        ld ix,SMOKE
        ld a,NSMK
rs1:    push af
        ld a,(ix+0)
        or a
        jr z,rs2
        ld b,(ix+2)
        ld c,(ix+1)
        ld de,smokegfx
        ld a,(smokei)
        ld hl,roadp
        or (hl)
        call addspr
rs2:    ld de,4
        add ix,de
        pop af
        dec a
        jr nz,rs1
; perseguidores
        ld ix,ENEM
        ld a,NEMAX
rs3:    push af
        ld a,(ix+0)
        cp 2
        jr c,rs5
        ld a,(ix+3)
        jr z,rs4
        ld a,(tick)             ; tonto: da vueltas
        add a,(ix+6)
rs4:    and 3
        rrca
        rrca
        rrca
        ld l,a                  ; sentido * 32
        ld h,0
        ld de,ecar
        add hl,de
        ex de,hl
        ld b,(ix+2)
        ld c,(ix+1)
        ld a,(roadp)
        or 2
        call addspr
rs5:    ld de,16
        add ix,de
        pop af
        dec a
        jr nz,rs3
; jugador
        ld de,explgfx
        ld a,(roadp)
        or $82
        ld b,a
        ld a,(pdead)
        or a
        ld a,b
        jr nz,rs6
        ld a,(pdir)
        rrca
        rrca
        rrca
        ld l,a
        ld h,0
        ld de,pcar
        add hl,de
        ex de,hl
        ld a,(roadp)
        or 1
rs6:    ld hl,py
        ld b,(hl)
        ld hl,px
        ld c,(hl)
        call addspr
; filas
        ld a,(camy)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(camx)
        ld e,a
        ld d,CHARMAP/256
        add hl,de
        ld (cmrow),hl
        xor a
        ld (rrow),a
rr1:    ld b,a
        ld c,0
        call attraddr
        ld (tmpa),hl
        call scraddr
        ld bc,(cmrow)
        exx
        ld hl,(tmpa)
        ld b,24
        exx
        call drawrow
        ld hl,(cmrow)
        ld de,64
        add hl,de
        ld (cmrow),hl
        ld a,(rrow)
        call sprrow
        ld hl,rrow
        inc (hl)
        ld a,(hl)
        cp 24
        jr c,rr1
        ld a,24
; Dibuja los de la lista cuya fila de arriba es A-1
sprrow: dec a
        ld (sptg),a
        ld a,(nspr)
        or a
        ret z
        ld b,a
        ld hl,SPRL
sr1:    ld a,(sptg)
        cp (hl)
        jr nz,sr2
        push bc
        push hl
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        call drawspr
        pop hl
        pop bc
sr2:    ld de,5
        add hl,de
        djnz sr1
        ret

; Una fila de la ventana: HL pantalla, BC en CHARMAP, HL' atributos,
; B' = 24
drawrow: ld a,(bc)
        inc c
        ld e,a
        ld d,GLY
        ld a,(de)
        ld (hl),a
        inc d
        inc h
        ld a,(de)
        ld (hl),a
        inc d
        inc h
        ld a,(de)
        ld (hl),a
        inc d
        inc h
        ld a,(de)
        ld (hl),a
        inc d
        inc h
        ld a,(de)
        ld (hl),a
        inc d
        inc h
        ld a,(de)
        ld (hl),a
        inc d
        inc h
        ld a,(de)
        ld (hl),a
        inc d
        inc h
        ld a,(de)
        ld (hl),a
        ld a,h
        sub 7
        ld h,a
        inc l
        inc d
        ld a,(de)
        exx
        ld (hl),a
        inc l
        dec b
        exx
        jr nz,drawrow
        ret

; ---------------------------------------------------------------------
;  Radar
; ---------------------------------------------------------------------
; Punto de 2 x 2 pixeles de la celda B, C
rplot:  ld a,b
        cp 32
        ret nc
        ld a,c
        cp 32
        ret nc
        ld a,b
        add a,a
        add a,96
        ld d,a
        and 7
        ld h,a
        ld a,d
        and $C0
        rrca
        rrca
        rrca
        or h
        or $40
        ld h,a
        ld a,d
        and $38
        add a,a
        add a,a
        ld l,a
        ld a,c
        srl a
        srl a
        add a,24
        or l
        ld l,a
        ld a,c
        and 3
        ld e,$C0
        jr z,rp2
rp1:    srl e
        srl e
        dec a
        jr nz,rp1
rp2:    ld a,(hl)
        or e
        ld (hl),a
        inc h
        ld a,(hl)
        or e
        ld (hl),a
        ret

drawradar: ld b,12
dr0:    ld c,24
        call scraddr
        ld d,8
dr1:    push hl
        xor a
        ld (hl),a
        inc l
        ld (hl),a
        inc l
        ld (hl),a
        inc l
        ld (hl),a
        inc l
        ld (hl),a
        inc l
        ld (hl),a
        inc l
        ld (hl),a
        inc l
        ld (hl),a
        pop hl
        inc h
        dec d
        jr nz,dr1
        inc b
        ld a,b
        cp 20
        jr c,dr0
; banderas
        ld hl,flags
        ld a,NFLAGS
dr2:    push af
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        push hl
        call rplot
        pop hl
        pop af
        dec a
        jr nz,dr2
; perseguidores, parpadeando
        ld a,(tick)
        and 2
        jr z,dr5
        ld ix,ENEM
        ld a,NEMAX
dr3:    push af
        ld a,(ix+0)
        cp 2
        jr c,dr4
        ld a,(ix+2)
        inc a
        srl a
        ld b,a
        ld a,(ix+1)
        inc a
        srl a
        ld c,a
        call rplot
dr4:    ld de,16
        add ix,de
        pop af
        dec a
        jr nz,dr3
; jugador: una cruz
dr5:    ld a,(py)
        inc a
        srl a
        ld b,a
        ld a,(px)
        inc a
        srl a
        ld c,a
        call rplot
        dec c
        call rplot
        inc c
        inc c
        call rplot
        dec c
        dec b
        call rplot
        inc b
        inc b
        jp rplot

; ---------------------------------------------------------------------
;  Panel
; ---------------------------------------------------------------------
cls:    ld hl,$4000
        ld de,$4001
        ld bc,6143
        ld (hl),0
        ldir
        ld hl,$5800
        ld de,$5801
        ld bc,767
        ld (hl),$47
        ldir
        ret

drawhud: ld hl,txtrec
        ld bc,0*256+25
        call prints
        ld bc,0*256+24
        ld e,8
        ld a,$42
        call fillattr
        call drawhi
        ld hl,txtpts
        ld bc,2*256+25
        call prints
        ld bc,2*256+24
        ld e,8
        ld a,$45
        call fillattr
        call drawscore
        ld hl,txtfuel
        ld a,(bonus)
        or a
        jr z,dh0
        ld hl,txttime
dh0:    ld bc,5*256+24
        call prints
        ld bc,5*256+24
        ld e,8
        ld a,$46
        call fillattr
        call drawfuel
        ld hl,txtflags
        ld bc,8*256+24
        call prints
        ld bc,8*256+24
        ld e,8
        ld a,$43
        call fillattr
        call drawflags
        ld b,12
dh1:    ld c,24
        ld e,8
        ld a,RADARA
        call fillattr
        inc b
        ld a,b
        cp 20
        jr c,dh1
        call drawround
        jp drawlives

drawscore: ld hl,(score)
        ld bc,3*256+25
        call pnum5
        ld a,'0'
        jp printat
drawhi: ld hl,(hiscore)
        ld bc,1*256+25
        call pnum5
        ld a,'0'
        jp printat

drawround: ld hl,txtround
        ld bc,21*256+24
        call prints
        ld a,(round)
        cp 100
        jr c,dro1
        ld a,99
dro1:   ld bc,21*256+30
        call print2
        ld bc,21*256+24
        ld e,8
        ld a,$47
        jp fillattr

; Barra de gasolina en la fila 6
drawfuel: ld a,(fuel)
        ld e,a
        ld c,24
df1:    ld a,e
        cp 8
        jr c,df2
        ld a,8
df2:    push de
        ld hl,fuelmask
        call tabidx
        ld d,a
        ld b,6
        call scraddr
        ld (hl),0
        inc h
        ld (hl),d
        inc h
        ld (hl),d
        inc h
        ld (hl),d
        inc h
        ld (hl),d
        inc h
        ld (hl),d
        inc h
        ld (hl),d
        inc h
        ld (hl),0
        pop de
        ld a,e
        sub 8
        jr nc,df3
        xor a
df3:    ld e,a
        inc c
        ld a,c
        cp 32
        jr c,df1
        ld a,(fuel)
        cp 17
        ld a,$46
        jr nc,df4
        ld a,(fuel)
        or a
        ld a,$42
        jr nz,df4
        ld a,$C2
df4:    ld bc,6*256+24
        ld e,8
        jp fillattr

; Banderas que quedan, en las filas 9 y 10
drawflags: ld c,0
dfl1:   ld a,c
        and 7
        add a,24
        ld e,a
        ld a,c
        rrca
        rrca
        rrca
        and 1
        add a,9
        ld b,a
        ld a,(flagsl)
        ld d,a
        ld a,c
        cp d
        ld hl,flagicon
        jr c,dfl2
        ld hl,blank8
dfl2:   push bc
        ld c,e
        ld a,$43
        call putglyph
        pop bc
        inc c
        ld a,c
        cp NFLAGS
        jr c,dfl1
        ret

; Vidas de reserva en la fila 23
drawlives: ld c,24
dl1:    ld a,(lives)
        add a,22
        ld hl,caricon
        cp c
        jr nc,dl2
        ld hl,blank8
dl2:    ld b,23
        ld a,$45
        push bc
        call putglyph
        pop bc
        inc c
        ld a,c
        cp 32
        jr c,dl1
        ret

; A = puntos / 10
addscore: ld e,a
        ld d,0
        ld hl,(score)
        add hl,de
        ld (score),hl
        call drawscore
        ld hl,(score)           ; una vida mas a los 20000 puntos
        ld de,(nextx)
        or a
        sbc hl,de
        jr c,as1
        ld hl,$FFFF            ; y ya no hay mas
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

; HL = texto, B = fila: centrado en la ventana
msgv:   push hl
        ld c,0
mv1:    ld a,(hl)
        or a
        jr z,mv2
        inc hl
        inc c
        jr mv1
mv2:    ld a,24
        sub c
        srl a
        ld e,c
        ld c,a
        pop hl
        push bc
        push de
        call prints
        pop de
        pop bc
        ld a,MSGA
        jp fillattr

; ---------------------------------------------------------------------
;  Teclado: bit 0 izquierda (O 5), 1 derecha (P 8), 2 arriba (Q 7),
;  3 abajo (A 6), 4 humo (Z X M 0), 6 BREAK (CAPS+ESPACIO),
;  7 pausa (ENTER)
; ---------------------------------------------------------------------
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
        and 6
        cp 6
        jr z,rk5
        set 4,c
rk5:    ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,rk6
        set 0,c
rk6:    ld a,$EF
        in a,($FE)
        bit 2,a
        jr nz,rk7
        set 1,c
rk7:    bit 3,a
        jr nz,rk8
        set 2,c
rk8:    bit 4,a
        jr nz,rk9
        set 3,c
rk9:    bit 0,a
        jr nz,rk10
        set 4,c
rk10:   ld a,$BF
        in a,($FE)
        rra
        jr c,rk11
        set 7,c
rk11:   ld a,$7F
        in a,($FE)
        bit 2,a
        jr nz,rk12
        set 4,c
rk12:   rra
        jr c,rk13
        bit 0,b
        jr nz,rk13
        set 6,c
rk13:   ld a,c
        ret

; ---------------------------------------------------------------------
;  Sonido
; ---------------------------------------------------------------------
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
; Barrido: C = semiperiodo inicial, E = paso (con signo), B = notas
sweep:  push bc
        ld b,6
        call tone
        pop bc
        ld a,c
        add a,e
        ld c,a
        djnz sweep
        ret
; HL = notas (ciclos, semiperiodo), terminadas en 0
tune:   ld a,(hl)
        or a
        ret z
        ld b,a
        inc hl
        ld c,(hl)
        inc hl
        push hl
        call tone
        pop hl
        ld b,4
tu1:    halt
        djnz tu1
        jr tune

waitstep: ld hl,23672
ws1:    ld a,(lastf)
        ld b,a
        ld a,(hl)
        sub b
        cp STEPF
        jr nc,ws2
        halt
        jr ws1
ws2:    ld a,(hl)
        ld (lastf),a
        ret

; B = cuadros
waitn:  halt
        djnz waitn
        ld a,(23672)
        ld (lastf),a
        ret

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   exx
        push hl                 ; BASIC necesita H'L' al volver
        exx
        call mkglyphs
        ld a,24
        ld (clipw),a
        ld hl,0
        ld (score),hl
        ld hl,2000
        ld (nextx),hl
        ld a,3
        ld (lives),a
        xor a
        ld (round),a
        ld a,(23672)
        ld (lastf),a
gm1:    call newround
gm2:    call resetpos
        call drawall
        call readymsg
        call play
        cp 2
        jr z,gend
        or a
        jr z,gm3
        ld a,(inflives)
        or a
        jr nz,gm2
        ld hl,lives
        dec (hl)
        jr nz,gm2
        jr gend
gm3:    call roundbonus
        jr gm1
gend:   xor a
        out ($FE),a
        ld a,32
        ld (clipw),a
        exx
        pop hl
        exx
        ld bc,(score)
        ret

; Las rondas van de tres en tres: dos con perseguidores y una
; contrarreloj; cada serie de tres tiene sus colores
newround: ld hl,round
        inc (hl)
        ld a,(hl)
        dec a
        ld c,0
nrp1:   cp 3
        jr c,nrp2
        sub 3
        inc c
        jr nrp1
nrp2:   cp 2                    ; la tercera de la serie
        ld a,0
        jr nz,nrp3
        inc a
nrp3:   ld (bonus),a
        ld a,c
nrp4:   cp 3
        jr c,nrp5
        sub 3
        jr nrp4
nrp5:   ld c,a
        add a,a
        add a,c
        ld hl,palette
        add a,l
        ld l,a
        jr nc,nrp6
        inc h
nrp6:   ld a,(hl)
        ld (roadp),a
        inc hl
        ld a,(hl)
        ld (wallat),a
        inc hl
        ld a,(hl)
        ld (smokei),a
        call mkglyphs
        ld a,(round)
        add a,2
        cp NEMAX+1
        jr c,nr1
        ld a,NEMAX
nr1:    ld (nen),a
        ld a,(round)
        add a,12
        cp 19
        jr c,nr2
        ld a,18
nr2:    ld (espd),a
        ld a,(round)
        ld b,a
        ld a,112
nr3:    sub 16
        jr c,nr3b
        cp 32
        jr nc,nr3c
nr3b:   ld a,32
        jr nr4
nr3c:   djnz nr3
nr4:    ld (erand),a
        ld a,(round)
        inc a
        cp 9
        jr c,nr5
        ld a,8
nr5:    ld (nrock),a
        ld a,FUELRATE
        ld (frate),a
        ld a,(bonus)
        or a
        jr z,nr6
        xor a                   ; contrarreloj: sin perseguidores ni rocas
        ld (nen),a
        ld (nrock),a
        ld a,TIMERATE
        ld (frate),a
nr6:    call drawwait
        call genmap
        ld a,FUELMAX
        ld (fuel),a
        ld a,(frate)
        ld (fuelc),a
        ld a,NFLAGS
        ld (flagsl),a
        xor a
        ld (dbl),a
        ld (fcount),a
        ret

drawwait: call cls
        ld hl,txtwait
        ld b,11
        jp msgv

resetpos: ld a,STX*2
        ld (px),a
        ld a,STY*2
        ld (py),a
        xor a
        ld (pdir),a
        ld (pacc),a
        ld (pdead),a
        ld (smkwait),a
        ld (wtime),a
        ld a,$FF
        ld (wish),a
        ld hl,SMOKE
        ld b,NSMK*4
rp00:   ld (hl),0
        inc hl
        djnz rp00
        ld ix,ENEM
        ld a,(nen)
        ld c,a
        ld b,0
rp01:   ld a,b
        cp c
        ld a,0
        jr nc,rp02
        inc a
rp02:   ld (ix+0),a
        ld a,b
        add a,a
        add a,a
        add a,a
        add a,a
        sub b
        sub b
        add a,10                ; salen cada 14 pasos
        ld (ix+5),a
        ld (ix+3),2
        ld (ix+4),0
        ld a,(ix+6)
        ld (ix+1),a
        ld a,(ix+7)
        ld (ix+2),a
        ld de,16
        add ix,de
        inc b
        ld a,b
        cp NEMAX
        jr c,rp01
        ret

drawall: call cls
        call drawhud
        call drawradar
        jp render

readymsg: ld hl,txtround
        ld b,9
        call msgv
        ld a,(round)
        ld bc,9*256+14
        call print2
        ld a,(bonus)
        or a
        jr nz,rm1
        ld hl,txtready
        ld b,13
        call msgv
        jr rm2
rm1:    ld hl,txtcontra
        ld b,12
        call msgv
        ld hl,txtnoen
        ld b,14
        call msgv
rm2:    ld hl,jingle
        call tune
        ld b,25
        call waitn
        ret

; Bucle de una vida: A = 0 ronda superada, 1 choque, 2 abandona
play:   call waitstep
        ld hl,tick
        inc (hl)
        call drawradar
        call render
        call readkeys
        ld (keys),a
        bit 6,a
        jr z,py1
        ld a,2
        ret
py1:    bit 7,a
        call nz,pause
        call steer
        call smokekey
        call playerupd
        call collide
        ld a,(pdead)
        or a
        jr nz,pydie
        call enemiesupd
        ld a,(pdead)
        or a
        jr nz,pydie
        call smokeupd
        call fuelupd
        ld a,(bonus)            ; contrarreloj: se acaba con el tiempo
        or a
        jr z,py2
        ld a,(fuel)
        or a
        jr z,py3
py2:    ld a,(flagsl)
        or a
        jr nz,play
py3:    call drawradar
        call render
        xor a
        ret
pydie:  call crash
        ld a,1
        ret

pause:  ld hl,txtpause
        ld b,11
        call msgv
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
        ret

crash:  ld b,30
cr1:    push bc
        call waitstep
        call render
        call rnd
        and 31
        add a,10
        ld b,a
        call noise
        pop bc
        djnz cr1
        ld b,25
        jp waitn

roundbonus: ld hl,txtclear
        ld a,(flagsl)
        or a
        jr z,rb0
        ld hl,txttimeup
rb0:    ld b,9
        call msgv
        ld hl,fanfare
        call tune
        ld b,25
        call waitn
        ld a,(fuel)
        or a
        jr z,rb2
        ld hl,txtbonus
        ld a,(bonus)
        or a
        jr z,rb0b
        ld hl,txttbonus
rb0b:   ld b,13
        call msgv
rb1:    ld a,(fuel)
        or a
        jr z,rb2
        dec a
        ld (fuel),a
        call drawfuel
        ld a,2
        call addscore
        ld bc,6*256+40
        call tone
        halt
        jr rb1
rb2:    ld b,50
        jp waitn

; Teclas de direccion -> giro pedido
steer:  ld a,(keys)
        ld c,0
        bit 2,a
        jr z,st1
        set 0,c
st1:    bit 1,a
        jr z,st2
        set 1,c
st2:    bit 3,a
        jr z,st3
        set 2,c
st3:    bit 0,a
        jr z,st4
        set 3,c
st4:    ld a,c
        or a
        jr nz,st5
        ld hl,wtime
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ret nz
        ld a,$FF
        ld (wish),a
        ret
st5:    ld a,WISHT
        ld (wtime),a
        ld a,(pdir)
        ld (wish),a
        ld b,0
st6:    rr c
        jr nc,st7
        ld a,(pdir)
        cp b
        jr z,st7
        ld a,b
        ld (wish),a
        ret
st7:    inc b
        ld a,b
        cp 4
        jr c,st6
        ret

; A = sentido, B, C = celda: acarreo si no es manzana
pfree:  push af
        push bc
        call stepd
        call cellat
        pop bc
        cp 1
        jr z,pfn
        pop af
        scf
        ret
pfn:    pop af
        or a
        ret

; Avance del jugador segun su velocidad
playerupd: ld a,(bonus)
        or a
        ld a,BONSPD
        jr nz,pu1
        ld a,(fuel)
        or a
        ld a,16
        jr nz,pu1
        ld a,8
pu1:    ld hl,pacc
        add a,(hl)
        ld (hl),a
pu2:    ld a,(pacc)
        cp 16
        ret c
        sub 16
        ld (pacc),a
        call pmove1
        ld a,(pdead)
        or a
        ret nz
        jr pu2

pmove1: ld a,(px)
        ld c,a
        ld a,(py)
        ld b,a
        or c
        and 1
        jr nz,pm5
        srl b
        srl c
        ld a,(wish)
        cp 4
        jr nc,pm2
        call pfree
        jr c,pmset
pm2:    ld a,(pdir)
        call pfree
        jr c,pm6
        ld a,(pdir)
        inc a
        ld d,a
        call rnd
        and 2
        add a,d
        and 3
        call pfree
        jr c,pmset
        xor 2
        call pfree
        jr c,pmset
        ld a,(pdir)
        xor 2
        jr pmset
pm5:    ld a,(pdir)
        xor 2
        ld e,a
        ld a,(wish)
        cp e
        jr nz,pm6
pmset:  ld (pdir),a
pm6:    ld a,(pdir)
        ld hl,dxt
        call tabidx
        ld hl,px
        add a,(hl)
        ld (hl),a
        ld a,(pdir)
        ld hl,dyt
        call tabidx
        ld hl,py
        add a,(hl)
        ld (hl),a
; Celdas que pisa el coche
        ld a,(py)
        ld b,a
        ld a,(px)
        ld c,a
        srl b
        srl c
        call pcell
        ld a,(py)
        inc a
        ld b,a
        ld a,(px)
        inc a
        ld c,a
        srl b
        srl c
pcell:  call cellat
        cp 3
        jr z,pcrock
        cp 2
        jr z,pcflag
        cp 5
        jr z,pcdflag
        cp 4
        jr z,pcgas
        ret
pcrock: ld a,1
        ld (pdead),a
        ret
pcgas:  xor a
        call setcell
        ld a,FUELMAX
        ld (fuel),a
        ld a,FUELRATE
        ld (fuelc),a
        call drawfuel
        ld a,20
        call addscore
        ld bc,4*256+90
        ld e,-10
        jp sweep
pcdflag: ld a,1
        ld (dbl),a
pcflag: xor a
        call setcell
        ld hl,flags             ; fuera del radar
        ld e,NFLAGS
pf1:    ld a,(hl)
        cp b
        inc hl
        jr nz,pf2
        ld a,(hl)
        cp c
        jr nz,pf2
        dec hl
        ld (hl),$FF
        jr pf3
pf2:    inc hl
        dec e
        jr nz,pf1
pf3:    ld hl,flagsl
        dec (hl)
        call drawflags
        ld hl,fcount
        inc (hl)
        ld a,(hl)
        ld b,a
        add a,a
        add a,a
        add a,b
        add a,a                 ; * 10
        ld b,a
        ld a,(dbl)
        or a
        ld a,b
        jr z,pf4
        add a,a
pf4:    call addscore
        ld hl,flagtune
        ld a,(dbl)
        or a
        jr z,pf5
        ld hl,dflagtune
pf5:    jp tune

; Choque con los perseguidores
collide: ld ix,ENEM
        ld b,NEMAX
co1:    ld a,(ix+0)
        cp 2
        call nc,ecoll
        ld de,16
        add ix,de
        djnz co1
        ret
ecoll:  ld a,(px)
        sub (ix+1)
        call absa
        cp 2
        ret nc
        ld a,(py)
        sub (ix+2)
        call absa
        cp 2
        ret nc
        ld a,1
        ld (pdead),a
        ret

; Humo
smokekey: ld a,(bonus)
        or a
        ret nz
        ld hl,smkwait
        ld a,(hl)
        or a
        jr z,sk1
        dec (hl)
        ret
sk1:    ld a,(keys)
        bit 4,a
        ret z
        ld a,(fuel)
        or a
        ret z
        ld ix,SMOKE
        ld b,NSMK
sk2:    ld a,(ix+0)
        or a
        jr z,sk3
        ld de,4
        add ix,de
        djnz sk2
        ret
sk3:    ld (ix+0),SMKT
        ld a,(px)
        ld (ix+1),a
        ld a,(py)
        ld (ix+2),a
        ld a,SMKCD
        ld (smkwait),a
        ld hl,fuel
        dec (hl)
        call drawfuel
        ld b,60
        jp noise

smokeupd: ld hl,SMOKE
        ld b,NSMK
su1:    ld a,(hl)
        or a
        jr z,su2
        dec (hl)
su2:    inc hl
        inc hl
        inc hl
        inc hl
        djnz su1
        ret

; Perseguidor tocando humo: se queda tonto
esmoke: ld hl,SMOKE
        ld b,NSMK
es1:    ld a,(hl)
        or a
        jr z,es2
        inc hl
        ld a,(hl)
        sub (ix+1)
        call absa
        cp 2
        jr nc,es3
        inc hl
        ld a,(hl)
        sub (ix+2)
        call absa
        cp 2
        jr nc,es4
        ld (ix+0),3
        ld (ix+5),STUNT
        ret
es2:    inc hl
es3:    inc hl
es4:    inc hl
        inc hl
        djnz es1
        ret

fuelupd: ld hl,fuelc
        dec (hl)
        ret nz
        ld a,(frate)
        ld (hl),a
        ld hl,fuel
        ld a,(hl)
        or a
        ret z
        dec (hl)
        call drawfuel
        ld a,(fuel)
        cp 16
        ret nc
        ld bc,20*256+30         ; aviso: queda poca
        jp tone

; ---------------------------------------------------------------------
;  Perseguidores
; ---------------------------------------------------------------------
enemiesupd: ld ix,ENEM
        ld a,NEMAX
eu1:    push af
        call enemy
        ld de,16
        add ix,de
        pop af
        dec a
        jr nz,eu1
        ret

enemy:  ld a,(ix+0)
        or a
        ret z
        cp 1
        jr nz,en1
        dec (ix+5)              ; espera para salir
        ret nz
        ld (ix+0),2
        jp ecoll
en1:    cp 3
        jr nz,en2
        dec (ix+5)              ; tonto
        jp nz,ecoll
        ld (ix+0),2
en2:    ld a,(espd)
        add a,(ix+4)
        ld (ix+4),a
en3:    ld a,(ix+4)
        cp 16
        ret c
        sub 16
        ld (ix+4),a
        call emove1
        call ecoll
        call esmoke
        ld a,(ix+0)
        cp 2
        ret nz
        jr en3

emove1: ld a,(ix+1)
        ld c,a
        ld a,(ix+2)
        ld b,a
        or c
        and 1
        jp nz,emgo
        srl b
        srl c
        ld a,(px)
        inc a
        srl a
        ld (tpx),a
        ld a,(py)
        inc a
        srl a
        ld (tpy),a
        xor a
        ld (nopt),a
        call rnd
        and 3
        ld (doff),a
        ld e,0
em1:    ld a,(doff)
        add a,e
        and 3
        ld d,a
        ld a,(ix+3)
        xor 2
        cp d
        jr z,em2
        ld a,d
        push bc
        call stepd
        call cellat
        pop bc
        cp 1
        jr z,em2
        cp 3
        jr z,em2
        ld hl,opts
        ld a,(nopt)
        add a,l
        ld l,a
        jr nc,em1a
        inc h
em1a:   ld (hl),d
        ld hl,nopt
        inc (hl)
em2:    inc e
        ld a,e
        cp 4
        jr c,em1
        ld a,(nopt)
        or a
        jr nz,em3
        ld a,(ix+3)
        xor 2
        ld (ix+3),a
        jr emgo
em3:    call rnd
        ld hl,erand
        cp (hl)
        jr nc,em4
        ld a,(nopt)
        call rndn
        ld hl,opts
        call tabidx
        ld (ix+3),a
        jr emgo
em4:    ld a,255
        ld (bestd),a
        ld hl,opts
        ld a,(nopt)
        ld (cnt),a
em5:    ld a,(hl)
        push hl
        push bc
        call stepd
        ld d,a
        ld a,(tpx)
        sub c
        call absa
        ld e,a
        ld a,(tpy)
        sub b
        call absa
        add a,e
        pop bc
        ld hl,bestd
        cp (hl)
        jr nc,em6
        ld (hl),a
        ld a,d
        ld (bestdir),a
em6:    pop hl
        inc hl
        ld a,(cnt)
        dec a
        ld (cnt),a
        jr nz,em5
        ld a,(bestdir)
        ld (ix+3),a
emgo:   ld a,(ix+3)
        ld hl,dxt
        call tabidx
        add a,(ix+1)
        ld (ix+1),a
        ld a,(ix+3)
        ld hl,dyt
        call tabidx
        add a,(ix+2)
        ld (ix+2),a
        ret

; ---------------------------------------------------------------------
;  Presentacion: dibujos de la leyenda
; ---------------------------------------------------------------------
titlegfx: ld a,32
        ld (clipw),a
        ld bc,6*256+2
        ld de,pcar
        ld a,PCARA
        call drawspr
        ld bc,6*256+17
        ld de,ecar
        ld a,ECARA
        call drawspr
        ld bc,9*256+2
        ld de,flagt
        ld a,FLAGA
        call puttile
        ld bc,9*256+17
        ld de,dflagt
        ld a,DFLAGA
        call puttile
        ld bc,12*256+2
        ld de,rockt
        ld a,ROCKA
        call puttile
        ld bc,12*256+17
        ld de,gast
        ld a,GASA
        call puttile
        ld bc,15*256+2
        ld de,smokegfx
        ld a,SMOKEA
        call drawspr
        ld a,24
        ld (clipw),a
        ret

; ---------------------------------------------------------------------
;  Tablas
; ---------------------------------------------------------------------
dxt:    db 0,1,0,255
dyt:    db 255,0,1,0
gbase:  db 0,0,4,8,12,32
fuelmask: db $00,$80,$C0,$E0,$F0,$F8,$FC,$FE,$FF
; Colores de cada serie de tres rondas: papel de la calle, manzanas, tinta
; del humo (verano, nieve, noche)
palette: db $30,$20,7, $38,$28,0, $28,$0D,7
jingle: db 30,60,30,48,30,40,60,30,0
fanfare: db 30,40,30,32,30,27,30,20,80,20,0
flagtune: db 20,30,20,24,0
dflagtune: db 20,30,20,24,20,20,30,15,0

txtrec: db "RECORD",0
txtpts: db "PUNTOS",0
txtfuel: db "GASOLINA",0
txtflags: db "BANDERAS",0
txtround: db "RONDA   ",0
txtready: db " PREPARADO ",0
txtpause: db " PAUSA ",0
txtclear: db " RONDA SUPERADA ",0
txtbonus: db " BONO DE GASOLINA ",0
txtwait: db " UN MOMENTO... ",0
txttime: db "TIEMPO  ",0
txtcontra: db " CONTRARRELOJ ",0
txtnoen: db " SIN PERSEGUIDORES ",0
txttimeup: db " SE ACABO EL TIEMPO ",0
txttbonus: db " BONO DE TIEMPO ",0

; ---------------------------------------------------------------------
;  Dibujos (las lineas ";|" son el dibujo; los db se sacan de ellas)
; ---------------------------------------------------------------------
; Coche del jugador: arriba, derecha, abajo, izquierda
; @sprite4 pcar
;| ......XXXX......
;| .....XXXXXX.....
;| .XX..X.XX.X..XX.
;| .XX.XX....XX.XX.
;| .XXXXX.XX.XXXXX.
;| .XX.X.XXXX.X.XX.
;| ....X.X..X.X....
;| ....X.X..X.X....
;| ....X.XXXX.X....
;| ....XX....XX....
;| .XX.XXXXXXXX.XX.
;| .XXXXX.XX.XXXXX.
;| .XX.XXXXXXXX.XX.
;| .XX..X....X..XX.
;| ...XXXXXXXXXX...
;| ................
pcar:   db $03,$C0,$07,$E0,$65,$A6,$6C,$36,$7D,$BE,$6B,$D6,$0A,$50,$0A,$50
        db $0B,$D0,$0C,$30,$6F,$F6,$7D,$BE,$6F,$F6,$64,$26,$1F,$F8,$00,$00
        db $00,$00,$3C,$3C,$3C,$3C,$48,$10,$5F,$F8,$7E,$1E,$55,$E3,$5D,$37
        db $5D,$37,$55,$E3,$7E,$1E,$5F,$F8,$48,$10,$3C,$3C,$3C,$3C,$00,$00
        db $00,$00,$1F,$F8,$64,$26,$6F,$F6,$7D,$BE,$6F,$F6,$0C,$30,$0B,$D0
        db $0A,$50,$0A,$50,$6B,$D6,$7D,$BE,$6C,$36,$65,$A6,$07,$E0,$03,$C0
        db $00,$00,$3C,$3C,$3C,$3C,$08,$12,$1F,$FA,$78,$7E,$C7,$AA,$EC,$BA
        db $EC,$BA,$C7,$AA,$78,$7E,$1F,$FA,$08,$12,$3C,$3C,$3C,$3C,$00,$00
; @end
; Perseguidor
; @sprite4 ecar
;| ....XXXXXXXX....
;| ...X.X.XX.X.X...
;| .XXX........XXX.
;| .XXX.XXXXXX.XXX.
;| .XXX.X....X.XXX.
;| ...X.X....X.X...
;| ...X.XXXXXX.X...
;| ...X........X...
;| ...X.XXXXXX.X...
;| ...X.X.XX.X.X...
;| .XXX.XXXXXX.XXX.
;| .XXX........XXX.
;| .XXX.X.XX.X.XXX.
;| ...X........X...
;| ....XXXXXXXX....
;| ................
ecar:   db $0F,$F0,$15,$A8,$70,$0E,$77,$EE,$74,$2E,$14,$28,$17,$E8,$10,$08
        db $17,$E8,$15,$A8,$77,$EE,$70,$0E,$75,$AE,$10,$08,$0F,$F0,$00,$00
        db $00,$00,$1C,$1C,$1C,$1C,$3F,$FE,$40,$01,$57,$7B,$45,$49,$57,$4B
        db $57,$4B,$45,$49,$57,$7B,$40,$01,$3F,$FE,$1C,$1C,$1C,$1C,$00,$00
        db $00,$00,$0F,$F0,$10,$08,$75,$AE,$70,$0E,$77,$EE,$15,$A8,$17,$E8
        db $10,$08,$17,$E8,$14,$28,$74,$2E,$77,$EE,$70,$0E,$15,$A8,$0F,$F0
        db $00,$00,$38,$38,$38,$38,$7F,$FC,$80,$02,$DE,$EA,$92,$A2,$D2,$EA
        db $D2,$EA,$92,$A2,$DE,$EA,$80,$02,$7F,$FC,$38,$38,$38,$38,$00,$00
; @end
; @sprite smokegfx
;| ................
;| .....XX...XX....
;| ...XX..X.X..XX..
;| ..X.X.X.X.X.X.X.
;| .X.X.X.X.X.X.X..
;| X.X.X.X.X.X.X.X.
;| .X.X.X.X.X.X.X.X
;| X.X.X.X.X.X.X.X.
;| .X.X.X.X.X.X.X.X
;| X.X.X.X.X.X.X.X.
;| .X.X.X.X.X.X.X..
;| ..X.X.X.X.X.X.X.
;| ...XX.X.X.X.XX..
;| .....XX...XX....
;| ................
;| ................
smokegfx:db $00,$00,$06,$30,$19,$4C,$2A,$AA,$55,$54,$AA,$AA,$55,$55,$AA,$AA
        db $55,$55,$AA,$AA,$55,$54,$2A,$AA,$1A,$AC,$06,$30,$00,$00,$00,$00
; @end
; @sprite explgfx
;| X......X......X.
;| .X....XXX....X..
;| ..X..X.X.X..X...
;| ...XXX...XXX....
;| ..XX..X.X..XX...
;| .X..XX.X.XX..X..
;| XXX.X.XXX.X.XXX.
;| .X.X.XX.XX.X.X..
;| ..X.X.XXX.X.X..X
;| .X..XX.X.XX..XX.
;| ..XX..X.X..XX...
;| ...XXX...XXX....
;| ..X..X.X.X..X...
;| .X....XXX....X..
;| X......X......X.
;| ................
explgfx:db $81,$02,$43,$84,$25,$48,$1C,$70,$32,$98,$4D,$64,$EB,$AE,$56,$D4
        db $2B,$A9,$4D,$66,$32,$98,$1C,$70,$25,$48,$43,$84,$81,$02,$00,$00
; @end
; Celdas del barrio: cuatro caracteres (arriba izq., arriba der.,
; abajo izq., abajo der.)
; @tile flagt
;| ................
;| ...XX...........
;| ...XXXXX........
;| ...XX.XXXXX.....
;| ...XX..XXXXXXX..
;| ...XX.XXXXXXXXXX
;| ...XXXXXXXXXX...
;| ...XXXXXXX......
;| ...XXXX.........
;| ...XX...........
;| ...XX...........
;| ...XX...........
;| ...XX...........
;| ...XX...........
;| ..XXXX..........
;| .XXXXXX.........
flagt:  db $00,$18,$1F,$1B,$19,$1B,$1F,$1F,$00,$00,$00,$E0,$FC,$FF,$F8,$C0
        db $1E,$18,$18,$18,$18,$18,$3C,$7E,$00,$00,$00,$00,$00,$00,$00,$00
; @end
; @tile dflagt
;| ................
;| ..XXXXXXXXXXXXXX
;| ..XXX..XX..XX..X
;| ..XXX..XX..XX..X
;| ..X..XX..XX..XXX
;| ..X..XX..XX..XXX
;| ..XXX..XX..XX..X
;| ..XXX..XX..XX..X
;| ..X..XX..XX..XXX
;| ..X..XX..XX..XXX
;| ..XXXXXXXXXXXXXX
;| ..X.............
;| ..X.............
;| ..X.............
;| .XXX............
;| XXXXX...........
dflagt: db $00,$3F,$39,$39,$26,$26,$39,$39,$00,$FF,$99,$99,$67,$67,$99,$99
        db $26,$26,$3F,$20,$20,$20,$70,$F8,$67,$67,$FF,$00,$00,$00,$00,$00
; @end
; @tile rockt
;| ................
;| ......XXX.......
;| ...XXXXXXXX.....
;| ..XXX.XXXXXXX...
;| ..XX.XXXXXXXXX..
;| .XX.XXXXXXX.XXX.
;| .XXXXXXXXX.XXXX.
;| XXXXXXXXXX.XXXXX
;| XXXXX.XXXXXXXXXX
;| XXXX.XXXXXXX.XXX
;| XXXXXXXXXXXX.XXX
;| .XXXXXXXXXXXXXX.
;| ..XXXXXXXXXXXX..
;| ....XXXXXXXX....
;| ................
;| ................
rockt:  db $00,$03,$1F,$3B,$37,$6F,$7F,$FF,$00,$80,$E0,$F8,$FC,$EE,$DE,$DF
        db $FB,$F7,$FF,$7F,$3F,$0F,$00,$00,$FF,$F7,$F7,$FE,$FC,$F0,$00,$00
; @end
; @tile gast
;| ................
;| ...XXXXXXXX.....
;| ...X......X.....
;| ...X.XXXX.X.XX..
;| ...X.X..X.X..X..
;| ...X.XXXX.X..X..
;| ...X......X..X..
;| ...XXXXXXXX..X..
;| ...XXXXXXXXX.X..
;| ...XX.XX.XX.XX..
;| ...XXXX.XXXX....
;| ...XX.XX.XX.....
;| ...XXXXXXXX.....
;| ..XXXXXXXXXX....
;| ..XXXXXXXXXX....
;| ................
gast:   db $00,$1F,$10,$17,$14,$17,$10,$1F,$00,$E0,$20,$AC,$A4,$A4,$24,$E4
        db $1F,$1B,$1E,$1B,$1F,$3F,$3F,$00,$F4,$6C,$F0,$60,$E0,$F0,$F0,$00
; @end
; Arbusto de las manzanas (el bordillo se pone al preparar los dibujos)
; @tile busht
;| ................
;| .....XXXXXX.....
;| ...XX......XX...
;| ..X..........X..
;| .X....XX......X.
;| .X...X........X.
;| X..............X
;| X..............X
;| X.............XX
;| X............X.X
;| .X..........X.X.
;| .X.......X.X.XX.
;| ..X.X.X.X.X.XX..
;| ...XX.X.X.XXX...
;| .....XXXXXX.....
;| ................
busht:  db $00,$07,$18,$20,$43,$44,$80,$80,$00,$E0,$18,$04,$02,$02,$01,$01
        db $80,$80,$40,$40,$2A,$1A,$07,$00,$03,$05,$0A,$56,$AC,$B8,$E0,$00
; @end
; @char flagicon
;| .XX.....
;| .XXXX...
;| .XXXXXX.
;| .XXXX...
;| .XX.....
;| .X......
;| .X......
;| XXX.....
flagicon:db $60,$78,$7E,$78,$60,$40,$40,$E0
; @end
; @char caricon
;| ...XX...
;| .X.XX.X.
;| .XXXXXX.
;| .X.XX.X.
;| ...XX...
;| .X.XX.X.
;| .XXXXXX.
;| .X....X.
caricon:db $18,$5A,$7E,$5A,$18,$5A,$7E,$42
; @end
blank8: db 0,0,0,0,0,0,0,0

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:  dw 0
lastf:  db 0
tick:   db 0
keys:   db 0
score:  dw 0
nextx:  dw 0
lives:  db 0
round:  db 0
nen:    db 0
espd:   db 0
erand:  db 0
nrock:  db 0
fuel:   db 0
fuelc:  db 0
flagsl: db 0
fcount: db 0
dbl:    db 0
bonus:  db 0
frate:  db 0
roadp:  db ROADA
wallat: db WALLA
smokei: db 7
px:     db 0
py:     db 0
pdir:   db 0
pacc:   db 0
pdead:  db 0
wish:   db 0
wtime:  db 0
smkwait: db 0
camx:   db 0
camy:   db 0
clipw:  db 32
sattr:  db 0
sprp:   dw 0
nspr:   db 0
sptg:   db 0
cmrow:  dw 0
rrow:   db 0
tmpa:   dw 0
gtmp:   db 0,0,0,0
wq:     db 0
wvh:    db 0
wsrc:   dw 0
wtmp:   db 0,0,0,0,0,0,0,0
cnt:    db 0
flch:   db 0
flagp:  dw 0
ptype:  db 0
pmin:   db 0
tpx:    db 0
tpy:    db 0
nopt:   db 0
doff:   db 0
opts:   db 0,0,0,0
bestd:  db 0
bestdir: db 0
flags:  ds NFLAGS*2

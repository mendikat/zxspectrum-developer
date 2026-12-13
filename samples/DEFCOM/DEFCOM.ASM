; =====================================================================
;  DEFCOM ONE - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde DEFCOM.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara el generador de numeros al azar y las tablas
;    49155  juega una partida completa; devuelve en BC los puntos / 5
;    49158  record / 5 (2 bytes, lo escribe BASIC antes de jugar)
;    49160  dibuja la ciudad, la base, el misil y la nave de la
;           presentacion
;    49163  dibuja el motivo de la portada (figuras del juego)
;
;  Caen misiles sobre seis ciudades y tres bases. Con el punto de mira
;  se elige donde estalla cada antimisil, y el disparo (0, SYMBOL SHIFT
;  o el del joystick: Control en el emulador) lo lanza desde la base mas
;  cercana que tenga antimisiles. La explosion destruye los
;  misiles que entran en ella. Cada base tiene 20 antimisiles por nivel
;  y la del centro los lanza mas deprisa. Al acabar el nivel cada
;  antimisil que sobra da 5 puntos y cada ciudad en pie 100, por el
;  multiplicador (x1 en los niveles 1-2, x2 en 3-4... hasta x6).
;  Desde el nivel 2 cruzan naves; desde el 5 lanzan misiles, cada vez
;  mas (1 a 3 por pasada); desde el 7 algunos misiles se dividen. Cada
;  nivel empieza con una sirena y es un poco mas dificil. Cada
;  nivel tiene sus colores. Cada 5000 puntos se gana una ciudad, que se
;  repone al acabar un nivel.
;  La partida termina cuando no queda ninguna ciudad.
;
;  Pantalla en celdas: fila 0 marcador, filas 1-19 cielo, filas 20-21
;  ciudades y bases, fila 22 suelo con los antimisiles de cada base,
;  fila 23 nivel y multiplicador. El juego avanza a 50 pasos por
;  segundo. Las estelas (Bresenham) y las explosiones (circulos llenos)
;  se dibujan con OR y se borran poniendo los pixeles a 0. El punto de
;  mira y la nave van con O exclusivo y estan siempre dibujados: solo
;  se mueven cuando cambian de sitio, y cualquier dibujo en sus lineas
;  los quita y los vuelve a poner en esa fila, asi que no parpadean.
;  Los misiles caen hasta dentro de las ciudades y las bases, y las
;  explosiones las tapan: al borrarse, se repone lo que habia debajo (la
;  ciudad, la base o sus ruinas).
; =====================================================================

MIS     EQU $F000       ; misiles: NMIS x 16 bytes (0-9 enemigos, 10-15 tuyos)
NEM     EQU 10
NMIS    EQU 16
EXPL    EQU $F100       ; explosiones: NEXP x 8 bytes
NEXP    EQU 12
HLIST   EQU $F160       ; explosiones con radio: x, y, radio (nact de ellas)
TABS    EQU $FE00       ; mascaras: +0 un bit, +8 izquierda, +16 derecha
ROWT    EQU $FC00       ; direccion de cada linea: $FC00 byte bajo, $FD00 alto
GMAP    EQU $FB00       ; por cada linea: 1 punto de mira, 2 nave
CROSSP  EQU $F200       ; punto de mira desplazado 0-7 pixeles: 8 x 7 filas x 3
SHIPP   EQU $F300       ; la nave igual: 8 x 8 filas x 3
SKYTOP  EQU 8           ; primera linea del cielo
TILEY   EQU 160         ; primera linea de las ciudades y las bases
SKYBOT  EQU 176         ; primera linea del suelo: ahi se corta el dibujo
GROUNDY EQU 159         ; de donde salen tus antimisiles
IMPY    EQU 168         ; donde caen los misiles: dentro de la ciudad
NAMMO   EQU 20          ; antimisiles por base
ERASEN  EQU 48          ; pixeles de estela que se borran en cada paso

; Misil (IX): +0 tipo (0 libre, 1 enemigo, 2 tuyo, 3 borrando la
; estela), +1 x y +2 y de salida, +3 x y +4 y de la cabeza, +5 x y +6 y
; del destino, +7 |dx|, +8 |dy|, +9 paso en x (1 o -1), +10 paso en y,
; +11 error de Bresenham, +12 pasos dados, +13 pasos en total,
; +14 enemigo: altura a la que se divide (0 no) / borrando: pixeles
; que quedan, +15 enemigo: objetivo (0-8) / tuyo: pasos por cuadro
; Explosion: +0 activa, +1 x, +2 y, +3 fase, +4 radio dibujado,
; +5 cuadros hasta la siguiente fase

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
        db 104,2,2,8,$42
        db $08,$00,$06,$00,$01,$00,$00,$80,$00,$60,$00,$10,$00,$08,$00,$06
        db 104,8,2,7,$43
        db $07,$E0,$1A,$58,$7F,$FE,$ED,$B7,$7F,$FE,$1C,$38,$08,$10
        db 104,12,2,8,$42
        db $00,$02,$00,$04,$00,$08,$00,$10,$00,$20,$00,$40,$00,$80,$01,$00
        db 104,21,2,8,$42
        db $20,$00,$18,$00,$06,$00,$01,$80,$00,$60,$00,$18,$00,$06,$00,$01
        db 104,27,2,8,$47
        db $07,$00,$1F,$C0,$30,$60,$60,$30,$47,$10,$CF,$98,$CF,$98,$CF,$98
        db 104,29,3,8,$42
        db $00,$00,$20,$00,$00,$C0,$00,$01,$00,$00,$06,$00,$00,$08,$00,$00
        db $30,$00,$00,$40,$00,$01,$80,$00
        db 112,3,4,8,$42
        db $01,$00,$00,$00,$00,$C0,$00,$00,$00,$20,$00,$00,$00,$10,$00,$00
        db $00,$0C,$00,$00,$00,$02,$00,$00,$00,$01,$08,$00,$00,$00,$FF,$00
        db 112,11,2,8,$42
        db $00,$02,$00,$04,$00,$08,$00,$10,$00,$20,$00,$40,$00,$80,$01,$00
        db 112,17,2,7,$46
        db $01,$00,$01,$00,$00,$00,$0D,$60,$00,$00,$01,$00,$01,$00
        db 112,23,3,8,$42
        db $C0,$00,$00,$30,$00,$00,$0C,$00,$80,$03,$07,$F0,$00,$CF,$F8,$00
        db $3F,$F8,$00,$0F,$F8,$00,$0F,$F8
        db 112,27,2,5,$47
        db $47,$10,$60,$30,$30,$60,$1F,$C0,$07,$00
        db 112,29,1,5,$42
        db $02,$0C,$10,$60,$80
        db 120,5,2,7,$42
        db $FF,$80,$FF,$80,$FF,$80,$FF,$80,$FF,$80,$7F,$00,$08,$00
        db 120,11,1,3,$42
        db $02,$04,$08
        db 120,24,2,3,$42
        db $0F,$F8,$07,$F0,$00,$80
        db 130,1,2,6,$46
        db $01,$80,$01,$80,$03,$C0,$02,$40,$07,$E0,$0C,$30
        db 131,4,2,5,$45
        db $02,$00,$07,$08,$05,$1C,$37,$14,$35,$5C
        db 132,7,1,4,$45
        db $10,$10,$38,$28
        db 131,10,2,5,$45
        db $02,$00,$07,$08,$05,$1C,$37,$14,$35,$5C
        db 130,15,2,6,$46
        db $01,$80,$01,$80,$03,$C0,$02,$40,$07,$E0,$0C,$30
        db 132,19,1,4,$45
        db $10,$10,$38,$28
        db 131,22,2,5,$45
        db $02,$00,$07,$08,$05,$1C,$37,$14,$35,$5C
        db 132,25,1,4,$45
        db $10,$10,$38,$28
        db 130,29,2,6,$46
        db $01,$80,$01,$80,$03,$C0,$02,$40,$07,$E0,$0C,$30
        db 136,1,2,8,$46
        db $1F,$F8,$3F,$FC,$36,$6C,$7F,$FE,$7F,$FE,$FF,$FF,$FF,$FF,$FF,$FF
        db 136,4,2,8,$45
        db $7F,$56,$5B,$FE,$7F,$56,$ED,$FF,$BF,$B5,$F7,$FF,$DE,$DD,$FF,$FF
        db 136,7,1,8,$45
        db $7C,$55,$FF,$AB,$FF,$DB,$FF,$FF
        db 136,10,2,8,$45
        db $7F,$56,$5B,$FE,$7F,$56,$ED,$FF,$BF,$B5,$F7,$FF,$DE,$DD,$FF,$FF
        db 136,15,2,8,$46
        db $1F,$F8,$3F,$FC,$36,$6C,$7F,$FE,$7F,$FE,$FF,$FF,$FF,$FF,$FF,$FF
        db 136,19,1,8,$45
        db $7C,$55,$FF,$AB,$FF,$DB,$FF,$FF
        db 136,22,2,8,$45
        db $7F,$56,$5B,$FE,$7F,$56,$ED,$FF,$BF,$B5,$F7,$FF,$DE,$DD,$FF,$FF
        db 136,25,1,8,$45
        db $7C,$55,$FF,$AB,$FF,$DB,$FF,$FF
        db 136,29,2,8,$46
        db $1F,$F8,$3F,$FC,$36,$6C,$7F,$FE,$7F,$FE,$FF,$FF,$FF,$FF,$FF,$FF
        db 144,0,32,4,$46
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db 255
; ---- TITLEART END

; ---------------------------------------------------------------------
;  Utilidades
; ---------------------------------------------------------------------
setup:  ld a,r
        ld l,a
        ld h,$5B
        ld (rseed),hl
; tablas de mascaras de bits en TABS
mktabs: ld hl,TABS
        ld a,$80
mt1:    ld (hl),a               ; 80 40 20 10 08 04 02 01
        inc l
        rrca
        jr nc,mt1
        ld a,$FF
mt2:    ld (hl),a               ; FF 7F 3F 1F 0F 07 03 01
        inc l
        srl a
        jr nz,mt2
        ld a,$80
mt3:    ld (hl),a               ; 80 C0 E0 F0 F8 FC FE FF
        inc l
        sra a
        jr nc,mt3
        ld b,0                  ; direcciones de las 192 lineas
mt4:    ld a,b
        and 7
        or $40
        ld d,a
        ld a,b
        rra
        rra
        rra
        and $18
        or d
        ld d,a
        ld a,b
        and $38
        add a,a
        add a,a
        ld h,ROWT/256
        ld l,b
        ld (hl),a
        inc h
        ld (hl),d
        inc b
        ld a,b
        cp 192
        jr nz,mt4
        ld hl,crossg
        ld de,CROSSP
        ld a,7
        jp preshift

; HL = dibujo de 2 bytes de ancho, DE = destino, A = filas: lo guarda
; desplazado 0 a 7 pixeles, en filas de 3 bytes
preshift: ld (psrows),a
        ld (pssrc),hl
        xor a
        ld (psh),a
psa:    ld hl,(pssrc)
        ld a,(psrows)
        ld b,a
psb:    push bc
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        push hl
        ld l,0
        ld a,(psh)
        or a
        jr z,psd
psc:    srl b
        rr c
        rr l
        dec a
        jr nz,psc
psd:    ld a,b
        ld (de),a
        inc de
        ld a,c
        ld (de),a
        inc de
        ld a,l
        ld (de),a
        inc de
        pop hl
        pop bc
        djnz psb
        ld hl,psh
        inc (hl)
        ld a,(hl)
        cp 8
        jr nz,psa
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

; B = n -> A = 0..n-1 al azar
rndn:   push bc
        push de
        push hl
        call rnd
        ld e,b
        ld d,0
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

addhla: add a,l
        ld l,a
        ret nc
        inc h
        ret

jphl:   jp (hl)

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

; B = y, C = x en pixeles -> HL = byte, A = mascara del bit
pixad:  ld l,b
        ld h,ROWT/256
        ld a,c
        rra
        rra
        rra
        and $1F
        or (hl)
        inc h
        ld h,(hl)
        ld l,a
        ld a,c
        and 7
        ld e,a
        ld d,TABS/256
        ld a,(de)
        ret
plotset: call gon
        call pixad
        or (hl)
        ld (hl),a
        jp goff
plotres: ld a,b
        cp TILEY
        call nc,gdot
        call gon
        call pixad
        cpl
        and (hl)
        ld (hl),a
        jp goff

; El punto de mira y la nave estan siempre dibujados (O exclusivo).
; Antes de tocar una linea en la que estan se quita su fila y despues
; se vuelve a poner: asi no se estropean y no parpadean.
; B = y: quita las filas que hay en esa linea
gon:    ld h,GMAP/256
        ld l,b
        ld a,(hl)
        ld (gflag),a
        or a
        ret z
        rra
        jr nc,gn1
        ld a,b
        ld hl,crobj+1
        sub (hl)
        ld hl,crobj
        call xorrow
gn1:    ld a,(gflag)
        and 2
        ret z
        ld a,b
        ld hl,shobj+1
        sub (hl)
        ld hl,shobj
        jp xorrow
; B = y: vuelve a poner lo que quito gon
goff:   ld a,(gflag)
        or a
        ret z
        rra
        jr nc,gf1
        ld a,b
        ld hl,crobj+1
        sub (hl)
        ld hl,crobj
        call xorrow
gf1:    ld a,(gflag)
        bit 1,a
        ret z
        ld a,b
        ld hl,shobj+1
        sub (hl)
        ld hl,shobj
        jp xorrow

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

; HL = puntos / 5: los puntos con 6 cifras en B, C
pscore: ld a,l
        and 1
        push af
        srl h
        rr l
        call pnum5
        pop af
        ld a,'0'
        jr z,ps1
        ld a,'5'
ps1:    jp printat

; B = fila, C = columna, E = celdas, A = atributo
fillattr: push af
        call attraddr
        pop af
fa1:    ld (hl),a
        inc hl
        dec e
        jr nz,fa1
        ret

; B = fila, C = filas: borra sus pixeles
clrrows: push bc
        ld c,0
        call scraddr
        ld b,8
cr1:    push bc
        push hl
        ld d,h
        ld e,l
        inc de
        ld (hl),0
        ld bc,31
        ldir
        pop hl
        pop bc
        inc h
        djnz cr1
        pop bc
        inc b
        dec c
        jr nz,clrrows
        ret

; HL = 8 bytes: dibujo de una celda en B, C con el atributo A;
; HL avanza 8 bytes
putglyph: push af
        push bc
        ex de,hl
        call scraddr
        ld b,8
pg1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pg1
        pop bc
        push bc
        call attraddr
        pop bc
        pop af
        ld (hl),a
        ex de,hl
        ret
; HL = dibujo de 16x16 (cuatro celdas), B, C arriba a la izquierda
puttile: call putglyph
        inc c
        call putglyph
        inc b
        dec c
        call putglyph
        inc c
        call putglyph
        dec b
        dec c
        ret

; Atributo A en el rectangulo de celdas B-D (filas) por C-E (columnas),
; recortado a las filas 1-21 (el cielo, las ciudades y las bases)
boxattr: ld (battr),a
        ld a,d
        cp 22
        jr c,ba0
        ld d,21
ba0:    ld a,e
        cp 32
        jr c,ba1
        ld e,31
ba1:    ld a,b
        or a
        jr nz,ba2
        inc b
ba2:    ld a,d
        cp b
        ret c
ba3:    push bc
        push de
        call attraddr
        ld a,e
        sub c
        inc a
        ld e,a
        ld a,(battr)
ba4:    ld (hl),a
        inc hl
        dec e
        jr nz,ba4
        pop de
        pop bc
        inc b
        ld a,d
        cp b
        jr nc,ba3
        ret

; ---------------------------------------------------------------------
;  Tramos horizontales y circulos (explosiones)
; ---------------------------------------------------------------------
; B = y, C = x1, E = x2 (x1 <= x2) -> HL = primer byte, A = mascara
; izquierda, D = mascara derecha, B = bytes que hay despues del primero
spanset: ld h,TABS/256
        ld a,e
        and 7
        add a,16
        ld l,a
        ld d,(hl)
        ld a,c
        and 7
        add a,8
        ld l,a
        ld a,(hl)
        ld (sptmp),a
        ld a,e
        rra
        rra
        rra
        and $1F
        ld e,a
        ld a,c
        rra
        rra
        rra
        and $1F
        ld c,a
        ld a,e
        sub c
        ld e,a
        ld l,b
        ld h,ROWT/256
        ld a,(hl)
        or c
        inc h
        ld h,(hl)
        ld l,a
        ld b,e
        ld a,(sptmp)
        ret

spanor: call gon
        push bc
        call spanor0
        pop bc
        jp goff
spanor0: call spanset
        inc b
        dec b
        jr nz,so1
        and d
        or (hl)
        ld (hl),a
        ret
so1:    or (hl)
        ld (hl),a
        inc l
        dec b
        jr z,so3
so2:    ld (hl),$FF
        inc l
        djnz so2
so3:    ld a,d
        or (hl)
        ld (hl),a
        ret

spanres: ld a,b
        cp TILEY
        call nc,gdirt
        call gon
        push bc
        call spanres0
        pop bc
        jp goff
spanres0: call spanset
        inc b
        dec b
        jr nz,sr1
        and d
        cpl
        and (hl)
        ld (hl),a
        ret
sr1:    cpl
        and (hl)
        ld (hl),a
        inc l
        dec b
        jr z,sr3
sr2:    ld (hl),0
        inc l
        djnz sr2
sr3:    ld a,d
        cpl
        and (hl)
        ld (hl),a
        ret

; A = radio, E = distancia vertical -> A = medio ancho de esa fila
hwlook: add a,a
        add a,a
        add a,a
        add a,a
        add a,e
        ld hl,hwtab
        call addhla
        ld a,(hl)
        ret

; prepara el recorrido de las filas del circulo de radio (drad)
discinit: ld a,(drad)
        ld b,a
        neg
        ld (ddy),a
        ld a,b
        add a,a
        inc a
        ld (dcnt),a
        ret

; fila del circulo: carry si cae fuera del cielo; si no B = y,
; E = distancia al centro
drow:   ld a,(ddy)
        ld e,a
        ld a,(dcy)
        add a,e
        cp SKYTOP
        ret c
        cp SKYBOT
        ccf
        ret c
        ld b,a
        ld a,e
        bit 7,a
        jr z,dw1
        neg
dw1:    ld e,a
        or a
        ret

; circulo lleno de radio (drad) en (dcx), (dcy), solo en las lineas
; (dylo) a (dyhi): dos filas a la vez, a la misma distancia del centro
drawdisc: ld a,(drad)
        add a,a
        add a,a
        add a,a
        add a,a
        ld hl,hwtab
        call addhla
        ld (hwp),hl
        xor a
        ld (ddy),a
dd1:    ld hl,(hwp)
        ld a,(ddy)
        call addhla
        ld d,(hl)
        ld a,(dcx)
        add a,d
        ld (dx2),a
        ld a,(dcx)
        sub d
        ld (dx1),a
        ld a,(dcy)              ; arriba
        ld hl,ddy
        sub (hl)
        jr c,dd2
        call ddrow
dd2:    ld a,(ddy)
        or a
        jr z,dd3
        ld a,(dcy)              ; abajo
        ld hl,ddy
        add a,(hl)
        call ddrow
dd3:    ld a,(ddy)
        inc a
        ld (ddy),a
        ld hl,drad
        cp (hl)
        jr c,dd1
        jr z,dd1
        ret
; A = y de una fila del circulo
ddrow:  ld hl,dylo
        cp (hl)
        ret c
        inc hl
        cp (hl)
        jr z,dr2
        ret nc
dr2:    ld b,a
        ld a,(dx1)
        ld c,a
        ld a,(dx2)
        ld e,a
        jp spanor

; encoge el circulo de radio (drad) a (nrad): borra solo el anillo
shrinkdisc: call discinit
sd1:    call drow
        jr c,sd4
        ld a,(nrad)
        or a
        jr z,sd2
        cp e
        jr c,sd2
        call hwlook
        ld (dwn),a
        ld a,(drad)
        call hwlook
        ld d,a
        ld a,(dwn)
        cp d
        jr nc,sd4
        push bc
        push de
        ld a,(dcx)              ; izquierda: x-wo .. x-wn-1
        sub d
        ld c,a
        ld a,(dcx)
        ld hl,dwn
        sub (hl)
        dec a
        ld e,a
        call spanres
        pop de
        pop bc
        ld a,(dcx)              ; derecha: x+wn+1 .. x+wo
        ld hl,dwn
        add a,(hl)
        inc a
        ld c,a
        ld a,(dcx)
        add a,d
        ld e,a
        call spanres
        jr sd4
sd2:    ld a,(drad)
        call hwlook
        ld d,a
        ld a,(dcx)
        sub d
        ld c,a
        ld a,(dcx)
        add a,d
        ld e,a
        call spanres
sd4:    ld hl,ddy
        inc (hl)
        ld hl,dcnt
        dec (hl)
        jr nz,sd1
        ret

; ---------------------------------------------------------------------
;  Sprites con O exclusivo (2 bytes de ancho)
; ---------------------------------------------------------------------
; DE = dibujo ya desplazado (preshift), B = y, C = x, A = filas;
; recorta por la derecha
xspr:   ld (xrows),a
        ld l,a
        add a,a
        add a,l
        ld l,a
        ld h,0                  ; HL = bytes de cada desplazamiento
        ld a,c
        and 7
        ex de,hl
        jr z,xs0b
xsm:    add hl,de
        dec a
        jr nz,xsm
xs0b:   ex de,hl
        ld a,c
        rra
        rra
        rra
        and $1F
        ld c,a
        ld a,32
        sub c
        cp 3
        jr c,xs0
        ld a,3
xs0:    ld (xnb),a
xs1:    push bc
        ld l,b
        ld h,ROWT/256
        ld a,(hl)
        or c
        inc h
        ld h,(hl)
        ld l,a
        ld a,(xnb)
        ld b,a
        ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        dec b
        jr z,xs4a
        inc l
        ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        dec b
        jr z,xs4b
        inc l
        ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        jr xs5
xs4a:   inc de
xs4b:   inc de
xs5:    pop bc
        inc b
        ld hl,xrows
        dec (hl)
        jr nz,xs1
        ret

; Objeto con O exclusivo (punto de mira, nave): +0 dibujado, +1 y de
; arriba, +2 filas, +3 columna, +4 bytes que caben, +5/+6 dibujo con
; su desplazamiento
; HL = objeto, A = fila: la pone o la quita
xorrow: push bc
        push de
        push hl
        ld c,a
        inc hl
        add a,(hl)
        ld b,a
        inc hl
        inc hl
        ld a,(hl)
        ld (xrcol),a
        inc hl
        ld a,(hl)
        ld (xrnb),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,c
        add a,a
        add a,c
        add a,e
        ld e,a
        jr nc,xr1
        inc d
xr1:    ld l,b
        ld h,ROWT/256
        ld a,(xrcol)
        or (hl)
        inc h
        ld h,(hl)
        ld l,a
        ld a,(xrnb)
        ld b,a
xr2:    ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        inc l
        djnz xr2
        pop hl
        pop de
        pop bc
        ret

; HL = objeto: todas sus filas (si esta dibujado)
drawobj: ld a,(hl)
        or a
        ret z
        push hl
        inc hl
        inc hl
        ld b,(hl)
        pop hl
        xor a
do1:    push af
        push bc
        call xorrow
        pop bc
        pop af
        inc a
        djnz do1
        ret

; HL = objeto, C = bit: lo marca (gset) o lo quita (gclr) en GMAP
gclr:   ld a,c
        cpl
        ld c,a
        push hl
        inc hl
        ld e,(hl)
        inc hl
        ld b,(hl)
        ld h,GMAP/256
        ld l,e
gma:    ld a,(hl)
        and c
        ld (hl),a
        inc l
        djnz gma
        pop hl
        ret
gset:   push hl
        inc hl
        ld e,(hl)
        inc hl
        ld b,(hl)
        ld h,GMAP/256
        ld l,e
gmb:    ld a,(hl)
        or c
        ld (hl),a
        inc l
        djnz gmb
        pop hl
        ret

; HL = objeto, B = y, C = x arriba a la izquierda, DE = dibujos (preshift)
setobj: ld (hl),1
        inc hl
        ld (hl),b
        inc hl
        ld a,(hl)
        inc hl
        push hl
        ld l,a
        add a,a
        add a,l
        ld l,a
        ld h,0
        ld a,c
        and 7
        ex de,hl
        jr z,sb0
sbm:    add hl,de
        dec a
        jr nz,sbm
sb0:    ex de,hl
        pop hl
        ld a,c
        rra
        rra
        rra
        and $1F
        ld (hl),a
        inc hl
        ld b,a
        ld a,32
        sub b
        cp 3
        jr c,sb1
        ld a,3
sb1:    ld (hl),a
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        ret

; A = atributo para las celdas de la nave dibujada
shipbox: push af
        ld a,(fdy)
        rra
        rra
        rra
        and $1F
        ld b,a
        ld a,(fdy)
        add a,7
        rra
        rra
        rra
        and $1F
        ld d,a
        ld a,(fdx)
        rra
        rra
        rra
        and $1F
        ld c,a
        ld a,(fdx)
        add a,15
        rra
        rra
        rra
        and $1F
        ld e,a
        pop af
        jp boxattr

; quita el punto de mira y la nave
fstart: ld hl,crobj
        ld a,(hl)
        or a
        jr z,fs0
        call drawobj
        ld hl,crobj
        ld c,1
        call gclr
fs0:    ld hl,shobj
        ld a,(hl)
        or a
        jr z,fs1
        call drawobj
        ld hl,shobj
        ld c,2
        call gclr
        ld a,(skyattr)
        call shipbox
fs1:    xor a
        ld (crobj),a
        ld (shobj),a
        ret

; los pasa a su sitio nuevo si se han movido (de una vez, sin que se note)
fmove:  ld a,(cy)
        sub 3
        ld b,a
        ld a,(cx)
        sub 3
        ld c,a
        ld a,(crobj)
        or a
        jr z,fv1
        ld a,(crobj+1)
        cp b
        jr nz,fv0
        ld a,(crx)
        cp c
        jr z,fv2
fv0:    push bc
        ld hl,crobj
        call drawobj
        ld hl,crobj
        ld c,1
        call gclr
        pop bc
fv1:    ld a,c
        ld (crx),a
        ld hl,crobj
        ld de,CROSSP
        call setobj
        ld hl,crobj
        ld c,1
        call gset
        call drawobj
fv2:    ld a,(flyon)
        or a
        jr nz,fv3
        ld a,(shobj)            ; sin nave: se quita si estaba
        or a
        ret z
        ld hl,shobj
        call drawobj
        ld hl,shobj
        ld c,2
        call gclr
        ld a,(skyattr)
        call shipbox
        xor a
        ld (shobj),a
        ret
fv3:    ld a,(shobj)
        or a
        jr z,fv4
        ld a,(flyx)
        ld hl,fdx
        cp (hl)
        jr nz,fv3a
        ld a,(flyy)
        ld hl,fdy
        cp (hl)
        ret z
fv3a:   ld hl,shobj
        call drawobj
        ld hl,shobj
        ld c,2
        call gclr
        ld a,(skyattr)
        call shipbox
fv4:    ld a,(flyy)
        ld b,a
        ld (fdy),a
        ld a,(flyx)
        ld c,a
        ld (fdx),a
        ld hl,shobj
        ld de,SHIPP
        call setobj
        ld a,(shipattr)
        call shipbox
        ld hl,shobj
        ld c,2
        call gset
        jp drawobj

; ---------------------------------------------------------------------
;  Marcador
; ---------------------------------------------------------------------
drawscore: ld hl,(score)
        ld bc,0*256+7
        jp pscore
drawhi: ld hl,(hiscore)
        ld bc,0*256+25
        jp pscore

drawlevel: ld hl,txtlevel
        ld bc,23*256+1
        call prints
        ld a,(level)
        cp 100
        jr c,dl1
        ld a,99
dl1:    call print2
        ld hl,txtmult
        ld bc,23*256+21
        call prints
        ld a,(mult)
        add a,'0'
        jp printat

drawhud: ld bc,0*256+0
        ld e,32
        ld a,$47
        call fillattr
        ld bc,0*256+0
        ld e,6
        ld a,$42
        call fillattr
        ld bc,0*256+18
        ld e,6
        ld a,$42
        call fillattr
        ld bc,23*256+0
        ld e,32
        ld a,$45
        call fillattr
        ld hl,txtpts
        ld bc,0*256+0
        call prints
        ld hl,txthi
        ld bc,0*256+18
        call prints
        call drawscore
        call drawhi
        jp drawlevel

; antimisiles de cada base en la fila del suelo
drawammo: ld hl,ammo
        ld de,ammopos
        ld b,3
dm1:    push bc
        push hl
        ld a,(de)               ; columna
        ld c,a
        inc de
        push de
        ld b,22
        ld a,(hl)
        call print2
        pop de
        pop hl
        pop bc
        inc hl
        djnz dm1
        ret

; A = ciudad (0-5)
drawcity: ld e,a
        ld hl,citycol
        call addhla
        ld c,(hl)
        ld b,20
        ld a,e
        ld hl,cities
        call addhla
        ld a,(hl)
        or a
        ld hl,rubbleg
        jr z,dc1
        bit 0,e
        ld hl,cityg
        jr z,dc1
        ld hl,cityg2
dc1:    ld a,(cityattr)
        jp puttile

; A = base (0-2)
drawbase: ld e,a
        ld hl,basecol
        call addhla
        ld c,(hl)
        ld b,20
        ld a,e
        ld hl,bstate
        call addhla
        ld a,(hl)
        or a
        ld hl,basedg
        jr z,db1
        ld hl,baseg
db1:    ld a,(baseattr)
        jp puttile

; Se ha borrado algo en las lineas de las ciudades y las bases, entre
; las x C y E (gdot: solo en C): se anota para que gfix lo repare
gdot:   ld e,c
gdirt:  ld a,(gdl)
        cp c
        jr c,gd1
        ld a,c
        ld (gdl),a
gd1:    ld a,(gdr)
        cp e
        ret nc
        ld a,e
        ld (gdr),a
        ret

; repone, con OR, las ciudades y las bases en las que se ha borrado algo
gfix:   ld a,(gdr)
        or a
        ret z                   ; nada que reparar
        ld e,a
        ld a,(gdl)
        ld d,a
        ld a,255
        ld (gdl),a
        xor a
        ld (gdr),a
        ld hl,ortile

; llama a HL con cada base (A = 0-2) y ciudad (A = 3-8) que toca las x
; de D a E; C = su columna
tiles:  ld (tlcall+1),hl
        ld hl,basecol
        ld b,0
tl1:    push bc
        push de
        push hl
        ld c,(hl)
        ld a,c
        add a,a
        add a,a
        add a,a
        ld l,a                  ; de L a L + 15
        ld a,e
        cp l
        jr c,tl2
        ld a,l
        add a,15
        cp d
        jr c,tl2
        ld a,b
tlcall: call ortile
tl2:    pop hl
        pop de
        pop bc
        inc hl
        inc b
        ld a,b
        cp 9
        jr nz,tl1
        ret

; A = base (0-2) o ciudad (3-8), C = columna: la anade a lo que hay
ortile: ld e,a
        ld hl,bstate
        call addhla
        ld d,(hl)
        ld a,e
        cp 3
        jr nc,ot1
        ld hl,baseg
        ld a,d
        or a
        jr nz,ot2
        ld hl,basedg
        jr ot2
ot1:    ld hl,rubbleg
        ld a,d
        or a
        jr z,ot2
        ld hl,cityg
        bit 0,e                 ; 3, 5 y 7 son las ciudades 0, 2 y 4
        jr nz,ot2
        ld hl,cityg2
ot2:    ld b,20
        call orglyph
        inc c
        call orglyph
        inc b
        dec c
        call orglyph
        inc c
orglyph: push bc
        ex de,hl
        call scraddr
        ld b,8
og1:    ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc h
        djnz og1
        ex de,hl
        pop bc
        ret

; A = base (0-2) o ciudad (3-8), C = columna: le devuelve su color
attile: cp 3
        ld a,(baseattr)
        jr c,at1
        ld a,(cityattr)
at1:    ld b,20
        jp cityattr2

drawscene: ld b,0
ds1:    push bc
        ld a,b
        call drawcity
        pop bc
        inc b
        ld a,b
        cp 6
        jr nz,ds1
        ld b,0
ds2:    push bc
        ld a,b
        call drawbase
        pop bc
        inc b
        ld a,b
        cp 3
        jr nz,ds2
        jp drawammo

; ---------------------------------------------------------------------
;  Teclado y sonido
; ---------------------------------------------------------------------
; keys: 0 izquierda (O, 5), 1 derecha (P, 8), 2 arriba (Q, 7),
; 3 abajo (A, 6), 7 disparo (0, SYMBOL SHIFT)
; keys2: 0 CAPS+ESPACIO, 1 ENTER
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
rk4:    ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,rk5
        set 0,c
rk5:    ld a,$EF
        in a,($FE)
        rra
        jr c,rk6
        set 7,c
rk6:    rra
        rra
        jr c,rk7
        set 1,c
rk7:    rra
        jr c,rk8
        set 2,c
rk8:    rra
        jr c,rk9
        set 3,c
rk9:    ld a,$FE
        in a,($FE)
        ld b,a                  ; CAPS SHIFT en el bit 0
        ld a,$7F
        in a,($FE)
        bit 1,a                 ; SYMBOL SHIFT
        jr nz,rk12
        set 7,c
rk12:   ld a,c
        ld (keys),a
        ld c,0
        ld a,$BF
        in a,($FE)
        rra
        jr c,rk13
        set 1,c
rk13:   ld a,$7F
        in a,($FE)
        rra
        jr c,rk14
        bit 0,b
        jr nz,rk14
        set 0,c
rk14:   ld a,c
        ld (keys2),a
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

; B = golpes de ruido, C = espera entre golpes
noise:  ld a,r
        and $10
        out ($FE),a
        ld a,c
nz1:    dec a
        jr nz,nz1
        djnz noise
        xor a
        out ($FE),a
        ret

; un poco de sonido en cada paso: explosiones, lanzamientos, sin
; antimisiles
sound:  ld a,(sndx)
        or a
        jr z,so5
        dec a
        ld (sndx),a
        ld b,a
        add a,a
        add a,b
        add a,4
        ld b,a
        ld a,(sndx)
        cpl
        and 15
        add a,3
        ld c,a
        call noise
so5:    ld a,(sndf)
        or a
        jr z,so6
        dec a
        ld (sndf),a
        add a,a
        add a,a
        add a,a
        add a,12
        ld c,a
        ld b,10
        call tone
so6:    ld a,(snde)
        or a
        ret z
        dec a
        ld (snde),a
        ld bc,6*256+90
        jp tone

; A = duracion del ruido de una explosion (no acorta el que suena)
bang:   ld hl,sndx
        cp (hl)
        ret c
        ld (hl),a
        ret

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   call mktabs
        ld hl,0
        ld (score),hl
        ld hl,1000
        ld (nextc),hl
        xor a
        ld (bonusc),a
        ld (pkeys),a
        inc a
        ld (level),a
        ld hl,cities
        ld b,6
gm0:    ld (hl),1
        inc hl
        djnz gm0
gwave:  call startwave
gloop:  halt
        ld hl,frames
        inc (hl)
        call readkeys
        ld a,(keys2)
        bit 0,a
        jr nz,gquit
        bit 1,a
        call nz,pause
        call movecross
        call fmove
        call fire
        call updpm
        call updem
        call upderase
        call updfly
        call updexp
        call launch
        call sound
        call waveover
        jr nz,gloop
        call fstart             ; nivel terminado
        call bonus
        call countcities
        or a
        jr z,gover
        ld hl,level
        inc (hl)
        jr gwave
gover:  call endanim
gquit:  xor a
        out ($FE),a
gq1:    ld a,$7F                ; espera a que se suelte ESPACIO: si no,
        in a,($FE)              ; BASIC lo tomaria por BREAK
        rra
        jr nc,gq1
        ld bc,(score)
        ret

pause:  ld hl,txtpause
        ld bc,23*256+12
        call prints
pz1:    call readkeys
        ld a,(keys2)
        bit 1,a
        jr nz,pz1
pz2:    call readkeys
        ld a,(keys2)
        bit 1,a
        jr z,pz2
pz3:    call readkeys
        ld a,(keys2)
        bit 1,a
        jr nz,pz3
        ld hl,txtnopause
        ld bc,23*256+12
        jp prints

clrgmap: ld hl,GMAP
        ld de,GMAP+1
        ld bc,255
        ld (hl),0
        ldir
        ret

; A = ciudades en pie
countcities: ld hl,cities
        ld bc,6*256+0
cc1:    ld a,(hl)
        add a,c
        ld c,a
        inc hl
        djnz cc1
        ld a,c
        ret

; repone ciudades con las ganadas por puntos
newcities: ld a,(bonusc)
        or a
        ret z
        ld hl,cities
        ld b,6
nc1:    ld a,(hl)
        or a
        jr z,nc2
        inc hl
        djnz nc1
        ret                     ; todas en pie: se guardan para despues
nc2:    ld (hl),1
        ld hl,bonusc
        dec (hl)
        jr newcities

; ---------------------------------------------------------------------
;  Empieza un nivel
; ---------------------------------------------------------------------
startwave: ld a,(level)         ; colores: uno de los 6 juegos
        dec a
sw0:    cp 6
        jr c,sw1
        sub 6
        jr sw0
sw1:    ld b,a
        add a,a
        add a,a
        add a,b                 ; x5
        ld hl,schemes
        call addhla
        ld de,skyattr
        ld bc,5
        ldir
        ld a,(level)            ; multiplicador: (nivel+1)/2, hasta 6
        inc a
        srl a
        cp 7
        jr c,sw2
        ld a,6
sw2:    ld (mult),a
        ld a,(level)            ; misiles: 9 + nivel, hasta 30
        cp 21
        jr c,sw3
        ld a,21
sw3:    add a,9
        ld (wleft),a
        ld a,(level)            ; velocidad: (4 + nivel) / 16 pixeles
        cp 20
        jr c,sw4
        ld a,20
sw4:    add a,4
        ld (espeed),a
        ld a,(level)            ; a la vez: 3 + nivel / 3, hasta 8
        call div3
        add a,3
        cp 9
        jr c,sw5
        ld a,8
sw5:    ld (wmax),a
        ld a,(level)            ; espera entre salvas: 82 - 3 x nivel
        cp 19
        jr c,sw6
        ld a,19
sw6:    ld b,a
        add a,a
        add a,b
        neg
        add a,82
        ld (wdelay),a
        ld a,80
        ld (wtime),a
        ld hl,flyg
        ld a,(level)
        cp 5
        jr c,sw7
        ld hl,flyg2
sw7:    ld de,SHIPP
        ld a,8
        call preshift
        ld b,150
        call rndn
        add a,150
        ld (flywait),a
        xor a
        ld (flyon),a
        ld (eacc),a
        ld (crobj),a
        ld (shobj),a
        ld (nact),a
        ld (sndx),a
        ld (sndf),a
        ld (snde),a
        ld (hold),a
        call clrgmap
        ld hl,MIS               ; sin misiles ni explosiones
        ld de,MIS+1
        ld bc,NMIS*16+NEXP*8-1
        ld (hl),0
        ldir
        ld a,NAMMO
        ld (ammo),a
        ld (ammo+1),a
        ld (ammo+2),a
        ld a,1
        ld (bstate),a
        ld (bstate+1),a
        ld (bstate+2),a
        ld a,128
        ld (cx),a
        ld a,90
        ld (cy),a
        ld hl,$4000             ; pantalla
        ld de,$4001
        ld bc,6143
        ld (hl),0
        ldir
        ld bc,1*256+0
        ld e,0                  ; 256 celdas: filas 1-8
        ld a,(skyattr)
        call fillattr
        ld bc,9*256+0
        ld e,0                  ; filas 9-16
        ld a,(skyattr)
        call fillattr
        ld bc,17*256+0
        ld e,5*32               ; filas 17-21
        ld a,(skyattr)
        call fillattr
        ld bc,22*256+0
        ld e,32
        ld a,(groundattr)
        call fillattr
        call drawhud
        call drawscene
        ld hl,txtlevel          ; aviso del nivel
        ld bc,8*256+12
        call prints
        ld a,(level)
        cp 100
        jr c,sw8
        ld a,99
sw8:    call print2
        ld hl,txtmult
        ld bc,10*256+11
        call prints
        ld a,(mult)
        add a,'0'
        call printat
        ld hl,txtdef
        ld bc,13*256+5
        call prints
        call siren
        ld b,30
sw9:    halt
        djnz sw9
        ld bc,8*256+6
        call clrrows
        ld a,(23672)
        ld (frames),a
        ret

; A = A / 3
div3:   ld b,255
dv1:    inc b
        sub 3
        jr nc,dv1
        ld a,b
        ret

; sirena de alarma: el tono sube y baja dos veces (segundo y medio)
siren:  ld e,2
si1:    ld c,250                ; sube
si2:    ld b,6
        call tone
        ld a,c
        sub 4
        ld c,a
        cp 110
        jr nc,si2
si3:    ld b,6                  ; baja
        call tone
        ld a,c
        add a,4
        ld c,a
        cp 250
        jr c,si3
        dec e
        jr nz,si1
        ret

; ---------------------------------------------------------------------
;  Punto de mira y disparo
; ---------------------------------------------------------------------
movecross: ld a,(keys)
        and $0F
        jr nz,mc1
        ld (hold),a
        ret
mc1:    ld hl,hold
        inc (hl)
        jr nz,mc2
        dec (hl)
mc2:    ld a,(hl)               ; velocidad 1 a 4 segun lo que se pulsa
        srl a
        srl a
        inc a
        cp 5
        jr c,mc3
        ld a,4
mc3:    ld c,a
        ld a,(keys)
        ld b,a
        bit 0,b
        jr z,mc4
        ld a,(cx)
        sub c
        jr c,mc3a
        cp 13
        jr nc,mc3b
mc3a:   ld a,13
mc3b:   ld (cx),a
mc4:    bit 1,b
        jr z,mc5
        ld a,(cx)
        add a,c
        jr c,mc4a
        cp 243
        jr c,mc4b
mc4a:   ld a,242
mc4b:   ld (cx),a
mc5:    bit 2,b
        jr z,mc6
        ld a,(cy)
        sub c
        jr c,mc5a
        cp 12
        jr nc,mc5b
mc5a:   ld a,12
mc5b:   ld (cy),a
mc6:    bit 3,b
        ret z
        ld a,(cy)
        add a,c
        cp 151
        jr c,mc6a
        ld a,150
mc6a:   ld (cy),a
        ret

; teclas recien pulsadas: hay que soltar y volver a pulsar
fire:   ld a,(pkeys)
        cpl
        ld b,a
        ld a,(keys)
        ld (pkeys),a
        and b
        ld (ekeys),a
        bit 7,a
        ret z
        ld a,(cx)               ; la base mas cercana que tenga antimisiles
        ld hl,ordl
        cp 72
        jr c,fj1
        ld hl,ordr
        cp 184
        jr nc,fj1
        ld hl,ordcl
        cp 128
        jr c,fj1
        ld hl,ordcr
fj1:    ld b,3
fj2:    ld a,(hl)
        push hl
        push bc
        call firebase
        pop bc
        pop hl
        ret c
        inc hl
        djnz fj2
        ld a,2
        ld (snde),a
        ret

; A = base: lanza un antimisil al punto de mira; carry si sale
firebase: ld (fbase),a
        ld hl,ammo
        call addhla
        ld a,(hl)
        or a
        jr z,fbno
        push hl
        call freepm
        pop hl
        jr c,fbno
        dec (hl)
        ld a,(fbase)
        ld hl,basex
        call addhla
        ld c,(hl)
        ld b,GROUNDY
        ld a,(cy)
        ld d,a
        ld a,(cx)
        ld e,a
        ld a,2
        call newmis
        ld a,(fbase)
        ld b,5
        cp 1
        jr nz,fb1
        ld b,8                  ; la del centro es mas rapida
fb1:    ld (ix+15),b
        ld a,(cy)
        ld b,a
        ld a,(cx)
        ld c,a
        call markset
        call drawammo
        ld a,3
        ld (sndf),a
        scf
        ret
fbno:   or a                    ; se prueba otra base
        ret

; marca del destino: una X en B = y, C = x
markres: ld hl,plotres
        jr mark
markset: ld hl,plotset
mark:   ld (mkp),hl
        ld hl,markd
        ld e,8
mk1:    push bc
        push de
        push hl
        ld a,(hl)
        add a,c
        ld c,a
        inc hl
        ld a,(hl)
        add a,b
        ld b,a
        ld hl,(mkp)
        call jphl
        pop hl
        pop de
        pop bc
        inc hl
        inc hl
        dec e
        jr nz,mk1
        ret

; ---------------------------------------------------------------------
;  Misiles
; ---------------------------------------------------------------------
; IX = libre: IX en el primer misil enemigo libre; carry si no hay
freeem: ld ix,MIS
        ld b,NEM
        jr fm1
freepm: ld ix,MIS+NEM*16
        ld b,NMIS-NEM
fm1:    ld de,16
fm2:    ld a,(ix+0)
        or a
        ret z
        add ix,de
        djnz fm2
        scf
        ret

; IX = misil, A = tipo, B = y, C = x de salida, D = y, E = x de destino
newmis: ld (ix+0),a
        ld (ix+1),c
        ld (ix+2),b
        ld (ix+3),c
        ld (ix+4),b
        ld (ix+5),e
        ld (ix+6),d
        ld a,e
        sub c
        ld h,1
        jr nc,nm1
        neg
        ld h,$FF
nm1:    ld (ix+7),a
        ld (ix+9),h
        ld a,d
        sub b
        ld h,1
        jr nc,nm2
        neg
        ld h,$FF
nm2:    ld (ix+8),a
        ld (ix+10),h
        ld a,(ix+7)
        cp (ix+8)
        jr nc,nm3
        ld a,(ix+8)
nm3:    ld (ix+13),a
        srl a
        ld (ix+11),a
        xor a
        ld (ix+12),a
        ld (ix+14),a
        ld (ix+15),a
        jp plotset

; E pasos de Bresenham del misil IX (E >= 1) dibujando cada pixel con
; la rutina HL (plotset o plotres). Para ir deprisa copia los pasos en
; las instrucciones del bucle (codigo que se modifica a si mismo).
mrun:   ld (xcall+1),hl
        ld (ycall+1),hl
        ld a,e
        add a,(ix+12)
        ld (ix+12),a
        ld c,(ix+3)
        ld b,(ix+4)
        ld d,(ix+11)
        ld a,(ix+7)
        cp (ix+8)
        jr c,mrb
        ld a,(ix+9)             ; avanza en x
        ld (xsx+1),a
        ld a,(ix+8)
        ld (xdy+1),a
        ld a,(ix+7)
        ld (xdx1+1),a
        ld (xdx2+1),a
        ld a,(ix+10)
        ld (xsy+1),a
        call xmj
        jr mrc
mrb:    ld a,(ix+10)            ; avanza en y
        ld (ysy+1),a
        ld a,(ix+7)
        ld (ydx+1),a
        ld a,(ix+8)
        ld (ydy1+1),a
        ld (ydy2+1),a
        ld a,(ix+9)
        ld (ysx+1),a
        call ymj
mrc:    ld (ix+3),c
        ld (ix+4),b
        ld (ix+11),d
        ret
xmj:    ld a,c
xsx:    add a,0
        ld c,a
        ld a,d
xdy:    add a,0
        jr c,xdx2
xdx1:   cp 0
        jr c,xno
xdx2:   sub 0
        ld d,a
        ld a,b
xsy:    add a,0
        ld b,a
        jr xpl
xno:    ld d,a
xpl:    push de
xcall:  call plotset
        pop de
        dec e
        jr nz,xmj
        ret
ymj:    ld a,b
ysy:    add a,0
        ld b,a
        ld a,d
ydx:    add a,0
        jr c,ydy2
ydy1:   cp 0
        jr c,yno
ydy2:   sub 0
        ld d,a
        ld a,c
ysx:    add a,0
        ld c,a
        jr ypl
yno:    ld d,a
ypl:    push de
ycall:  call plotset
        pop de
        dec e
        jr nz,ymj
        ret

; hasta B pasos del misil IX dibujando la estela; carry si ha llegado
mstepn: ld a,(ix+13)
        sub (ix+12)
        jr z,msarr
        cp b
        jr nc,ms1
        ld b,a
ms1:    ld e,b
        ld hl,plotset
        call mrun
        ld a,(ix+12)
        cp (ix+13)
        jr z,msarr
        or a
        ret
msarr:  scf
        ret

; el misil IX pasa a borrar su estela desde la salida
mkill:  ld a,(ix+12)
        ld (ix+14),a
        ld a,(ix+1)
        ld (ix+3),a
        ld a,(ix+2)
        ld (ix+4),a
        ld a,(ix+13)
        srl a
        ld (ix+11),a
        ld (ix+0),3
        ld b,(ix+4)
        ld c,(ix+3)
        jp plotres

upderase: ld a,ERASEN           ; pixeles entre todas las estelas
        ld (ebud),a
        ld ix,MIS
        ld b,NMIS
ur1:    push bc
        ld a,(ix+0)
        cp 3
        jr nz,ur4
        ld a,(ix+14)
        or a
        jr z,ur3
        ld b,a
        ld a,(ebud)
        or a
        jr z,ur4
        cp b
        jr c,ur2
        ld a,b
ur2:    ld e,a
        ld a,(ebud)
        sub e
        ld (ebud),a
        ld a,(ix+14)
        sub e
        ld (ix+14),a
        ld hl,plotres
        call mrun
        ld a,(ix+14)
        or a
        jr nz,ur4
ur3:    ld (ix+0),0
ur4:    ld de,16
        add ix,de
        pop bc
        djnz ur1
        ret

; tus antimisiles: al llegar estallan
updpm:  ld ix,MIS+NEM*16
        ld b,NMIS-NEM
up1:    push bc
        ld a,(ix+0)
        cp 2
        jr nz,up9
        ld b,(ix+15)
        call mstepn
        jr nc,up9
        ld b,(ix+6)
        ld c,(ix+5)
        push bc
        call mkill
        pop bc
        push bc
        call markres
        pop bc
        call newexp
        ld a,4
        call bang
up9:    ld de,16
        add ix,de
        pop bc
        djnz up1
        ret

; misiles enemigos
updem:  ld a,(espeed)           ; pasos de este cuadro
        ld hl,eacc
        add a,(hl)
        ld b,a
        and 15
        ld (hl),a
        ld a,b
        rra
        rra
        rra
        rra
        and 15
        ld (estep),a
        ld ix,MIS
        ld b,NEM
ue1:    push bc
        ld a,(ix+0)
        cp 1
        jr nz,ue9
        ld a,(estep)
        or a
        jr z,ue2
        ld b,a
        call mstepn
        jr nc,ue2
        call impact
        jr ue9
ue2:    ld a,(ix+14)            ; se divide?
        or a
        jr z,ue3
        ld b,a
        ld a,(ix+4)
        cp b
        jr c,ue3
        ld (ix+14),0
        call split
ue3:    ld b,(ix+4)
        ld c,(ix+3)
        call hitexp
        jr nc,ue9
        push bc                 ; destruido
        call mkill
        pop bc
        call newexp
        ld a,5
        call addscore
        ld a,8
        call bang
ue9:    ld de,16
        add ix,de
        pop bc
        djnz ue1
        ret

; el misil IX ha llegado al suelo
impact: ld a,(ix+15)
        ld (tidx),a
        ld b,(ix+6)
        ld c,(ix+5)
        push bc
        call mkill
        pop bc
        call newexp
        sbc a,a                 ; distinto de 0 si no cabe otra explosion
        ld (noexp),a
        ld a,14
        call bang
        ld a,(tidx)
        or a
        jr z,im2
        cp 4
        jr z,im2
        cp 8
        jr z,im2
        cp 4                    ; ciudad: 1-3 -> 0-2, 5-7 -> 3-5
        jr c,im1
        dec a
im1:    dec a
        ld e,a
        ld hl,cities
        call addhla
        ld a,(hl)
        or a
        ret z
        ld (hl),0               ; sigue a la vista hasta que la tapa la
        ld a,(noexp)            ; explosion; al apagarse quedan las ruinas
        or a
        ld a,e
        call nz,drawcity
        call countcities
        or a
        ret nz
        ld (wleft),a            ; sin ciudades no salen mas misiles
        ret
im2:    rrca                    ; base: 0, 4, 8 -> 0, 1, 2
        rrca
        ld e,a
        ld hl,ammo
        call addhla
        ld (hl),0
        ld a,e
        ld hl,bstate
        call addhla
        ld (hl),0
        ld a,(noexp)
        or a
        ld a,e
        call nz,drawbase
        jp drawammo

; el misil IX se divide en uno o dos mas
split:  call rnd
        and 1
        inc a
sp1:    push af
        ld b,(ix+4)
        ld c,(ix+3)
        push ix
        call newenemy
        pop ix
        pop af
        dec a
        jr nz,sp1
        ret

; B = y, C = x de salida: nuevo misil enemigo; carry si no cabe
newenemy: push bc
        call freeem
        pop bc
        ret c
        push bc
        call picktgt
        pop bc
        push af
        ld d,IMPY
        ld a,1
        call newmis
        pop af
        ld (ix+15),a
        or a
        ret

; A = objetivo (0-8) al azar, mejor si sigue en pie; E = x
picktgt: ld d,3
pt1:    ld b,9
        call rndn
        ld (tidx),a
        dec d
        jr z,pt3
        or a                    ; base?
        jr z,pt2
        cp 4
        jr z,pt2
        cp 8
        jr z,pt2
        cp 4
        jr c,pt1a
        dec a
pt1a:   dec a
        ld hl,cities
        call addhla
        ld a,(hl)
        or a
        jr z,pt1
        jr pt3
pt2:    rrca
        rrca
        ld hl,bstate
        call addhla
        ld a,(hl)
        or a
        jr z,pt1
pt3:    ld a,(tidx)
        ld hl,tgx
        call addhla
        ld b,7
        call rndn
        add a,(hl)
        sub 3
        ld e,a
        ld a,(tidx)
        ret

countem: ld hl,MIS
        ld de,16
        ld bc,NEM*256+0
ce1:    ld a,(hl)
        cp 1
        jr nz,ce2
        inc c
ce2:    add hl,de
        djnz ce1
        ld a,c
        ret

; salen misiles: salvas de 1 (niveles 1-2), hasta 2 (3-5) o hasta 3
launch: ld a,(wleft)
        or a
        ret z
        ld hl,wtime
        dec (hl)
        ret nz
        ld a,(wdelay)
        ld b,a
        call rndn
        ld b,a
        ld a,(wdelay)
        srl a
        add a,b
        inc a
        ld (wtime),a
        ld a,(level)
        call div3
        inc a
        cp 3
        jr c,la1
        ld a,3
la1:    ld b,a
        call rndn
        inc a
la2:    push af
        call countem
        ld hl,wmax
        cp (hl)
        jr nc,la3
        ld a,(wleft)
        or a
        jr z,la3
        ld b,240
        call rndn
        add a,8
        ld c,a
        ld b,SKYTOP
        call newenemy
        jr c,la3
        ld hl,wleft
        dec (hl)
        ld a,(level)            ; desde el nivel 7 alguno se divide
        cp 7
        jr c,la3
        call rnd
        and 3
        jr nz,la3
        ld b,40
        call rndn
        add a,50
        ld (ix+14),a
la3:    pop af
        dec a
        jr nz,la2
        ret

; ---------------------------------------------------------------------
;  Naves enemigas (desde el nivel 2). Del nivel 2 al 4 no disparan;
;  despues lanzan como mucho 1 misil por pasada (niveles 5-7), 2 (8-10)
;  o 3 (desde el 11), y cada vez mas seguidos
; ---------------------------------------------------------------------
updfly: ld a,(flyon)
        or a
        jr nz,uf1
        ld a,(level)
        cp 2
        ret c
        ld a,(wleft)
        or a
        ret z
        ld hl,flywait
        dec (hl)
        ret nz
        ld b,64
        call rndn
        add a,32
        ld (flyy),a
        call rnd
        and 1
        ld a,1
        ld b,0
        jr z,uf0
        ld a,$FF
        ld b,240
uf0:    ld (flydir),a
        ld a,b
        ld (flyx),a
        ld a,(level)            ; disparos de esta pasada: (nivel - 2) / 3
        sub 2
        call div3
        cp 4
        jr c,uf0a
        ld a,3
uf0a:   ld (flyleft),a
        call flygap
        ld (flyshot),a
        ld a,1
        ld (flyon),a
        ret
uf1:    ld a,(frames)           ; un pixel cada dos cuadros
        and 1
        jr nz,uf2
        ld a,(flydir)
        ld b,a
        ld a,(flyx)
        add a,b
        ld (flyx),a
        cp 241
        jp nc,flyout
uf2:    ld a,(flyy)             ; alcanzada por una explosion?
        add a,3
        ld b,a
        ld a,(flyx)
        add a,3
        ld c,a
        call hitexp
        jp c,flyhit
        ld a,c
        add a,5
        ld c,a
        call hitexp
        jp c,flyhit
        ld a,c
        add a,5
        ld c,a
        call hitexp
        jp c,flyhit
        ld a,(flyleft)          ; dispara, si le quedan disparos
        or a
        ret z
        ld hl,flyshot
        dec (hl)
        ret nz
        call flygap
        ld (flyshot),a
        ld a,(wleft)
        or a
        ret z
        ld hl,flyleft
        dec (hl)
        ld a,(flyy)
        add a,8
        ld b,a
        ld a,(flyx)
        add a,8
        ld c,a
        call newenemy
        ret c
        ld hl,wleft
        dec (hl)
        ret
; A = cuadros hasta el siguiente disparo: 110 - 4 x nivel (al menos 38)
; mas un poco al azar
flygap: ld a,(level)
        cp 18
        jr c,fg1
        ld a,18
fg1:    add a,a
        add a,a
        neg
        add a,110
        ld c,a
        ld b,30
        call rndn
        add a,c
        ret

flyhit: ld a,(flyy)
        add a,4
        ld b,a
        ld a,(flyx)
        add a,8
        ld c,a
        call newexp
        ld a,20
        call addscore
        ld a,14
        call bang
flyout: xor a
        ld (flyon),a
        ld b,200
        call rndn
        add a,120
        ld (flywait),a
        ret

; ---------------------------------------------------------------------
;  Explosiones
; ---------------------------------------------------------------------
; B = y, C = x: nueva explosion; carry si no cabe
newexp: ld a,c
        cp 13
        jr nc,nx1
        ld c,13
nx1:    cp 243
        jr c,nx2
        ld c,242
nx2:    ld hl,EXPL
        ld de,8
        push bc
        ld b,NEXP
nx3:    ld a,(hl)
        or a
        jr z,nx4
        add hl,de
        djnz nx3
        pop bc
        scf
        ret
nx4:    pop bc
        ld (hl),1
        inc hl
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld (hl),255
        inc hl
        ld (hl),0
        inc hl
        ld (hl),1
        or a
        ret

; B = y, C = x: carry si el punto esta dentro de alguna explosion
hitexp: ld a,(nact)
        or a
        ret z
        ld d,a
        ld hl,HLIST
he1:    ld e,(hl)
        inc hl
        ld a,b
        sub (hl)
        jr nc,he2
        neg
he2:    inc hl
        cp (hl)
        jr z,he3
        jr nc,he5
he3:    push hl
        ld (hdy),a
        ld a,(hl)
        add a,a
        add a,a
        add a,a
        add a,a
        ld hl,hdy
        add a,(hl)
        ld hl,hwtab
        call addhla
        ld a,c
        sub e
        jr nc,he4
        neg
he4:    cp (hl)
        pop hl
        jr z,hehit
        jr c,hehit
he5:    inc hl
        dec d
        jr nz,he1
        or a
        ret
hehit:  scf
        ret

updexp: xor a
        ld (nact),a
        ld ix,EXPL
        ld b,NEXP
ux1:    push bc
        ld a,(ix+0)
        or a
        jp z,ux9
        dec (ix+5)
        jr nz,ux5
        ld (ix+5),3
        inc (ix+3)
        ld a,(ix+3)
        ld hl,radseq
        call addhla
        ld a,(hl)
        ld (nrad),a
        ld a,(ix+1)
        ld (dcx),a
        ld a,(ix+2)
        ld (dcy),a
        ld a,(ix+4)
        ld (orad),a
        ld b,a
        ld a,(nrad)
        cp b
        jr z,ux5
        jr c,ux3
        ld (drad),a             ; crece: basta con el circulo nuevo
        call drawdisc
        jr ux4
ux3:    ld a,b                  ; mengua: se borra el anillo
        ld (drad),a
        call shrinkdisc
        call redrawov
        call expsky             ; y las celdas que ya no toca
ux4:    ld a,(nrad)
        ld (ix+4),a
        or a
        jr nz,ux5
        ld (ix+0),0             ; terminada: todo vuelve a su color
        call expsky
        jr ux9
ux5:    ld a,(ix+4)
        or a
        jr z,ux9
        ld a,(nact)             ; a la lista de hitexp
        ld b,a
        add a,a
        add a,b
        ld hl,HLIST
        call addhla
        ld a,(ix+1)
        ld (hl),a
        inc hl
        ld a,(ix+2)
        ld (hl),a
        inc hl
        ld a,(ix+4)
        ld (hl),a
        ld hl,nact
        inc (hl)
        ld a,(frames)           ; colores que cambian (cada dos cuadros)
        rra
        jr c,ux9
        and 7
        ld hl,excol
        call addhla
        ld a,(skyattr)
        and $38
        rrca
        rrca
        rrca
        cp (hl)
        ld a,(hl)
        jr nz,ux6
        ld a,7
ux6:    ld b,a
        ld a,(skyattr)
        and $F8
        or b
        ld e,(ix+4)
        call expbox
ux9:    ld de,8
        add ix,de
        pop bc
        dec b
        jp nz,ux1
        jp gfix

; las celdas de la explosion IX con radio (orad) vuelven a su color: el
; del cielo o el de la ciudad o la base que toca
expsky: ld a,(orad)
        ld e,a
        ld a,(skyattr)
        call expbox
        ld a,(orad)
        ld e,a
        ld a,(ix+2)
        add a,e
        cp TILEY
        ret c
        ld a,(ix+1)
        sub e
        ld d,a
        ld a,(ix+1)
        add a,e
        ld e,a
        ld hl,attile
        jp tiles

; A = atributo para las celdas de la explosion IX con radio E
expbox: push af
        ld a,(ix+2)
        sub e
        jr nc,eb1
        xor a
eb1:    rra
        rra
        rra
        and $1F
        ld b,a
        ld a,(ix+2)
        add a,e
        rra
        rra
        rra
        and $1F
        ld d,a
        ld a,(ix+1)
        sub e
        rra
        rra
        rra
        and $1F
        ld c,a
        ld a,(ix+1)
        add a,e
        rra
        rra
        rra
        and $1F
        ld e,a
        pop af
        jp boxattr

; tras borrar un anillo, repinta las explosiones que lo tocan
redrawov: ld a,(dcx)
        ld (ovx),a
        ld a,(dcy)
        ld (ovy),a
        ld hl,EXPL
        ld b,NEXP
ro1:    push bc
        ld (ovp),hl
        push ix
        pop de
        or a
        sbc hl,de
        add hl,de
        jr z,ro9
        ld a,l
        add a,4
        ld l,a
        ld a,(hl)
        or a
        jr z,ro9
        ld e,a
        ld a,(orad)
        add a,e
        ld c,a
        dec hl
        dec hl
        ld a,(ovy)
        sub (hl)
        jr nc,ro2
        neg
ro2:    cp c
        jr z,ro3
        jr nc,ro9
ro3:    dec hl
        ld a,(ovx)
        sub (hl)
        jr nc,ro4
        neg
ro4:    cp c
        jr z,ro5
        jr nc,ro9
ro5:    ld a,(hl)
        ld (dcx),a
        inc hl
        ld a,(hl)
        ld (dcy),a
        ld a,e
        ld (drad),a
        ld a,(orad)             ; solo las lineas del anillo borrado
        ld b,a
        ld a,(ovy)
        sub b
        jr c,ro6
        cp SKYTOP
        jr nc,ro7
ro6:    ld a,SKYTOP
ro7:    ld (dylo),a
        ld a,(ovy)
        add a,b
        cp SKYBOT
        jr c,ro8
        ld a,SKYBOT-1
ro8:    ld (dyhi),a
        call drawdisc
        ld a,SKYTOP
        ld (dylo),a
        ld a,SKYBOT-1
        ld (dyhi),a
ro9:    ld hl,(ovp)
        ld de,8
        add hl,de
        pop bc
        djnz ro1
        ret

; ---------------------------------------------------------------------
;  Fin de nivel y de partida
; ---------------------------------------------------------------------
; Z si el nivel ha terminado
waveover: ld a,(wleft)
        or a
        ret nz
        ld a,(flyon)
        or a
        ret nz
        ld hl,MIS
        ld b,NMIS
        ld de,16
wo1:    ld a,(hl)
        or a
        ret nz
        add hl,de
        djnz wo1
        ld hl,EXPL
        ld b,NEXP
        ld de,8
wo2:    ld a,(hl)
        or a
        ret nz
        add hl,de
        djnz wo2
        xor a
        ret

; Bonus del nivel: cada antimisil que sobra pasa de su base a dos filas
; de iconos (5 puntos) y cada ciudad en pie a otra (100 puntos); a la
; izquierda de cada fila, lo que suma
bonus:  ld b,25
bn0:    halt
        djnz bn0
        xor a
        ld (bmis),a
        ld (bcit),a
        ld hl,txtbonus
        ld bc,5*256+9
        call prints
        ld hl,ammo              ; antimisiles que sobran
        ld b,3
bn1:    push bc
bn2:    ld a,(hl)
        or a
        jr z,bn3
        dec (hl)
        push hl
        call drawammo
        ld a,(bmis)
        call micon
        ld hl,bmis
        inc (hl)
        ld a,1
        call addscore
        ld a,(bmis)
        call bnpts
        ld bc,9*256+1
        call pscore
        ld bc,8*256+30
        call tone
        halt
        halt
        pop hl
        jr bn2
bn3:    inc hl
        pop bc
        djnz bn1
        ld b,20
bn4:    halt
        djnz bn4
        ld b,0                  ; ciudades en pie
bn5:    push bc
        ld a,b
        ld hl,cities
        call addhla
        ld a,(hl)
        or a
        jr z,bn6
        ld a,(bcit)             ; su icono en la fila de las ciudades
        ld e,a
        ld c,a
        add a,a
        add a,c                 ; una ciudad cada 3 columnas
        add a,9
        ld c,a
        ld b,12
        bit 0,e
        ld hl,cityg
        jr z,bn5b
        ld hl,cityg2
bn5b:   ld a,(cityattr)
        call puttile
        ld hl,bcit
        inc (hl)
        ld a,20
        call addscore
        ld a,(bcit)             ; x 20
        add a,a
        add a,a
        ld b,a
        add a,a
        add a,a
        add a,b
        call bnpts
        ld bc,13*256+1
        call pscore
        pop bc
        push bc
        ld a,b                  ; la ciudad destella
        ld hl,citycol
        call addhla
        ld c,(hl)
        ld b,20
        ld a,(cityattr)
        or $80
        call cityattr2
        ld bc,30*256+60
        call tone
        ld b,12
bn5a:   halt
        djnz bn5a
        pop bc
        push bc
        ld a,b
        ld hl,citycol
        call addhla
        ld c,(hl)
        ld b,20
        ld a,(cityattr)
        call cityattr2
bn6:    pop bc
        inc b
        ld a,b
        cp 6
        jr nz,bn5
        ld a,(bonusc)           ; ciudades ganadas por puntos
        or a
        jr z,bn6a
        call countcities
        cp 6
        jr z,bn6a
        call newcities
        ld hl,txtextra
        ld bc,17*256+10
        call prints
        ld b,0
bn6b:   push bc
        ld a,b
        call drawcity
        pop bc
        inc b
        ld a,b
        cp 6
        jr nz,bn6b
        ld bc,60*256+40
        call tone
bn6a:   ld b,100
bn7:    halt
        djnz bn7
        ret

; A = puntos / 5 sin multiplicar -> HL multiplicado
bnpts:  ld e,a
        ld d,0
        ld hl,0
        ld a,(mult)
        ld b,a
bp1:    add hl,de
        djnz bp1
        ret

; A = numero de antimisil (0-59): su icono en las filas 9 y 10, 30 en cada
; una, dos por celda a partir de la columna 9
micon:  ld b,9
        cp 30                   ; los 30 primeros, en la fila 9
        jr c,mi0
        sub 30
        inc b
mi0:    ld e,a
        srl a
        add a,9
        ld c,a
        ld hl,miconl
        bit 0,e
        jr z,mi1
        ld hl,miconr
mi1:    push bc
        ex de,hl
        call scraddr
        ld b,8
mi2:    ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc h
        djnz mi2
        pop bc
        call attraddr
        ld a,(baseattr)
        ld (hl),a
        ret

; atributo A en las cuatro celdas de la ciudad en B, C
cityattr2: ld e,2
        push bc
        call fillattr
        pop bc
        inc b
        ld e,2
        jp fillattr

; la partida termina: unas cuantas explosiones
endanim: ld bc,5*256+13
        call clrrows
        ld b,120
ea1:    push bc
        halt
        ld hl,frames
        inc (hl)
        ld a,b
        and 7
        jr nz,ea2
        ld b,200
        call rndn
        add a,28
        ld c,a
        ld b,100
        call rndn
        add a,30
        ld b,a
        call newexp
        ld a,10
        call bang
ea2:    call updexp
        call sound
        pop bc
        djnz ea1
ea3:    halt                    ; hasta que se apagan todas
        ld hl,frames
        inc (hl)
        call updexp
        call waveover
        jr nz,ea3
        ld hl,txtend
        ld bc,8*256+5
        call prints
        ld b,50
ea4:    halt
        djnz ea4
        ret

; ---------------------------------------------------------------------
;  Puntos
; ---------------------------------------------------------------------
; A = puntos / 5 (antes del multiplicador)
addscore: ld e,a
        ld d,0
        ld hl,0
        ld a,(mult)
        ld b,a
as1:    add hl,de
        djnz as1
        ex de,hl
        ld hl,(score)
        add hl,de
        jr nc,as2
        ld hl,$FFFF
as2:    ld (score),hl
        ld de,(nextc)           ; ciudad extra cada 5000 puntos
        ld a,d
        and e
        inc a
        jr z,as3
        or a
        sbc hl,de
        jr c,as3
        ld hl,bonusc
        inc (hl)
        ld hl,(nextc)
        ld de,1000
        add hl,de
        jr nc,as2b
        ld hl,$FFFF
as2b:   ld (nextc),hl
        ld bc,40*256+20
        call tone
as3:    jp drawscore

; ---------------------------------------------------------------------
;  Presentacion
; ---------------------------------------------------------------------
titlegfx: call mktabs
        xor a                   ; nada protegido en la presentacion
        ld (crobj),a
        ld (shobj),a
        call clrgmap
        ld hl,cityg
        ld bc,6*256+4
        ld a,$45
        call puttile
        ld hl,baseg
        ld bc,9*256+4
        ld a,$46
        call puttile
        ld b,92                 ; misil y su estela
        ld c,26
tg1:    push bc
        call plotset
        pop bc
        inc b
        ld a,c
        add a,1
        ld c,a
        ld a,b
        cp 104
        jr nz,tg1
        ld b,11
tg2:    push bc
        ld c,3
        ld e,2
        ld a,$46
        call fillattr
        pop bc
        push bc
        ld c,5
        ld e,2
        ld a,$42
        call fillattr
        pop bc
        inc b
        ld a,b
        cp 14
        jr nz,tg2
        ld a,50                 ; explosion
        ld (dcx),a
        ld a,100
        ld (dcy),a
        ld a,5
        ld (drad),a
        call drawdisc
        ld hl,flyg              ; nave
        ld de,SHIPP
        ld a,8
        call preshift
        ld b,120
        ld c,32
        ld de,SHIPP
        ld a,8
        call xspr
        ld bc,15*256+4
        ld e,2
        ld a,$43
        jp fillattr

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
txtpts:  db "PUNTOS",0
txthi:   db "RECORD",0
txtlevel: db "NIVEL ",0
txtmult: db "PUNTOS X",0
txtpause: db "PAUSA",0
txtnopause: db "     ",0
txtdef:  db "DEFIENDE LAS CIUDADES",0
txtbonus: db "BONUS DE NIVEL",0
txtend:  db "LAS CIUDADES HAN CAIDO",0
txtextra: db "CIUDAD EXTRA",0

; columna de los antimisiles de cada base en la fila del suelo
ammopos: db 1,15,29
basex:   db 16,128,240
basecol: db 1,15,29             ; las ciudades, justo detras (ver tiles)
citycol: db 4,7,10,20,23,26
; x de los objetivos: base, 3 ciudades, base, 3 ciudades, base
tgx:     db 16,40,64,88,128,168,192,216,240
ordl:    db 0,1,2
ordr:    db 2,1,0
ordcl:   db 1,0,2
ordcr:   db 1,2,0
; puntos de la marca del destino (dx, dy)
markd:   db -2,-2,-1,-1,1,1,2,2,2,-2,1,-1,-1,1,-2,2
; radio de la explosion en cada fase (3 cuadros cada una)
radseq:  db 3,5,7,9,11,12,13,13,13,12,11,9,7,5,3,0
; icono de un antimisil del bonus: a la izquierda y a la derecha de la celda
miconl:  db $40,$E0,$E0,$A0,$E0,$E0,$A0,$00
miconr:  db $04,$0E,$0E,$0A,$0E,$0E,$0A,$00
; tintas de las explosiones
excol:   db 2,6,7,5,3,4,7,6
; colores de cada nivel: cielo, suelo, ciudades, bases, nave
schemes: db $46,$70,$45,$46,$43
         db $0F,$60,$0E,$0C,$0A
         db $42,$68,$47,$45,$46
         db $16,$78,$15,$17,$11
         db $44,$50,$46,$42,$47
         db $1F,$68,$1E,$1D,$1C

; medio ancho de cada fila de un circulo: radio x 16 + distancia
hwtab:  db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 2,2,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 3,3,2,0,0,0,0,0,0,0,0,0,0,0,0,0
        db 4,4,3,3,0,0,0,0,0,0,0,0,0,0,0,0
        db 5,5,5,4,3,0,0,0,0,0,0,0,0,0,0,0
        db 6,6,6,5,4,3,0,0,0,0,0,0,0,0,0,0
        db 7,7,7,6,6,5,4,0,0,0,0,0,0,0,0,0
        db 8,8,8,7,7,6,5,4,0,0,0,0,0,0,0,0
        db 9,9,9,8,8,7,7,6,4,0,0,0,0,0,0,0
        db 10,10,10,10,9,9,8,7,6,4,0,0,0,0,0,0
        db 11,11,11,11,10,10,9,8,8,6,5,0,0,0,0,0
        db 12,12,12,12,11,11,10,10,9,8,7,5,0,0,0,0
        db 13,13,13,13,12,12,12,11,10,9,8,7,5,0,0,0

; @sprite crossg
;| ...X............
;| ...X............
;| ................
;| XX.X.XX.........
;| ................
;| ...X............
;| ...X............
crossg: db $10,$00,$10,$00,$00,$00,$D6,$00,$00,$00,$10,$00,$10,$00
; @end

; @sprite flyg
;| .....XXXXXX.....
;| ...XX.X..X.XX...
;| .XXXXXXXXXXXXXX.
;| XXX.XX.XX.XX.XXX
;| .XXXXXXXXXXXXXX.
;| ...XXX....XXX...
;| ....X......X....
;| ................
flyg:   db $07,$E0,$1A,$58,$7F,$FE,$ED,$B7,$7F,$FE,$1C,$38,$08,$10,$00,$00
; @end

; @sprite flyg2
;| X......XX......X
;| XX....XXXX....XX
;| XXXXXXX..XXXXXXX
;| XX...XX..XX...XX
;| X.....XXXX.....X
;| .......XX.......
;| ......X..X......
;| ................
flyg2:  db $81,$81,$C3,$C3,$FE,$7F,$C6,$63,$83,$C1,$01,$80,$02,$40,$00,$00
; @end

; @tile cityg
;| ................
;| ................
;| ................
;| ......X.........
;| .....XXX....X...
;| .....X.X...XXX..
;| ..XX.XXX...X.X..
;| ..XX.X.X.X.XXX..
;| .XXXXXXX.X.X.XX.
;| .X.XX.XXXXXXXXX.
;| .XXXXXXX.X.X.XX.
;| XXX.XX.XXXXXXXXX
;| X.XXXXXXX.XX.X.X
;| XXXX.XXXXXXXXXXX
;| XX.XXXX.XX.XXX.X
;| XXXXXXXXXXXXXXXX
cityg:  db $00,$00,$00,$02,$07,$05,$37,$35,$00,$00,$00,$00,$08,$1C,$14,$5C
        db $7F,$5B,$7F,$ED,$BF,$F7,$DE,$FF,$56,$FE,$56,$FF,$B5,$FF,$DD,$FF
; @end

; @tile cityg2
;| ................
;| ................
;| ................
;| ................
;| ...X......X.....
;| ...X.....XXX....
;| ..XXX....X.X....
;| ..X.X...XXXXX...
;| .XXXXX..X.X.X.XX
;| .X.X.X.XXXXXXX.X
;| XXXXXXXX.X.X.XXX
;| X.X.X.XXXXXXXX.X
;| XXXXXXXX.X.X.XXX
;| XX.XX.XXXXXXXXXX
;| XXXXXXXX.XX.XXXX
;| XXXXXXXXXXXXXXXX
cityg2: db $00,$00,$00,$00,$10,$10,$38,$28,$00,$00,$00,$00,$20,$70,$50,$F8
        db $7C,$55,$FF,$AB,$FF,$DB,$FF,$FF,$AB,$FD,$57,$FD,$57,$FF,$6F,$FF
; @end

; @tile rubbleg
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ......X.........
;| ..X..XX...X.....
;| .XX.XXXX.XXX..X.
;| XXXXX.XXXXXXXXX.
;| X.XXXXXX.XX.XXXX
;| XXXXXXXXXXXXXXXX
rubbleg:db $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        db $00,$00,$02,$26,$6F,$FB,$BF,$FF,$00,$00,$00,$20,$72,$FE,$6F,$FF
; @end

; @tile baseg
;| ................
;| ................
;| .......XX.......
;| .......XX.......
;| ......XXXX......
;| ......X..X......
;| .....XXXXXX.....
;| ....XX....XX....
;| ...XXXXXXXXXX...
;| ..XXXXXXXXXXXX..
;| ..XX.XX..XX.XX..
;| .XXXXXXXXXXXXXX.
;| .XXXXXXXXXXXXXX.
;| XXXXXXXXXXXXXXXX
;| XXXXXXXXXXXXXXXX
;| XXXXXXXXXXXXXXXX
baseg:  db $00,$00,$01,$01,$03,$02,$07,$0C,$00,$00,$80,$80,$C0,$40,$E0,$30
        db $1F,$3F,$36,$7F,$7F,$FF,$FF,$FF,$F8,$FC,$6C,$FE,$FE,$FF,$FF,$FF
; @end

; @tile basedg
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ................
;| ...X....X..X....
;| ..XXX.XXXXXX.X..
;| .XXXXXXXXXXXXXX.
;| XXXXXXXXXXXXXXXX
;| XXXXXXXXXXXXXXXX
basedg: db $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        db $00,$00,$00,$10,$3B,$7F,$FF,$FF,$00,$00,$00,$90,$F4,$FE,$FF,$FF
; @end

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:   dw 0
score:   dw 0
nextc:   dw 0
bonusc:  db 0
level:   db 0
mult:    db 0
frames:  db 0
keys:    db 0
keys2:   db 0
pkeys:   db 0
ekeys:   db 0
hold:    db 0
cx:      db 0
cy:      db 0
fdx:     db 0
fdy:     db 0
crobj:   db 0,0,7,0,0
         dw 0
shobj:   db 0,0,8,0,0
         dw 0
gflag:   db 0
crx:     db 0
xrcol:   db 0
xrnb:    db 0
flyon:   db 0
flyx:    db 0
flyy:    db 0
flydir:  db 0
flywait: db 0
flyleft: db 0
flyshot: db 0
ammo:    ds 3
bstate:  ds 3                   ; las ciudades, justo detras (ver ortile)
cities:  ds 6
noexp:   db 0
gdl:     db 255                 ; x borradas en las ciudades: de gdl a gdr
gdr:     db 0
fbase:   db 0
tidx:    db 0
wleft:   db 0
wtime:   db 0
wdelay:  db 0
wmax:    db 0
espeed:  db 0
eacc:    db 0
estep:   db 0
skyattr: db 0
groundattr: db 0
cityattr: db 0
baseattr: db 0
shipattr: db 0
sndx:    db 0
sndf:    db 0
snde:    db 0
bmis:    db 0
bcit:    db 0
battr:   db 0
sptmp:   db 0
dcx:     db 0
dcy:     db 0
drad:    db 0
nrad:    db 0
orad:    db 0
dwn:     db 0
ddy:     db 0
dcnt:    db 0
ebud:    db 0
dx1:     db 0
dx2:     db 0
hwp:     dw 0
dylo:    db SKYTOP
dyhi:    db SKYBOT-1
hdx:     db 0
hdy:     db 0
ovx:     db 0
ovy:     db 0
ovp:     dw 0
mkp:     dw 0
xrows:   db 0
xsh:     db 0
xnb:     db 0
nact:    db 0
psrows:  db 0
pssrc:   dw 0
psh:     db 0

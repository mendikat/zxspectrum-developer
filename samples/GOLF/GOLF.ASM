; =====================================================================
;  GOLF - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde GOLF.BAS, que lo guarda en binario en sus lineas "REM >"
;  y lo copia a 53248 al arrancar (las lineas "REM <" llevan la pantalla
;  de presentacion comprimida, que el mismo cargador copia a SCRBUF).
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    53248  copia graficos a los GDU A-P y borra el campo
;    53251  construye el mapa del hoyo a partir de TERR, TREE y CLOUD
;    53254  golpe en el campo: apuntar, fuerza, vuelo y rodadura.
;           Devuelve 0 parada, 1 arbol, 2 lago, 3 fuera de limites, 4 hoyo,
;           5 si se pulso T mientras apuntaba (BASIC muestra los consejos del caddie)
;    53257  golpe en el green (pantalla ampliada, solo fuerza).
;           Devuelve 0 parada (PUTTD = nueva distancia), 4 hoyo o 5 si se pulso T (BASIC la ignora: no hay caddie en el green)
;    53260  borra terreno, arboles y nubes
;    53277  descomprime en la pantalla el dibujo de presentacion (SCRBUF)
;
;  Variables que comparte con BASIC (53263-53276): ver mas abajo.
;  El mundo mide 1 metro por pixel; cada columna del mapa son 8 metros.
;  Pantalla: filas 0-3 marcador, filas 4-18 cielo, 19-21 terreno.
; =====================================================================

MAP     EQU $E000       ; baldosas: 18 filas (pantalla 4-21) x 96 columnas
MAPW    EQU 96
TERRP   EQU $E7         ; pagina del terreno (59136): 0 calle, 1 hierba alta,
                        ; 2 bunker, 3 lago, 4 green
TREEP   EQU $E8         ; pagina de los arboles (59392): 0 no, 1 alamo, 2 copa redonda
CLOUDP  EQU $E9         ; pagina de las nubes (59648): fila + 16 * pieza (0 izq, 1 centro, 2 der)
UDG     EQU 65368
SCRBUF  EQU $EA00       ; pantalla de presentacion comprimida (la copia el cargador de BASIC)
ROMFONT EQU $3C00

GRAV    EQU 20          ; gravedad (8.8 pixeles por fotograma^2)
BOUNCEY EQU 64          ; al botar, la velocidad vertical se queda en 64/256
BOUNCEX EQU 128         ; y la horizontal en 128/256
ROLLK   EQU 128         ; al caer tras el bote empieza a rodar con 128/256
ROUGHK  EQU 48          ; en la hierba alta casi no rueda
CAPTURE EQU 64          ; en el campo, la bola cae en el hoyo si pasa a menos de 0,25 px/fotograma

PFRIC   EQU 3           ; rozamiento del green ampliado
PCAPT   EQU 102         ; velocidad maxima para que el putt entre (0,4 px/fotograma)
BALL0   EQU 28          ; x de la bola en la pantalla del green
TREEH   EQU 24          ; altura de los arboles (pixeles)

        ORG 53248
        jp init
        jp build
        jp shot
        jp putt
        jp clrworld

; ----- Variables compartidas con BASIC -----
BALLX   DW 16           ; 53263 x de la bola (metros desde el borde izquierdo)
HOLEX   DW 0            ; 53265 x del hoyo
OBX     DW 0            ; 53267 a partir de aqui, fuera de limites
NCOLS   DB 32           ; 53269 columnas del hoyo (32-96)
WIND    DB 0            ; 53270 viento con signo (-9..9), positivo a favor
LIE     DB 255          ; 53271 fuerza segun el terreno (255 calle)
PUTTD   DW 0            ; 53272 distancia al hoyo en el green (4 px por metro)
ANGLE   DB 7            ; 53274 angulo: 0-10 = 10-60 grados (7 = 45)
POWER   DB 0            ; 53275 fuerza elegida (0-32)
PUTKV   DB 143          ; 53276 alcance de la barra en el green (BASIC lo ajusta a la distancia)
        jp title        ; 53277 dibujo de presentacion

; ----- Variables internas -----
CAM     DB 0            ; primera columna visible
SEED    DW 12345
XF      DB 0            ; x de la bola: XF fraccion, XW entero
XW      DW 0
HH      DW 0            ; altura (8.8 con signo)
VX      DW 0            ; velocidades (8.8 con signo)
VY      DW 0
BNC     DB 0            ; botes dados
ONGND   DB 0            ; 1 si rueda por el suelo
WCNT    DB 0
FCNT    DB 0
RENDERED DB 0           ; 1 si este fotograma ya se gasto redibujando
RESULT  DB 0
BDRAWN  DB 0            ; 1 si la bola esta dibujada en BSX,BSY
BSX     DB 0
BSY     DB 0
GCOL    DB 0            ; columna del golfista
GFRAME  DB 0            ; postura: 0 preparado, 1 arriba, 2 final, 3 putt atras
MODE    DB 0            ; 0 campo, 1 green
TIPS    DB 0            ; 1 si se pulso T para ver los consejos del caddie
KREP    DB 0
PREL    DB 0
PDIR    DB 0
PSUB    DB 0
PX      DW 0            ; x de la bola en el green (8.8)
PHX     DB 0            ; x del hoyo en el green
rmap    DW 0
rattr   DW 0
bptr    DW 0
btile   DB 0
bcell   DW 0
bsrc    DW 0
by      DB 0
bcnt    DB 0

; =====================================================================
;  init: GDU A-P para la presentacion y campo vacio
; =====================================================================
init:   ld hl,UDGLIST
        ld de,UDG
in1:    ld a,(hl)
        cp $FF
        jr z,clrworld
        push hl
        call tileaddr
        ld bc,8
        ldir
        pop hl
        inc hl
        jr in1

clrworld:
        ld hl,TERRP*256
        ld de,TERRP*256+1
        ld bc,767
        ld (hl),0
        ldir
        ret

; =====================================================================
;  title: descomprime el dibujo de presentacion de SCRBUF a la pantalla
;
;  Formato (LZ por bits): 16 bytes con los valores mas frecuentes y luego
;  un flujo de bits (de 8 en 8, del bit 7 al 0) mezclado con bytes sueltos:
;    0 0 + byte           literal
;    0 1 + 4 bits         literal de la tabla
;    1 0 + gamma(n)       copia n+1 bytes desde el ultimo desplazamiento
;    1 1 + gamma(h+1) + l nuevo desplazamiento h*256+l (h=255: fin), y
;                         copia n+1 bytes (gamma(n) detras)
;  gamma(v): parejas "0 b" con los bits de v bajo el mas alto y un "1" final.
; =====================================================================
title:  ld hl,SCRBUF
        ld de,16384
        ld (utab),hl
        ld bc,16
        add hl,bc
        ld a,$80
        ld (ubits),a
upl:    call ubit
        jr c,umatch
        call ubit
        jr c,ushort
        ldi                     ; literal
        jr upl
ushort: ld bc,$0400             ; b = 4 bits, c = indice
us1:    call ubit
        rl c
        djnz us1
        push hl
        ld hl,(utab)
        add hl,bc
        ld a,(hl)
        ld (de),a
        inc de
        pop hl
        jr upl
umatch: call ubit
        jr nc,urep              ; mismo desplazamiento que la ultima vez
        call ugamma
        dec bc                  ; c = byte alto del desplazamiento
        ld a,c
        inc a
        ret z                   ; 255: fin
        ld b,c
        ld c,(hl)
        inc hl
        ld (uoff),bc
urep:   call ugamma
        inc bc                  ; n+1 bytes
        push hl
        push bc
        ld h,d
        ld l,e
        ld bc,(uoff)
        and a
        sbc hl,bc
        pop bc
        ldir
        pop hl
        jr upl

; ubit: siguiente bit del flujo en el acarreo
ubit:   ld a,(ubits)
        add a,a
        jr nz,ub1
        ld a,(hl)               ; byte de bits gastado: el 1 que entra por la
        inc hl                  ; derecha marca cuando se acaba el siguiente
        rla
ub1:    ld (ubits),a
        ret

; ugamma: bc = numero en gamma entrelazado
ugamma: ld bc,1
ug1:    call ubit
        ret c
        call ubit
        rl c
        rl b
        jr ug1

utab    DW 0
uoff    DW 0
ubits   DB 0

; =====================================================================
;  build: rellena MAP con las baldosas de cada columna
; =====================================================================
build:  ld c,0
bcol:   ld l,c
        ld h,0
        ld de,MAP
        add hl,de
        ld (bptr),hl
        ld de,MAPW
        ld b,18
bsk:    ld (hl),T_SKY
        add hl,de
        djnz bsk
        ; nube
        ld h,CLOUDP
        ld l,c
        ld a,(hl)
        or a
        jr z,bnoc
        ld b,a
        and 15
        sub 4
        call mapcell
        ld a,b
        rrca
        rrca
        rrca
        rrca
        and 3
        add a,T_CL1
        ld (hl),a
        add a,3
        ld de,MAPW
        add hl,de
        ld (hl),a
bnoc:   ; arbol (filas 16-18) o hierba alta (fila 18)
        ld h,TREEP
        ld l,c
        ld a,(hl)
        or a
        jr z,bnot
        dec a
        ld b,T_PT
        jr z,btr1
        ld b,T_RT
btr1:   ld a,12
        call mapcell
        ld de,MAPW
        ld (hl),b
        inc b
        add hl,de
        ld (hl),b
        inc b
        add hl,de
        ld (hl),b
        jr bterr
bnot:   ld h,TERRP
        ld l,c
        ld a,(hl)
        cp 1
        jr nz,bterr
        ld a,14
        call mapcell
        ld (hl),T_TUFT
bterr:  ; terreno (filas 19-21)
        ld h,TERRP
        ld l,c
        ld a,(hl)
        ld b,a
        add a,a
        add a,b
        ld e,a
        ld d,0
        ld hl,TTAB
        add hl,de
        ex de,hl
        ld a,15
        call mapcell
        ld b,3
bt1:    ld a,(de)
        ld (hl),a
        inc de
        push de
        ld de,MAPW
        add hl,de
        pop de
        djnz bt1
        ; bandera y hoyo
        ld hl,(HOLEX)
        call div8
        cp c
        jr nz,bnoh
        ld a,12
        call mapcell
        ld de,MAPW
        ld (hl),T_FLAG
        add hl,de
        ld (hl),T_POLE
        add hl,de
        ld (hl),T_POLE
        add hl,de
        ld (hl),T_CUP
bnoh:   ; estaca de fuera de limites
        ld hl,(OBX)
        call div8
        cp c
        jr nz,bnob
        ld a,13
        call mapcell
        ld de,MAPW
        ld (hl),T_FENT
        add hl,de
        ld (hl),T_FENB
bnob:   inc c
        ld a,c
        cp MAPW
        jp nz,bcol
        ret

; A = fila del mapa -> HL = bptr + A*96 (conserva BC y DE)
mapcell:
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,(bptr)
        add hl,de
        pop de
        ret

; HL / 8 -> A (y HL)
div8:   srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld a,l
        ret

; =====================================================================
;  render: dibuja las filas 4-21 desde la columna CAM
; =====================================================================
render: ld a,(CAM)
        ld e,a
        ld d,0
        ld hl,MAP
        add hl,de
        ld (rmap),hl
        ld b,4
rr1:    push bc
        ld c,0
        call cellad
        ex de,hl
        ld a,b
        call attrad
        ld (rattr),hl
        ld hl,(rmap)
        ld b,32
rr2:    push bc
        ld a,(hl)
        inc hl
        push hl
        ld c,a
        ld b,0
        ld hl,TATTR
        add hl,bc
        ld a,(hl)
        ld hl,(rattr)
        ld (hl),a
        inc hl
        ld (rattr),hl
        ld l,c
        ld h,b
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,TILES
        add hl,bc
        push de
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        ld a,(hl)
        ld (de),a
        pop de
        inc e
        pop hl
        pop bc
        djnz rr2
        ld hl,(rmap)
        ld de,MAPW
        add hl,de
        ld (rmap),hl
        pop bc
        inc b
        ld a,b
        cp 22
        jr nz,rr1
        ret

; =====================================================================
;  Utilidades de pantalla
; =====================================================================
; B fila, C columna -> HL direccion de la celda (conserva BC y DE)
cellad: ld a,b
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

; A fila, C columna -> HL direccion del atributo (conserva BC y DE)
attrad: ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,l
        or c
        ld l,a
        ld a,h
        or $58
        ld h,a
        ret

; A baldosa -> HL sus 8 bytes (conserva BC y DE)
tileaddr:
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TILES
        add hl,de
        pop de
        ret

; A baldosa en B fila, C columna (conserva todo)
ptile:  push af
        push de
        push hl
        call tileaddr
        ld e,a
        ld d,0
        push hl
        ld hl,TATTR
        add hl,de
        ld a,(hl)
        pop hl
        call put8
        pop hl
        pop de
        pop af
        ret

; A caracter ASCII en B fila, C columna, blanco sobre negro (conserva BC)
prchr:  ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ROMFONT
        add hl,de
        ld a,71
; HL 8 bytes, A atributo, en B fila, C columna (conserva BC)
put8:   push bc
        push af
        ex de,hl
        call cellad
        push bc
        ld b,8
p81:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz p81
        pop bc
        ld a,b
        call attrad
        pop af
        ld (hl),a
        pop bc
        ret

; HL texto terminado en 0, desde B fila, C columna (deja C tras el texto)
prstr:  ld a,(hl)
        or a
        ret z
        push hl
        call prchr
        pop hl
        inc hl
        inc c
        jr prstr

; B = y, C = x -> HL direccion del pixel, A mascara (destruye B)
pixad:  ld a,b
        and $C0
        rrca
        rrca
        rrca
        ld h,a
        ld a,b
        and 7
        or h
        or $40
        ld h,a
        ld a,b
        and $38
        rlca
        rlca
        ld l,a
        ld a,c
        rrca
        rrca
        rrca
        and $1F
        or l
        ld l,a
        ld a,c
        and 7
        ld b,a
        ld a,$80
        ret z
px1:    rrca
        djnz px1
        ret

; Invierte el pixel B = y, C = x (conserva BC y DE)
xorpix: push bc
        call pixad
        xor (hl)
        ld (hl),a
        pop bc
        ret

; Enciende el pixel B = y, C = x (conserva BC y DE)
setpix: push bc
        call pixad
        or (hl)
        ld (hl),a
        pop bc
        ret

; Espera B fotogramas
waitb:  halt
        djnz waitb
        ret

; Numero aleatorio en A (xorshift de 16 bits)
rnd:    push hl
        ld hl,(SEED)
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
        ld (SEED),hl
        pop hl
        ret

; HL = -HL
neghl:  xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        ret

; HL = (DE * A) / 256, sin signo (conserva BC y DE)
mul8:   push bc
        ld hl,0
        ld c,0
        ld b,8
ml1:    add hl,hl
        rl c
        rla
        jr nc,ml2
        add hl,de
        jr nc,ml2
        inc c
ml2:    djnz ml1
        ld l,h
        ld h,c
        pop bc
        ret

; Teclado: bit 0 arriba (Q, 7), bit 1 abajo (A, 6), bit 2 golpe (ESPACIO, M, 0),
; bit 3 consejos del caddie (T)
keys:   ld c,0
        ld a,$FB
        in a,($FE)
        ld b,a
        rra
        jr c,k0
        set 0,c
k0:     bit 4,b
        jr nz,k1
        set 3,c
k1:     ld a,$EF
        in a,($FE)
        ld b,a
        rra
        jr c,k2
        set 2,c
k2:     bit 3,b
        jr nz,k3
        set 0,c
k3:     bit 4,b
        jr nz,k4
        set 1,c
k4:     ld a,$FD
        in a,($FE)
        rra
        jr c,k5
        set 1,c
k5:     ld a,$7F
        in a,($FE)
        ld b,a
        rra
        jr c,k6
        set 2,c
k6:     bit 2,b
        jr nz,k7
        set 2,c
k7:     ld a,c
        ret

; ----- Sonido: B ciclos de semiperiodo C -----
tone:   ld a,$10
        out ($FE),a
        ld a,c
t1:     dec a
        jr nz,t1
        xor a
        out ($FE),a
        ld a,c
t2:     dec a
        jr nz,t2
        djnz tone
        ret

sndhit: ld bc,$1814
        jr tone
sndtick:
        ld bc,$0428
        jr tone
sndtree:
        ld bc,$0C78
        jr tone
sndbnc: ld bc,$0650
        jr tone
sndwater:
        ld b,0
sw1:    call rnd
        and $10
        out ($FE),a
        ld c,b
sw2:    dec c
        jr nz,sw2
        djnz sw1
        xor a
        out ($FE),a
        ret

; =====================================================================
;  Marcador: viento (fila 1), barra de fuerza y angulo (filas 2 y 3)
; =====================================================================
panel:  call drawbar
        call drawwind
        jp drawang

drawbar:
        ld a,(POWER)
        ld e,a
        ld bc,$0207
dbl:    ld a,e
        cp 2
        jr c,db0
        sub 2
        ld e,a
        ld a,T_BAR2
        jr db2
db0:    ld d,a
        ld e,0
        ld a,T_BAR0
        add a,d
db2:    push de
        call tileaddr
        ld a,c
        sub 7
        ld e,a
        ld d,0
        push hl
        ld hl,BARCOL
        add hl,de
        ld a,(hl)
        pop hl
        call put8
        pop de
        inc c
        ld a,c
        cp 23
        jr nz,dbl
        ret

drawwind:
        ld bc,$011D     ; fila 1, a la derecha del rotulo VIENTO
        ld a,(MODE)
        or a
        ld hl,TBLK3
        jp nz,prstr
        ld a,(WIND)
        or a
        ld hl,TZERO
        jp z,prstr
        bit 7,a
        jr z,dwpos
        neg
        push af
        ld a,T_ARL
        call ptile
        inc c
        ld a,45
        jr dwnum
dwpos:  push af
        ld a,T_ARR
        call ptile
        inc c
        ld a,43
dwnum:  call prchr
        inc c
        pop af
        add a,48
        jp prchr

drawang:
        ld bc,$0300
        ld a,(MODE)
        or a
        ld hl,TBLK10
        jp nz,prstr
        ld hl,TANG
        call prstr
        ld a,(ANGLE)
        ld e,a
        add a,a
        add a,a
        add a,e
        add a,10
        ld d,47
da1:    inc d
        sub 10
        jr nc,da1
        add a,58
        push af
        ld a,d
        call prchr
        inc c
        pop af
        call prchr
        inc c
        ld a,T_DEG
        jp ptile

; =====================================================================
;  Bola, golfista y punto de mira
; =====================================================================
xorball:
        ld a,(BSY)
        ld b,a
        ld a,(BSX)
        ld c,a
        call xorpix
        inc c
        call xorpix
        inc b
        call xorpix
        dec c
        jp xorpix

; Dibuja la bola donde esta (XW, HH) si se ve en pantalla
showball:
        xor a
        ld (BDRAWN),a
        ld a,(HH+1)
        bit 7,a
        jr z,sb0
        xor a
sb0:    cp 119
        ret nc
        ld b,a
        ld a,150
        sub b
        ld (BSY),a
        ld a,(CAM)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        ld hl,(XW)
        or a
        sbc hl,de
        ret c
        ld a,h
        or a
        ret nz
        ld a,l
        cp 255
        ret z
        ld (BSX),a
        call xorball
        ld a,1
        ld (BDRAWN),a
        ret

hideball:
        ld a,(BDRAWN)
        or a
        ret z
        xor a
        ld (BDRAWN),a
        jp xorball

drawgolfer:
        ld a,(MODE)
        or a
        jr nz,drawbig
        ld a,(CAM)
        ld b,a
        ld a,(GCOL)
        sub b
        ret c
        cp 32
        ret nc
        ld c,a
        ld a,(GFRAME)
        add a,a
        add a,T_G0T
        ld b,17
        call ptile
        inc a
        inc b
        jp ptile

drawbig:
        ld a,(GFRAME)
        add a,a
        add a,T_G0T
        ld bc,$0F01
        push af
        call bigtile
        pop af
        inc a
        ld bc,$1101
; A baldosa al doble de tamano en B fila, C columna (2x2 celdas)
bigtile:
        ld (btile),a
        ld (bcell),bc
        call tileaddr
        ld (bsrc),hl
        ld a,b
        add a,a
        add a,a
        add a,a
        ld (by),a
        ld a,8
        ld (bcnt),a
bgl:    ld hl,(bsrc)
        ld a,(hl)
        inc hl
        ld (bsrc),hl
        push af
        rrca
        rrca
        rrca
        rrca
        call dblnib
        ld d,a
        pop af
        call dblnib
        ld e,a
        ld a,(by)
        ld b,a
        ld a,(bcell)
        ld c,a
        call lineput
        inc b
        call lineput
        inc b
        ld a,b
        ld (by),a
        ld a,(bcnt)
        dec a
        ld (bcnt),a
        jr nz,bgl
        ld a,(btile)
        ld e,a
        ld d,0
        ld hl,TATTR
        add hl,de
        ld e,(hl)
        ld bc,(bcell)
        call setattr2
        inc b
setattr2:
        ld a,b
        call attrad
        ld (hl),e
        inc l
        ld (hl),e
        ret

; A (4 bits bajos) -> byte con cada bit doble
dblnib: and 15
        push hl
        ld hl,DBLT
        add a,l
        ld l,a
        jr nc,dn1
        inc h
dn1:    ld a,(hl)
        pop hl
        ret

; Escribe D y E en la linea B (pixel) de las columnas C y C+1 (conserva BC y DE)
lineput:
        push bc
        ld a,c
        add a,a
        add a,a
        add a,a
        ld c,a
        call pixad
        pop bc
        ld (hl),d
        inc l
        ld (hl),e
        ret

; Puntos de mira desde la bola segun el angulo (se ponen y se quitan igual)
xordots:
        ld a,(MODE)
        or a
        ret nz
        ld a,(BDRAWN)
        or a
        ret z
        ld a,(ANGLE)
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,DOTS
        add hl,de
        ld b,4
xd1:    push bc
        ld a,(BSX)
        add a,(hl)
        inc hl
        jr c,xd2
        ld c,a
        ld a,(BSY)
        sub (hl)
        ld b,a
        push hl
        call xorpix
        pop hl
xd2:    inc hl
        pop bc
        djnz xd1
        ret

; =====================================================================
;  aim: angulo (solo en el campo) y barra de fuerza
; =====================================================================
aim:    xor a
        ld (TIPS),a
aw0:    halt
        call keys
        and 12
        jr nz,aw0
        xor a
        ld (KREP),a
aml:    halt
        call keys
        ld e,a
        bit 2,e
        jr nz,apower
        bit 3,e
        jr nz,atips
        ld a,(MODE)
        or a
        jr nz,aml
        ld a,e
        and 3
        jr z,arel
        ld a,(KREP)
        or a
        jr z,amv
        dec a
        ld (KREP),a
        jr aml
arel:   xor a
        ld (KREP),a
        jr aml
amv:    ld a,6
        ld (KREP),a
        ld a,(ANGLE)
        bit 0,e
        jr z,amd
        cp 10
        jr z,amr
        inc a
        jr amr
amd:    or a
        jr z,amr
        dec a
amr:    push af
        call xordots
        pop af
        ld (ANGLE),a
        call xordots
        call drawang
        call sndtick
        jr aml
atips:  ld a,1
        ld (TIPS),a
        ret

apower: xor a
        ld (POWER),a
        ld (PREL),a
        inc a
        ld (PDIR),a
        ld (PSUB),a
apl:    halt
        call keys
        and 4
        jr nz,ap1
        ld a,1
        ld (PREL),a
        jr ap2
ap1:    ld a,(PREL)
        or a
        jr nz,apdone
ap2:    ld a,(PSUB)
        dec a
        ld (PSUB),a
        jr nz,apl
        ld a,(MODE)
        add a,2
        ld (PSUB),a
        ld a,(PDIR)
        ld b,a
        ld a,(POWER)
        add a,b
        ld (POWER),a
        jr z,apflip
        cp 32
        jr nz,apdraw
apflip: ld a,b
        neg
        ld (PDIR),a
apdraw: call drawbar
        jr apl
apdone: ld a,(POWER)
        or a
        ret nz
        inc a
        ld (POWER),a
        ret

; =====================================================================
;  shot: golpe completo en el campo
; =====================================================================
shot:   xor a
        ld (MODE),a
        ld (POWER),a
        ld (GFRAME),a
        ld hl,(BALLX)
        call div8
        ld b,a
        dec a
        ld (GCOL),a
        ld a,b
        sub 4
        jr nc,sh1
        xor a
sh1:    call clampcam
        ld (CAM),a
        ld hl,(BALLX)
        ld (XW),hl
        xor a
        ld (XF),a
        ld hl,0
        ld (HH),hl
        call render
        call drawgolfer
        call showball
        call panel
        call xordots
        call aim
        call tipsret
        call xordots
        ld a,1
        ld (GFRAME),a
        call drawgolfer
        ld b,12
        call waitb
        ld a,2
        ld (GFRAME),a
        call drawgolfer
        call sndhit
        call launch
        call fly
        ld c,a
        ld b,0
        ret

; Si se pulso T, sale directamente a BASIC con BC=5 (quita la direccion
; de retorno de esta llamada para volver de shot o putt)
tipsret:
        ld a,(TIPS)
        or a
        ret z
        pop hl
        ld bc,5
        ret

; A columna deseada -> A limitada a 0..NCOLS-32
clampcam:
        ld b,a
        ld a,(NCOLS)
        sub 32
        cp b
        ret c
        ld a,b
        ret

; Velocidad inicial segun POWER, LIE y ANGLE
launch: ld a,(POWER)
        add a,a
        ld e,a
        ld d,0
        ld hl,VTAB
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(LIE)
        call mul8
        ex de,hl
        ld a,(ANGLE)
        ld c,a
        ld b,0
        ld hl,COSTAB
        add hl,bc
        ld a,(hl)
        call mul8
        ld (VX),hl
        ld hl,SINTAB
        add hl,bc
        ld a,(hl)
        call mul8
        ld (VY),hl
        ret

; x += vx (XW:XF de 24 bits, VX con signo)
movex:  ld hl,(VX)
        ld a,(XF)
        add a,l
        ld (XF),a
        ld a,h
        ld e,a
        ld d,0
        bit 7,a
        jr z,mx1
        dec d
mx1:    ld hl,(XW)
        adc hl,de
        ld (XW),hl
        ret

ballcol:
        ld hl,(XW)
        jp div8

; Mueve la camara si la bola se acerca a un borde
follow: ld a,(CAM)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl
        ld hl,(XW)
        or a
        sbc hl,de
        jr c,fback
        ld a,h
        or a
        jr nz,ffwd
        ld a,l
        cp 136
        jr nc,ffwd
        cp 32
        ret nc
fback:  ld a,(CAM)
        or a
        ret z
        dec a
        jr fset
ffwd:   ld a,(CAM)
        inc a
        ld b,a
        ld a,(NCOLS)
        sub 32
        cp b
        ret c
        ld a,b
fset:   ld (CAM),a
        call render
        call drawgolfer
        ld a,1
        ld (RENDERED),a
        ret

; El viento cambia un punto arriba o abajo de vez en cuando
windchg:
        call rnd
        and 3
        cp 2
        ret nc
        or a
        ld a,(WIND)
        jr nz,wc1
        cp 9
        ret z
        inc a
        jr wc2
wc1:    cp $F7
        ret z
        dec a
wc2:    ld (WIND),a
        jp drawwind

; ----- Vuelo, botes y rodadura. Devuelve en A el resultado -----
fly:    xor a
        ld (BNC),a
        ld (ONGND),a
        ld (WCNT),a
        ld (FCNT),a
        ld (RENDERED),a
flp:    ld a,(RENDERED)
        or a
        jr nz,fl0
        halt
fl0:    xor a
        ld (RENDERED),a
        call hideball
        ld a,(ONGND)
        or a
        jr nz,fl2
        ; viento: empuja un poco cada 3 fotogramas
        ld a,(WCNT)
        inc a
        cp 3
        jr c,fl1
        ld a,(WIND)
        ld e,a
        ld d,0
        bit 7,a
        jr z,fw1
        dec d
fw1:    ld hl,(VX)
        add hl,de
        ld (VX),hl
        xor a
fl1:    ld (WCNT),a
        ld a,(FCNT)
        inc a
        ld (FCNT),a
        and 31
        call z,windchg
fl2:    call movex
        ld hl,(XW)
        bit 7,h
        jr z,fl3
        ld hl,0
        ld (XW),hl
        ld (VX),hl
fl3:    ld a,(ONGND)
        or a
        jp nz,roll
        ; en el aire
        ld hl,(VY)
        ld de,-GRAV
        add hl,de
        ld (VY),hl
        ex de,hl
        ld hl,(HH)
        add hl,de
        ld (HH),hl
        call ballcol
        ld c,a
        ld a,(NCOLS)
        dec a
        cp c
        jp c,res_ob
        ld h,TREEP
        ld l,c
        ld a,(hl)
        or a
        jr z,fl4
        ld a,(HH+1)
        bit 7,a
        jp nz,hittree
        cp TREEH
        jp c,hittree
fl4:    ld a,(HH+1)
        bit 7,a
        jp nz,landing
fl5:    call follow
        call showball
        jp flp

landing:
        ld hl,0
        ld (HH),hl
        ld hl,(XW)
        ld de,(OBX)
        or a
        sbc hl,de
        jp nc,res_ob
        call ballcol
        ld h,TERRP
        ld l,a
        ld a,(hl)
        cp 3
        jp z,res_water
        cp 2
        jp z,res_stop
        ld hl,(VX)
        bit 7,h
        jp nz,res_stop
        cp 1
        jr z,lrough
        ld a,(BNC)
        or a
        jr nz,lroll
        inc a
        ld (BNC),a
        ld hl,(VY)
        call neghl
        ex de,hl
        ld a,BOUNCEY
        call mul8
        ld (VY),hl
        ld de,(VX)
        ld a,BOUNCEX
        call mul8
        ld (VX),hl
        call sndbnc
        jp fl5
lrough: ld a,ROUGHK
        jr lr1
lroll:  ld a,ROLLK
lr1:    ld de,(VX)
        call mul8
        ld (VX),hl
        ld a,1
        ld (ONGND),a
        jp fl5

roll:   call ballcol
        ld c,a
        ld a,(NCOLS)
        dec a
        cp c
        jp c,res_ob
        ld hl,(XW)
        ld de,(OBX)
        or a
        sbc hl,de
        jp nc,res_ob
        ld h,TREEP
        ld l,c
        ld a,(hl)
        or a
        jp nz,hittree
        ld h,TERRP
        ld l,c
        ld a,(hl)
        cp 3
        jp z,res_water
        cp 2
        jp z,res_stop
        push af
        call chkhole
        jr c,rhole
        pop af
        ld e,a
        ld d,0
        ld hl,FRIC
        add hl,de
        ld e,(hl)
        ld hl,(VX)
        or a
        sbc hl,de
        jp c,res_stop
        jp z,res_stop
        ld (VX),hl
        jp fl5
rhole:  pop af
        jr res_hole

; Carry si la bola pasa por el hoyo despacio
chkhole:
        ld hl,(XW)
        ld de,(HOLEX)
        or a
        sbc hl,de
        jr nc,ch1
        call neghl
ch1:    ld a,h
        or a
        ret nz
        ld a,l
        cp 2
        ret nc
        ld hl,(VX)
        ld de,CAPTURE
        or a
        sbc hl,de
        ret

hittree:
        call sndtree
        ld hl,0
        ld (VX),hl
        ld (VY),hl
ht1:    halt
        call hideball
        ld hl,(VY)
        ld de,-GRAV
        add hl,de
        ld (VY),hl
        ex de,hl
        ld hl,(HH)
        add hl,de
        ld (HH),hl
        bit 7,h
        jr nz,ht2
        call showball
        jr ht1
ht2:    ld hl,0
        ld (HH),hl
        call showball
        ld a,1
        jr shotend

res_stop:
        call showball
        xor a
        jr shotend
res_water:
        call hideball
        call sndwater
        ld a,2
        jr shotend
res_ob: call hideball
        call sndtree
        ld a,3
        jr shotend
res_hole:
        call hideball
        ld a,4
shotend:ld (RESULT),a
        ld hl,(XW)
        ld (BALLX),hl
        ld b,40
        call waitb
        ld a,(RESULT)
        ret

; =====================================================================
;  putt: pantalla ampliada del green; solo cuenta la fuerza
; =====================================================================
putt:   ld a,1
        ld (MODE),a
        xor a
        ld (POWER),a
        ld (GFRAME),a
        ld (BDRAWN),a
        call greenscr
        call drawgolfer
        ld hl,BALL0*256
        ld (PX),hl
        call pshow
        call panel
        call aim
        call tipsret
        ld a,3
        ld (GFRAME),a
        call drawgolfer
        ld b,10
        call waitb
        xor a
        ld (GFRAME),a
        call drawgolfer
        call sndhit
        ld a,(POWER)
        add a,a
        ld e,a
        ld d,0
        ld hl,VTAB
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(PUTKV)
        call mul8
        ld (VX),hl
pl:     halt
        call hideball
        ld hl,(VX)
        ld de,PFRIC
        or a
        sbc hl,de
        jr c,pstop
        jr z,pstop
        ld (VX),hl
        ex de,hl
        ld hl,(PX)
        add hl,de
        jr c,pedge
        ld (PX),hl
        ld a,h
        cp 250
        jr nc,pedge
        ld a,(PHX)
        sub h
        inc a
        cp 4
        jr nc,pnoh
        ld hl,(VX)
        ld de,PCAPT
        or a
        sbc hl,de
        jr c,pholed
pnoh:   call pshow
        jr pl
pedge:  ld hl,250*256
        ld (PX),hl
pstop:  call pshow
        ld a,(PX+1)
        ld b,a
        ld a,(PHX)
        sub b
        jr nc,ps1
        neg
ps1:    ld l,a
        ld h,0
        ld (PUTTD),hl
        ld b,40
        call waitb
        ld bc,0
        ret
pholed: ld b,30
        call waitb
        ld bc,4
        ret

pshow:  ld a,(PX+1)
        ld (BSX),a
        ld a,150
        ld (BSY),a
        call xorball
        ld a,1
        ld (BDRAWN),a
        ret

; Pantalla del green: cielo, nubes, hierba, hoyo y bandera grande
greenscr:
        ld b,4
gs1:    ld c,0
gs2:    ld a,b
        ld e,T_SKY
        cp 19
        jr c,gs3
        ld e,T_GR
        jr z,gs3
        ld e,T_SOIL
gs3:    ld a,e
        call ptile
        inc c
        ld a,c
        cp 32
        jr nz,gs2
        inc b
        ld a,b
        cp 22
        jr nz,gs1
        ld bc,$0505
        ld e,4
        call drawcloud
        ld bc,$0812
        ld e,3
        call drawcloud
        ; hoyo a BALL0 + PUTTD (como mucho 244)
        ld hl,(PUTTD)
        ld de,BALL0
        add hl,de
        ld a,h
        or a
        jr nz,gsmax
        ld a,l
        cp 245
        jr c,gsh
gsmax:  ld a,244
gsh:    ld (PHX),a
        ; agujero
        ld c,a
        dec c
        dec c
        ld b,152
gc1:    ld e,4
gc2:    call setpix
        inc c
        dec e
        jr nz,gc2
        dec c
        dec c
        dec c
        dec c
        inc b
        ld a,b
        cp 155
        jr nz,gc1
        ; mastil
        ld a,(PHX)
        ld c,a
        ld b,80
gp1:    call setpix
        inc b
        ld a,b
        cp 152
        jr nz,gp1
        ; banderin triangular
        ld b,80
        ld e,0
gp2:    ld a,e
        cp 10
        jr c,gp3
        ld a,19
        sub e
gp3:    add a,a
        add a,2
        ld d,a
        ld a,(PHX)
        ld c,a
gp4:    inc c
        jr z,gp5
        call setpix
        dec d
        jr nz,gp4
gp5:    inc b
        inc e
        ld a,e
        cp 20
        jr nz,gp2
        ; colores: mastil negro, banderin rojo
        ld a,(PHX)
        rrca
        rrca
        rrca
        and 31
        ld c,a
        ld b,10
ga1:    ld a,b
        call attrad
        ld (hl),104
        inc b
        ld a,b
        cp 19
        jr nz,ga1
        ld b,10
ga2:    ld a,b
        call attrad
        ld e,4
ga3:    ld (hl),106
        ld a,l
        and 31
        cp 31
        jr z,ga4
        inc l
        dec e
        jr nz,ga3
ga4:    inc b
        ld a,b
        cp 13
        jr nz,ga2
        ret

; Nube de E columnas (E >= 2) con la parte de arriba en B fila, C columna
drawcloud:
        ld a,T_CL1
        call cl2
dcl:    inc c
        dec e
        ld a,e
        cp 1
        jr z,dcr
        ld a,T_CL2
        call cl2
        jr dcl
dcr:    ld a,T_CL3
cl2:    call ptile
        inc b
        add a,3
        call ptile
        dec b
        ret

; =====================================================================
;  Datos
; =====================================================================
TANG    DB "ANGULO ",0
TBLK10  DB "          ",0
TBLK3   DB "   ",0
TZERO   DB " 0 ",0

; Velocidad (8.8) para cada punto de la barra: 1040 * raiz(p/32),
; asi la distancia crece en proporcion a la fuerza
VTAB    DW 0,184,260,318,368,411,450,486,520,552,581,610,637,663,688,712
        DW 735,758,780,801,822,842,862,882,901,919,937,955,973,990,1007,1024,1040
; coseno y seno * 256 de 10, 15, ... 60 grados
COSTAB  DB 252,247,241,232,222,210,196,181,165,147,128
SINTAB  DB 44,66,88,108,128,147,165,181,196,210,222
; 4 puntos de mira (dx, dy) por angulo
DOTS    DB 6,1,11,2,16,3,21,4
        DB 6,2,11,3,15,4,20,5
        DB 6,2,10,4,15,5,20,7
        DB 5,3,10,5,15,7,19,9
        DB 5,3,10,5,14,8,18,10
        DB 5,3,9,6,13,9,17,12
        DB 5,4,8,7,12,10,16,13
        DB 4,4,8,8,11,11,15,15
        DB 4,5,7,8,10,12,13,16
        DB 3,5,6,9,9,13,12,17
        DB 3,5,6,10,8,14,11,18
; rozamiento al rodar por terreno (calle, hierba alta, bunker, lago, green)
FRIC    DB 5,14,255,0,3
; baldosas de las filas 19-21 por terreno
TTAB    DB T_FW,T_SOIL,T_SOIL
        DB T_RO,T_SOIL,T_SOIL
        DB T_BU,T_BU2,T_SOIL
        DB T_LA,T_LA2,T_LA2
        DB T_GR,T_SOIL,T_SOIL
; colores de la barra de fuerza: verde, amarillo, rojo
BARCOL  DB 68,68,68,68,68,68,70,70,70,70,70,66,66,66,66,66
DBLT    DB $00,$03,$0C,$0F,$30,$33,$3C,$3F,$C0,$C3,$CC,$CF,$F0,$F3,$FC,$FF
; GDU A-P: golfista, bandera, arbol redondo, alamo y nube
UDGLIST DB T_G0T,T_G0B,T_FLAG,T_POLE,T_RT,T_RM,T_RB,T_PT,T_PM,T_PB
        DB T_CL1,T_CL2,T_CL3,T_CL4,T_CL5,T_CL6,$FF

; ----- Baldosas: numero, color (atributo) y dibujo -----
T_SKY   EQU 0
T_CL1   EQU 1
T_CL2   EQU 2
T_CL3   EQU 3
T_CL4   EQU 4
T_CL5   EQU 5
T_CL6   EQU 6
T_PT    EQU 7
T_PM    EQU 8
T_PB    EQU 9
T_RT    EQU 10
T_RM    EQU 11
T_RB    EQU 12
T_FLAG  EQU 13
T_POLE  EQU 14
T_TUFT  EQU 15
T_FENT  EQU 16
T_FENB  EQU 17
T_FW    EQU 18
T_SOIL  EQU 19
T_RO    EQU 20
T_BU    EQU 21
T_BU2   EQU 22
T_LA    EQU 23
T_LA2   EQU 24
T_GR    EQU 25
T_CUP   EQU 26
T_G0T   EQU 27
T_G0B   EQU 28
T_BAR0  EQU 35
T_BAR1  EQU 36
T_BAR2  EQU 37
T_DEG   EQU 38
T_ARL   EQU 39
T_ARR   EQU 40

TATTR   DB 111                  ; cielo
        DB 111,111,111,111,111,111 ; nube
        DB 108,108,104          ; alamo
        DB 108,108,104          ; arbol redondo
        DB 106,104              ; bandera, mastil
        DB 108                  ; hierba alta (matas)
        DB 106,106              ; estaca de fuera de limites
        DB 96,32,96             ; calle, tierra, hierba alta
        DB 112,48               ; bunker
        DB 79,13                ; lago
        DB 96,96                ; green, agujero
        DB 106,105,106,105,106,105,106,105 ; golfista (4 posturas)
        DB 71,71,71             ; barra
        DB 71,71,71             ; grado, flechas

TILES   DB 0,0,0,0,0,0,0,0                       ; 0 cielo
        DB 0,0,3,15,31,63,127,127                ; 1 nube arriba izq
        DB 0,60,126,255,255,255,255,255          ; 2 nube arriba centro
        DB 0,0,192,240,248,252,254,254           ; 3 nube arriba der
        DB 127,255,255,127,63,15,0,0             ; 4 nube abajo izq
        DB 255,255,255,255,255,255,0,0           ; 5 nube abajo centro
        DB 254,255,255,254,252,240,0,0           ; 6 nube abajo der
        DB 24,60,60,126,126,126,126,255          ; 7 alamo arriba
        DB 255,255,126,126,126,60,24,24          ; 8 alamo centro
        DB 24,24,24,24,24,24,24,60               ; 9 tronco
        DB 0,60,126,255,223,255,251,255          ; 10 copa arriba
        DB 255,247,255,126,60,24,24,24           ; 11 copa abajo
        DB 24,24,24,24,24,24,24,60               ; 12 tronco
        DB 24,30,31,30,24,16,16,16               ; 13 bandera
        DB 16,16,16,16,16,16,16,16               ; 14 mastil
        DB 0,0,0,8,74,42,173,255                 ; 15 matas
        DB 0,0,24,60,24,24,24,24                 ; 16 estaca arriba
        DB 24,24,24,24,24,24,24,60               ; 17 estaca abajo
        DB 0,34,0,136,0,34,0,136                 ; 18 calle
        DB 136,0,34,0,136,0,34,0                 ; 19 tierra
        DB 146,73,36,146,73,36,146,73            ; 20 hierba alta
        DB 0,34,0,136,0,34,0,136                 ; 21 bunker
        DB 68,0,17,0,68,0,17,0                   ; 22 arena
        DB 0,96,146,12,0,6,73,48                 ; 23 agua
        DB 0,24,36,0,0,129,66,0                  ; 24 agua honda
        DB 0,0,0,0,0,0,0,0                       ; 25 green
        DB 60,60,24,0,0,0,0,0                    ; 26 agujero
        ; golfista: arriba y abajo de cada postura
        DB 24,60,24,16,60,60,60,60               ; 27 preparado
        DB 60,42,42,74,73,73,73,207              ; 28
        DB 152,188,88,80,124,60,60,60            ; 29 palo arriba
        DB 56,40,40,72,72,72,72,204              ; 30
        DB 26,62,28,20,60,62,60,60               ; 31 final del golpe
        DB 56,40,40,72,72,72,72,204              ; 32
        DB 24,60,24,16,60,60,60,60               ; 33 putt atras
        DB 60,44,44,76,76,76,76,206              ; 34
        DB 0,255,0,0,0,0,255,0                   ; 35 barra vacia
        DB 0,255,240,240,240,240,255,0           ; 36 barra media
        DB 0,255,255,255,255,255,255,0           ; 37 barra llena
        DB 48,72,72,48,0,0,0,0                   ; 38 grado
        DB 0,16,48,126,48,16,0,0                 ; 39 flecha izquierda
        DB 0,8,12,126,12,8,0,0                   ; 40 flecha derecha

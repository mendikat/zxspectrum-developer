; =====================================================================
;  SUMMIT - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Juego de plataformas original para ZX Spectrum 48K (funciona igual en
;  un 128K). Se usa desde SUMMIT.BAS, que lo guarda en sus lineas "REM >"
;  (4 caracteres por cada 3 bytes) y lo copia a 45056.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    45056  prepara tablas, mascaras y el generador de numeros al azar
;    45059  juega una partida completa; devuelve en BC los puntos / 10
;    45062  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;    45064  dibuja la portada
;    45067  1 = leer tambien el joystick Kempston (lo escribe BASIC)
;    45068  montana en la que empieza la partida (1-6; normalmente 1)
;    45069  1 = los peligros no matan (truco para practicar)
;    45070  musica de la presentacion; vuelve antes si se pulsa una tecla
;    45073  dibuja los personajes de la pantalla de instrucciones
;    45076  1 = vidas infinitas (truco para practicar)
;    45077  1 = sin musica durante la partida (quedan los efectos)
;    45078  pantalla en la que empieza la partida (1-3; normalmente 1)
;    45079  puntos / 10 con los que empieza (2 bytes; normalmente 0)
;
;  La historia: un alpinista quiere coronar seis cumbres. Cada una tiene
;  tres pantallas; en la ultima espera la bandera.
;    1 BOSQUES ARTICOS  media montana, de dia: rios, jabalies y osos
;    2 LAS AGUJAS       escalada, de dia: cuerdas, piedras y aguilas
;    3 PICO DEL TRUENO  media montana, de noche: lobos y rayos
;    4 CUMBRE BLANCA    invernal, de dia: hielo, aludes y el yeti
;    5 PARED NEGRA      escalada nocturna: murcielagos y cuerdas
;    6 TECHO DEL MUNDO  invernal, de noche y con tormenta: de todo
;  Despues de la sexta se vuelve a empezar con menos tiempo y los peligros
;  mas seguidos.
;
;  Pantalla: filas 0 y 1 marcador, filas 2 a 23 juego. El fondo se guarda
;  entero en BGSCR/BGATT: para borrar un personaje se copia su rectangulo
;  desde ahi. Los dibujos llevan mascara (se calcula al arrancar: todo lo
;  que hay entre el primer y el ultimo punto de cada fila, mas un punto a
;  cada lado), asi se ven bien por delante de los arboles y los montes.
;  El juego avanza a 25 pasos por segundo (uno cada dos interrupciones).
;
;  Los graficos estan en binario al final y las pantallas, comprimidas,
;  con su plano en los comentarios.
; =====================================================================

MASKS   EQU $DB80       ; mascaras, en el mismo orden que los dibujos
WLIST   EQU $DB00       ; celdas de agua que se mueven (2 bytes cada una)
ENTS    EQU $E000       ; personajes: NENT x 16 bytes (el 0 es el alpinista)
NENT    EQU 10
VARS    EQU $E0A0
REVT    EQU $E100       ; tabla de bytes al reves
MAP     EQU $E200       ; numero de caracter de cada celda (24 x 32)
BGATT   EQU $E500       ; copia de los atributos del fondo
BGSCR   EQU $E800       ; copia de los pixeles del fondo
BGHI    EQU $A8         ; BGSCR - $4000 (byte alto)
BGAHI   EQU $8D         ; BGATT - $5800 (byte alto)

; Campos de un personaje (IX)
ET      EQU 0           ; tipo (0 libre)
EPX      EQU 1           ; x (pixel izquierdo)
EPY      EQU 2           ; y (pixel de arriba)
EMIN    EQU 3           ; limites del paseo, o punto de salida
EMAX    EQU 4
EDIR    EQU 5           ; bit 0 dibujo hacia la izquierda, bit 1 rueda a la izq.
ETM     EQU 6           ; contador
EST     EQU 7           ; estado (0 = esperando)
ESP     EQU 8           ; dibujo (2 bytes; byte alto 0 = no se ve)
ECOL    EQU 10          ; tinta
ODX     EQU 11          ; donde se dibujo la ultima vez
ODY     EQU 12
ODW     EQU 13          ; celdas de ancho
ODH     EQU 14          ; filas (0 = no esta dibujado)
EPAR    EQU 15          ; velocidad, altura o espera

HX      EQU ENTS+EPX
HY      EQU ENTS+EPY

; Variables (se borran al empezar la partida las que hacen falta)
keys    EQU VARS        ; teclas pulsadas
kprev   EQU VARS+1
kedge   EQU VARS+2      ; teclas recien pulsadas
hst     EQU VARS+3      ; alpinista: 0 en el suelo, 1 en el aire, 2 cuerda
hji     EQU VARS+4      ; paso del salto
hfall   EQU VARS+5      ; pixeles que lleva cayendo
hslide  EQU VARS+6      ; pasos que le quedan resbalando
hcrum   EQU VARS+7      ; pasos que lleva sobre un puente fragil
hride   EQU VARS+8      ; tronco en el que va (2 bytes, 0 ninguno)
hmov    EQU VARS+10     ; 1 = se ha movido en este paso
gev     EQU VARS+11     ; 1 otra pantalla, 2 muere, 3 bandera
hground EQU VARS+12     ; clase del suelo que pisa
hsdir   EQU VARS+13     ; hacia donde resbala
hend    EQU VARS+14
lives   EQU VARS+14
score   EQU VARS+15     ; puntos / 10
nextl   EQU VARS+17     ; puntos / 10 de la siguiente vida
level   EQU VARS+19     ; 0 a 5
screen  EQU VARS+20     ; 0 a 2
round   EQU VARS+21
time    EQU VARS+22     ; 2 bytes
tdiv    EQU VARS+24
theme   EQU VARS+25
flags   EQU VARS+26     ; bit 0 noche, 1 lluvia, 2 nieve, 3 se sale por arriba
sky     EQU VARS+27
lastf   EQU VARS+28
sfxp    EQU VARS+29
bcol    EQU VARS+31     ; color del borde (relampago)
wcnt    EQU VARS+32     ; celdas de agua
pattr   EQU VARS+33
tick    EQU VARS+34
rseed   EQU VARS+35
smir    EQU VARS+37
swid    EQU VARS+38
shgt    EQU VARS+39
sxy     EQU VARS+40
sclip   EQU VARS+42
pcol    EQU VARS+43
tyi     EQU VARS+44
mmw     EQU VARS+46
lagc    EQU VARS+47     ; pasos que han llegado tarde (para probar)
flk     EQU VARS+48     ; copos o gotas: 8 x (x, y)
NFLK    EQU 8

; Teclas
KR      EQU 1
KL      EQU 2
KD      EQU 4
KU      EQU 8
KJ      EQU 16
KP      EQU 32
KQ      EQU 64

; Clases de las celdas
CSOL    EQU 1           ; cierra el paso
CSTD    EQU 2           ; se puede pisar
CCLB    EQU 4           ; cuerda
CDIE    EQU 8           ; mata
CCRU    EQU 16          ; se rompe
CITM    EQU 32          ; se coge
CICE    EQU 64          ; resbala

TFLAG   EQU 13
TBOLT   EQU 12
TLOG    EQU 5

NOJ     EQU 13          ; paso del salto en el que empieza a caer
FALLMX  EQU 60          ; caer mas pixeles que estos mata
TIMEMX  EQU 300

        ORG 45056
        jp setup
        jp game
hiscore: dw 0
        jp cover
kempf:  db 0
startl: db 1
invul:  db 0
        jp tmusic
        jp instr
inflv:  db 0
nomus:  db 0
starts: db 1
startp: dw 0

; ---------------------------------------------------------------------
;  Preparacion
; ---------------------------------------------------------------------
setup:  ld a,r
        ld l,a
        ld h,$5B
        ld (rseed),hl
        xor a
        ld (bcol),a
        ld h,a
        ld l,a
        ld (sfxp),hl
        ld a,192
        ld (sclip),a
        ld hl,REVT
su1:    ld a,l
        ld b,8
su2:    rrca
        rl c
        djnz su2
        ld (hl),c
        inc l
        jr nz,su1
; Mascaras: para cada fila, relleno entre el primer y el ultimo punto
        ld hl,s_std
mm1:    ld a,(hl)
        or a
        ret z
        ld (mmw),a
        inc hl
        ld b,(hl)
        inc hl
mm2:    push bc
        push hl
        ld de,MASKS-s_std
        ex de,hl
        add hl,de
        ex de,hl
        ld a,(mmw)
        ld b,a
        ld c,0
mm3:    ld a,(hl)
        push bc
        ld c,a
        ld b,7
mm3a:   srl c
        or c
        djnz mm3a
        pop bc
        or c
        ld (de),a
        rrca
        sbc a,a
        ld c,a
        inc hl
        inc de
        djnz mm3
        ld a,(mmw)
        ld b,a
        ld c,0
mm4:    dec hl
        dec de
        ld a,(hl)
        push bc
        ld c,a
        ld b,7
mm4a:   sla c
        or c
        djnz mm4a
        pop bc
        or c
        ld c,a
        ex de,hl
        and (hl)
        ld (hl),a
        ex de,hl
        ld a,c
        rlca
        sbc a,a
        ld c,a
        djnz mm4
        ex de,hl
        ld a,(mmw)
        ld b,a
        ld c,0
mm5:    ld d,(hl)       ; un punto mas a cada lado
        ld e,0
        ld a,b
        dec a
        jr z,mm6
        inc hl
        ld e,(hl)
        dec hl
mm6:    ld a,d
        rl e
        rla
        or d
        ld e,a
        rr c
        ld a,d
        rra
        or e
        ld (hl),a
        ld c,d
        inc hl
        djnz mm5
        pop hl
        ld a,(mmw)
        ld e,a
        ld d,0
        add hl,de
        pop bc
        djnz mm2
        jr mm1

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

; ---------------------------------------------------------------------
;  Direcciones y textos
; ---------------------------------------------------------------------
; B = y, C = x (pixeles) -> HL en la pantalla
pixad:  ld a,b
        and 7
        or $40
        ld h,a
        ld a,b
        rra
        rra
        rra
        and $18
        or h
        ld h,a
        ld a,b
        rla
        rla
        and $E0
        ld l,a
        ld a,c
        rra
        rra
        rra
        and $1F
        or l
        ld l,a
        ret

; B = fila, C = columna -> HL en la pantalla
celladdr: ld a,b
        and $18
        or $40
        ld h,a
        ld a,b
        rrca
        rrca
        rrca
        and $E0
        or c
        ld l,a
        ret

; B = fila, C = columna -> HL = fila x 32 + columna
celloff: ld a,b
        rrca
        rrca
        rrca
        ld l,a
        and 3
        ld h,a
        ld a,l
        and $E0
        or c
        ld l,a
        ret

; A = caracter, B = fila, C = columna, color en (pattr); C avanza
; DE = dibujo de 8 x 8 (igual que putch)
putgl:  push bc
        push de
        push hl
        jr pc0
putch:  push bc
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
pc0:    call celladdr
        ld b,8
pc1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pc1
        pop hl
        pop de
        pop bc
        push bc
        push hl
        call celloff
        ld a,h
        add a,$58
        ld h,a
        ld a,(pattr)
        ld (hl),a
        pop hl
        pop bc
        inc c
        ret

; HL = texto terminado en 0 (los bytes 1 a 127 son letras; 1-8 cambian la
; tinta, con brillo)
prints: ld a,(hl)
        inc hl
        or a
        ret z
        cp 9
        jr nc,pt1
        dec a
        or $40
        ld (pattr),a
        jr prints
pt1:    call putch
        jr prints

; HL = varios textos: fila, columna, texto...; $FF termina
printm: ld a,(hl)
        cp $FF
        ret z
        ld b,a
        inc hl
        ld c,(hl)
        inc hl
        call prints
        jr printm

; HL = numero -> 5, 3 o 2 cifras
pnum5:  ld de,10000
        call pdig
        ld de,1000
        call pdig
pnum3:  ld de,100
        call pdig
pnum2:  ld de,10
        call pdig
pnum1:  ld a,l
        add a,'0'
        jr putch
pdig:   ld a,'0'-1
pd1:    inc a
        or a
        sbc hl,de
        jr nc,pd1
        add hl,de
        jr putch

; Borra la pantalla entera, en negro
cls:    ld hl,$4000
        ld de,$4001
        ld bc,6911
        ld (hl),0
        ldir
; Y el fondo, para poder usar los dibujos sueltos
clsbg:  ld hl,BGATT
        ld de,BGATT+1
        ld bc,767
        ld (hl),0
        ldir
        ret

; Letras muy grandes: HL = texto, B = fila, C = columna. Cada punto de la
; letra de la ROM ocupa 4 x 4 pixeles; los colores cambian con la fila
bigtx:  ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        push bc
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,$3C00
        add hl,de
        ex de,hl
        ld a,b
        add a,a
        add a,a
        add a,a
        ld b,a
        ld a,8
bt1:    push af
        ld a,(de)
        inc de
        push de
        ld d,a
        push bc
        ld a,c
        add a,a
        add a,a
        add a,a
        ld c,a
        call pixad
        ld b,4
bt2:    xor a
        rl d
        jr nc,bt3
        or $F0
bt3:    rl d
        jr nc,bt4
        or $0F
bt4:    push hl
        ld c,4
bt5:    ld (hl),a
        inc h
        dec c
        jr nz,bt5
        pop hl
        inc l
        djnz bt2
        pop bc
        ld a,b
        add a,4
        ld b,a
        pop de
        pop af
        dec a
        jr nz,bt1
        pop bc
        push bc
        call celloff
        ld de,$5800
        add hl,de
        ld de,bigcol
bt6:    ld a,(de)
        inc de
        or a
        jr z,bt7
        ld b,4
bt8:    ld (hl),a
        inc l
        djnz bt8
        push de
        ld de,28
        add hl,de
        pop de
        jr bt6
bt7:    pop bc
        ld a,c
        add a,4
        ld c,a
        pop hl
        jr bigtx
bigcol: db $47,$45,$45,$41,0

; ---------------------------------------------------------------------
;  Celdas del decorado
; ---------------------------------------------------------------------
; A = caracter del decorado, B = fila, C = columna: lo pone en el mapa, en
; el fondo y en la pantalla. Conserva BC, DE y HL
putcell: push bc
        push de
        push hl
        ld e,a
        call celloff
        ld a,h
        add a,MAP/256
        ld h,a
        ld (hl),e
        sub MAP/256
        ld h,a
        push hl         ; fila x 32 + columna
        push bc
        ld d,0
        ld a,e
        dec a
        cp 3
        jr c,pu2
        ld hl,tattr     ; caracteres comunes
        add hl,de
        ld a,(flags)
        rra
        jr nc,pu1
        ld bc,31
        add hl,bc
pu1:    ld a,e
        add a,8
        cp 8
        jr nz,pu4
        ld a,39         ; el vacio va al final
        jr pu4
pu2:    ld a,(theme)    ; 1, 2 y 3 dependen del terreno
        ld b,a
        add a,a
        add a,b
        add a,a
        add a,e
        ld c,a
        ld a,(flags)
        rra
        jr nc,pu3
        inc c
        inc c
        inc c
pu3:    ld b,0
        ld hl,thattr-1
        add hl,bc
        ld a,(theme)
        add a,a
        add a,a
        ld d,a
        ld a,e
        cp 3
        jr z,pu3b
        dec a
        jr z,pu3b
        call rnd        ; la tierra tiene dos dibujos
        and 3
        ld a,2
        jr z,pu3b
        dec a
pu3b:   add a,d
pu4:    ld e,a
        ld d,0
        ld a,(hl)       ; color; bit 7: papel del cielo
        or a
        jp p,pu5
        and 7
        ld c,a
        ld a,(sky)
        and $78
        or c
pu5:    ld hl,tgfx
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de
        ex de,hl
        pop bc
        pop hl
        push af
        ld a,h
        add a,$58
        ld h,a
        pop af
        ld (hl),a
        push af
        ld a,h
        add a,BGAHI
        ld h,a
        pop af
        ld (hl),a
        call celladdr
        ld b,8
pu8:    ld a,(de)
        ld (hl),a
        ld c,a
        ld a,h
        add a,BGHI
        ld h,a
        ld (hl),c
        sub BGHI-1
        ld h,a
        inc de
        djnz pu8
        pop hl
        pop de
        pop bc
        ret

; HL = plano comprimido. Cada byte: caracter (5 bits) y veces - 1 (3 bits);
; 31 seguido de n son n celdas que no se tocan
unpack: ld bc,$0200
un1:    ld a,(hl)
        inc hl
        cp 31
        jr nz,un2
        ld e,(hl)
        inc hl
        ld d,0
        jr un3
un2:    ld d,a
        rlca
        rlca
        rlca
        and 7
        inc a
        ld e,a
        ld a,d
        and 31
        ld d,a
un3:    ld a,d
        or a
        call nz,putcell
        inc c
        bit 5,c
        jr z,un4
        ld c,0
        inc b
un4:    dec e
        jr nz,un3
        ld a,b
        cp 24
        jr c,un1
        ret

; B = y, C = x (pixeles) -> A = clase de la celda (y Z si es 0), HL = su
; sitio en el mapa. Conserva BC
cellc:  ld a,b
        cp 192
        jr nc,cc1
        and $F8
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld a,c
        rrca
        rrca
        rrca
        and $1F
        or l
        ld l,a
        ld a,h
        add a,MAP/256
        ld h,a
        ld a,(hl)
        add a,class&255
        ld e,a
        ld a,class/256
        adc a,0
        ld d,a
        ld a,(de)
        or a
        ret
cc1:    xor a
        ret

; ---------------------------------------------------------------------
;  Construye la pantalla del juego
; ---------------------------------------------------------------------
build:  ld a,(level)
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld a,(screen)
        add a,e
buildn: add a,a
        ld e,a
        ld d,0
        ld hl,scrtab
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        push de
        ld hl,ENTS      ; nadie
        ld de,ENTS+1
        ld bc,159
        ld (hl),0
        ldir
        ld hl,MAP
        ld de,MAP+1
        ld bc,767
        ld (hl),0
        ldir
        ld hl,hst       ; variables de la pantalla
        ld b,hend-hst
        xor a
        ld (wcnt),a
        ld (bcol),a
bu1:    ld (hl),a
        inc hl
        djnz bu1
        pop hl
        ld de,theme     ; terreno, marcas y color del cielo
        ldi
        ldi
        ldi
        push hl
        ld a,(sky)      ; todo vacio
        ld hl,$5840
        ld de,$5841
        ld bc,703
        ld (hl),a
        ldir
        ld hl,BGATT
        ld de,BGATT+1
        ld bc,767
        ld (hl),a
        ldir
        ld hl,BGSCR
        ld de,BGSCR+1
        ld bc,6143
        ld (hl),0
        ldir
        ld b,22
bu2:    ld a,b
        inc a
        push bc
        ld b,a
        ld c,0
        call celladdr
        ld c,8
bu3:    push hl
        ld b,32
        xor a
bu4:    ld (hl),a
        inc l
        djnz bu4
        pop hl
        inc h
        dec c
        jr nz,bu3
        pop bc
        djnz bu2
        pop hl
        ld a,(hl)       ; fondo
        inc hl
        push hl
        add a,a
        ld e,a
        ld d,0
        ld hl,baktab
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call unpack
        ; (en el mapa, los caracteres del fondo son de clase 0)
        pop hl
        ld ix,ENTS      ; el alpinista
        ld a,(hl)
        inc hl
        ld (ix+EPX),a
        ld a,(hl)
        inc hl
        ld (ix+EPY),a
        ld de,s_std
        ld (ix+ESP),e
        ld (ix+ESP+1),d
        ld a,(flags)
        rra
        ld a,6          ; amarillo de noche, rojo de dia
        jr c,bu5
        ld a,2
bu5:    ld (ix+ECOL),a
        call unpack
        ld de,16        ; los demas
bu6:    ld a,(hl)
        inc hl
        or a
        jr z,bu8
        add ix,de
        ld (ix+ET),a
        ld a,(hl)
        inc hl
        ld (ix+EPX),a
        ld a,(hl)
        inc hl
        ld (ix+EPY),a
        ld a,(hl)
        inc hl
        ld (ix+EMIN),a
        ld a,(hl)
        inc hl
        ld (ix+EMAX),a
        ld a,(hl)
        inc hl
        ld (ix+EPAR),a
        ld a,(hl)
        inc hl
        ld (ix+EDIR),a
        ld a,(hl)
        inc hl
        ld (ix+ETM),a
        push hl
        call tyinfo
        inc hl
        inc hl
        ld a,(hl)
        ld (ix+ESP),a
        inc hl
        ld a,(hl)
        ld (ix+ESP+1),a
        inc hl
        inc hl
        ld a,(flags)
        rra
        jr nc,bu7
        inc hl
bu7:    ld a,(hl)
        ld (ix+ECOL),a
        pop hl
        ld de,16
        jr bu6
bu8:    ld hl,MAP+64    ; apunta las celdas de agua
        ld bc,704
        ld de,WLIST
bu9:    ld a,(hl)
        cp 6
        jr nz,bu10
        push hl
        push bc
        ld a,h
        sub MAP/256
        ld b,a          ; tercio de la pantalla
        add a,a
        add a,a
        add a,a
        or $40
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),a
        inc hl
        ex de,hl
        ld hl,wcnt
        inc (hl)
        pop bc
        pop hl
bu10:   inc hl
        dec bc
        ld a,b
        or c
        jr nz,bu9
        ld hl,flk       ; copos
        ld b,NFLK
bu11:   call rnd
        ld (hl),a
        inc hl
        call rnd
        and 127
        add a,32
        ld (hl),a
        inc hl
        djnz bu11
        ret

; IX -> HL = ficha de su tipo
tyinfo: ld a,(ix+ET)
        dec a
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        ld de,types
        add hl,de
        ret

; Fichas: rutina, primer dibujo, bytes de cada dibujo, tinta de dia y de
; noche, zona que mata (x, ancho, y, alto; ancho 0 = ninguna), relleno
types:  dw upwalk,s_bear
        db 50,0,7,4,17,4,12,0           ; 1 oso
        dw upwalk,s_boar
        db 26,0,3,2,12,2,10,0           ; 2 jabali
        dw upwalk,s_wolf
        db 44,0,5,4,16,3,11,0           ; 3 lobo
        dw upfly,s_eagl
        db 44,0,7,5,14,4,8,0            ; 4 aguila
        dw uplog,s_log
        db 0,2,6,0,0,0,0,0              ; 5 tronco
        dw uprock,s_rock
        db 0,0,7,3,10,2,11,0            ; 6 piedra
        dw uproll,s_ball
        db 0,1,7,3,10,4,11,0            ; 7 bola de nieve
        dw upyeti,s_yeti
        db 74,1,7,5,14,5,19,0           ; 8 yeti
        dw upshot,s_shot
        db 0,1,7,1,6,1,6,0              ; 9 bola del yeti
        dw upava,0
        db 0,0,0,0,0,0,0,0              ; 10 alud
        dw uppuff,s_puff
        db 0,1,7,0,0,0,0,0              ; 11 polvo del alud
        dw upbolt,0
        db 0,0,6,0,0,0,0,0              ; 12 rayo
        dw upflag,s_flag
        db 34,2,2,0,8,0,16,0            ; 13 bandera
        dw upfly,s_bat
        db 22,0,3,3,10,2,6,0            ; 14 murcielago
        dw uprock,s_icic
        db 0,1,5,1,6,0,14,0             ; 15 carambano

; ---------------------------------------------------------------------
;  Dibujo de los personajes
; ---------------------------------------------------------------------
; HL = dibujo, B = y arriba, C = x, A bit 0 = mirando a la izquierda
sprite: and 1
        ld (smir),a
        ld (sxy),bc
        ld a,(hl)
        ld (swid),a
        inc hl
        ld e,(hl)
        inc hl
        ld a,(sclip)
        sub b
        ret z
        ret c
        cp e
        jr nc,sp1
        ld e,a
sp1:    ld a,e
        ld (shgt),a
        ld a,c          ; cuanto hay que girar cada byte
        and 7
        ld c,a
        ld a,7
        sub c
        ld (rotj+1),a
        ld (rotk+1),a
        ld a,$FF
        inc c
sp2:    dec c
        jr z,sp3
        srl a
        jr sp2
sp3:    ld (mhi+1),a
        ld (mhk+1),a
        cpl
        ld (mlo+1),a
        ld (mlk+1),a
        push hl         ; primero la mascara
        ld de,MASKS-s_std
        add hl,de
        ld a,$2F        ; CPL : AND (HL)
        ld (op1),a
        ld (oq1),a
        ld (op2),a
        ld (oq2),a
        ld a,$A6
        ld (op1+1),a
        ld (oq1+1),a
        ld (op2+1),a
        ld (oq2+1),a
        call pass
        pop hl          ; y luego el dibujo
        xor a           ; NOP : OR (HL)
        ld (op1),a
        ld (oq1),a
        ld (op2),a
        ld (oq2),a
        ld a,$B6
        ld (op1+1),a
        ld (oq1+1),a
        ld (op2+1),a
        ld (oq2+1),a
pass:   ex de,hl
        ld bc,(sxy)
        call pixad
        ld a,(shgt)
        ld b,a
pa1:    push bc
        push hl
        ld a,(swid)
        ld b,a
        ld a,(smir)
        or a
        jr nz,pa4
pa2:    ld a,(de)
        inc de
        or a
        jr z,pa2c
rotk:   jr rok7
        rrca
        rrca
        rrca
        rrca
        rrca
        rrca
        rrca
rok7:   ld c,a
mhk:    and 0
oq1:    cpl
        and (hl)
        ld (hl),a
        ld a,c
mlk:    and 0
        jr z,pa2c
        inc l
oq2:    cpl
        and (hl)
        ld (hl),a
        dec l
pa2c:   inc l
        djnz pa2
pa3:    pop hl
        inc h           ; linea siguiente
        ld a,h
        and 7
        jr nz,pa6
        ld a,l
        add a,32
        ld l,a
        jr c,pa6
        ld a,h
        sub 8
        ld h,a
pa6:    pop bc
        djnz pa1
        ret
pa4:    ld a,e          ; reflejado: la fila del final al principio
        add a,b
        ld e,a
        jr nc,pa4b
        inc d
pa4b:   push de
pa5:    dec de
        ld a,(de)
        or a
        jr z,pa5b
        ld c,h
        ld h,REVT/256
        push hl
        ld l,a
        ld a,(hl)
        pop hl
        ld h,c
        call put
pa5b:   inc l
        djnz pa5
        pop de
        jr pa3
put:
rotj:   jr rot7
        rrca
        rrca
        rrca
        rrca
        rrca
        rrca
        rrca
rot7:   ld c,a
mhi:    and 0
op1:    cpl
        and (hl)
        ld (hl),a
        ld a,c
mlo:    and 0
        ret z
        inc l
op2:    cpl
        and (hl)
        ld (hl),a
        dec l
        ret

; IX: filas y columnas de celdas que ocupa su ultimo dibujo -> HL su primer
; atributo, B filas, C columnas
attrbox: ld a,(ix+ODY)
        ld c,a
        add a,(ix+ODH)
        dec a
        rrca
        rrca
        rrca
        and $1F
        ld b,a
        ld a,c
        rrca
        rrca
        rrca
        and $1F
        ld c,a
        ld a,b
        sub c
        inc a
        push af
        ld b,c
        ld a,(ix+ODX)
        rrca
        rrca
        rrca
        and $1F
        ld c,a
        call celloff
        ld a,h
        add a,$58
        ld h,a
        pop bc
        ld c,(ix+ODW)
        ret

; IX: borra el dibujo copiando el fondo
rest:   ld a,(ix+ODH)
        or a
        ret z
        ex af,af'
        ld a,4
        sub (ix+ODW)
        add a,a
        ld (rsj+1),a
        ld b,(ix+ODY)
        ld c,(ix+ODX)
        call pixad
        ex af,af'
rs1:    ex af,af'
        push hl
        ld d,h
        ld e,l
        ld a,h
        add a,BGHI
        ld h,a
rsj:    jr rs2
        ldi
        ldi
        ldi
        ldi
rs2:    pop hl
        inc h
        ld a,h
        and 7
        jr nz,rs3
        ld a,l
        add a,32
        ld l,a
        jr c,rs3
        ld a,h
        sub 8
        ld h,a
rs3:    ex af,af'
        dec a
        jr nz,rs1
        call attrbox
        ld (ix+ODH),0
rs4:    push bc
        push hl
rs5:    ld a,h
        add a,BGAHI
        ld d,a
        ld e,l
        ld a,(de)
        ld (hl),a
        inc l
        dec c
        jr nz,rs5
        pop hl
        ld bc,32
        add hl,bc
        pop bc
        djnz rs4
        ret

; IX: lo dibuja en su sitio y le da color
drawe:  ld l,(ix+ESP)
        ld h,(ix+ESP+1)
        ld a,h
        or a
        ret z
        ld b,(ix+EPY)
        ld a,b
        cp 16
        ret c
        cp 192
        ret nc
        ld c,(ix+EPX)
        ld (ix+ODX),c
        ld (ix+ODY),b
        ld a,(hl)
        ld (ix+ODW),a
        ld a,c
        and 7
        jr z,dr1
        inc (ix+ODW)
dr1:    ld a,(ix+EDIR)
        call sprite
        ld a,(shgt)
        ld (ix+ODH),a
; IX: pinta de su color las celdas que tienen el papel del cielo
paint:  ld a,(sky)
        and $78
        or (ix+ECOL)
        ld (pcol),a
        call attrbox
dr2:    push bc
        push hl
        ld a,(sky)
        ld b,a
dr3:    ld a,h
        add a,BGAHI
        ld d,a
        ld e,l
        ld a,(de)
        xor b
        and $38
        jr nz,dr4
        ld a,(pcol)
        ld (hl),a
dr4:    inc l
        dec c
        jr nz,dr3
        pop hl
        ld bc,32
        add hl,bc
        pop bc
        djnz dr2
        ret

; Dibuja todo. El alpinista va al final
render: ld ix,ENTS+16
        ld b,NENT-1
re1:    push bc
        ld a,(ix+ET)
        or a
        jr z,re3
        cp TBOLT
        jr nz,re2
        ld a,(ix+EST)
        cp 2
        jr nz,re2
        ld a,(ix+ETM)   ; el rayo entero se dibuja una sola vez
        cp 6
        jr nz,re3
        call rest
        call drawbolt
        jr re3
re2:    call rest
        call drawe
re3:    ld de,16
        add ix,de
        pop bc
        djnz re1
        call flakes
        call water
        ld ix,ENTS
        call rest
        jp drawe

drawbolt: ld a,(ix+EMAX)
        ld (sclip),a
        ld b,24
db1:    push bc
        ld c,(ix+EPX)
        ld hl,s_bolt
        xor a
        call sprite
        pop bc
        ld a,b
        add a,16
        ld b,a
        ld a,(sclip)
        cp b
        jr z,db2
        jr nc,db1
db2:    sub 24
        ld (ix+ODH),a
        ld (ix+ODY),24
        ld a,(ix+EPX)
        ld (ix+ODX),a
        ld (ix+ODW),3
        ld a,192
        ld (sclip),a
        jp paint

; Lluvia (bit 1 de flags) o nieve (bit 2)
flakes: ld a,(flags)
        and 6
        ret z
        ld hl,flk
        ld b,NFLK
fk1:    push bc
        ld c,(hl)
        inc hl
        ld b,(hl)
        push hl
        call pixad      ; borra
        ld a,h
        add a,BGHI
        ld d,a
        ld e,l
        ld a,(de)
        ld (hl),a
        call nextln
        ld a,h
        add a,BGHI
        ld d,a
        ld e,l
        ld a,(de)
        ld (hl),a
        ld a,(flags)
        bit 1,a
        jr nz,fk2
        call rnd        ; copo
        and 2
        dec a
        add a,c
        ld c,a
        ld a,b
        add a,2
        jr fk3
fk2:    dec c           ; gota
        dec c
        ld a,b
        add a,10
fk3:    cp 190
        jr c,fk4
        call rnd
        ld c,a
        ld a,16
fk4:    ld b,a
        pop hl
        ld (hl),b
        dec hl
        ld (hl),c
        inc hl
        push hl
        call pixad
        ld a,c
        and 7
        inc a
        ld b,a
        ld a,1
fk5:    rrca
        djnz fk5
        ld c,a
        or (hl)
        ld (hl),a
        ld a,(flags)
        bit 1,a
        jr z,fk6
        call nextln
        ld a,c
        or (hl)
        ld (hl),a
fk6:    pop hl
        inc hl
        pop bc
        djnz fk1
        ret

nextln: inc h
        ld a,h
        and 7
        ret nz
        ld a,l
        add a,32
        ld l,a
        ret c
        ld a,h
        sub 8
        ld h,a
        ret

; Mueve el agua: gira 3 lineas de cada celda, en la pantalla y en el fondo
water:  ld a,(wcnt)
        or a
        ret z
        ld b,a
        ld a,(tick)
        and 3
        ret nz
        ld hl,WLIST
wa1:    ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,3
wa2:    ld a,d
        add a,BGHI
        ld d,a
        ld a,(de)
        rlca
        ld (de),a
        ex af,af'
        ld a,d
        sub BGHI
        ld d,a
        ex af,af'
        ld (de),a
        inc d
        dec c
        jr nz,wa2
        djnz wa1
        ret

; ---------------------------------------------------------------------
;  Un paso del juego: primero los peligros y luego el alpinista
; ---------------------------------------------------------------------
logic:  ld hl,tick
        inc (hl)
        ld ix,ENTS+16
        ld b,NENT-1
lg1:    push bc
        ld a,(ix+ET)
        or a
        jr z,lg2
        call tyinfo
        ld (tyi),hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        call jphl
        call hitent
lg2:    ld de,16
        add ix,de
        pop bc
        djnz lg1
        call hero
        ld hl,tdiv      ; el tiempo
        dec (hl)
        ret nz
        ld (hl),12
        ld hl,(time)
        dec hl
        ld (time),hl
        ld a,h
        or l
        ret nz
kill:   ld a,(invul)
        or a
        ret nz
kill2:  ld a,(gev)
        or a
        ret nz
        ld a,2
        ld (gev),a
        ret
jphl:   jp (hl)

; IX: toca al alpinista? Su cuerpo va de x+4 a x+11 y de y+3 a y+15
hitent: ld a,(ix+ESP+1)
        or a
        ret z
        ld hl,(tyi)
        ld de,7
        add hl,de
        ld b,(hl)       ; x
        inc hl
        ld c,(hl)       ; ancho
        inc hl
        ld d,(hl)       ; y
        inc hl
        ld e,(hl)       ; alto
        ld a,c
        or a
        ret z
        add a,7
        ld c,a
        ld a,(HX)
        add a,11
        sub (ix+EPX)
        sub b
        cp c
        ret nc
        ld a,e
        add a,12
        ld e,a
        ld a,(HY)
        add a,15
        sub (ix+EPY)
        sub d
        cp e
        ret nc
        ld a,(ix+ET)
        cp TFLAG
        jr nz,kill
        ld a,(hst)      ; la bandera, con los pies en el suelo
        or a
        ret nz
        ld a,3
        ld (gev),a
        ret

; IX: elige el dibujo 1 o el 2 segun el bit de A
frame:  ld hl,(tyi)
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        or a
        jr z,fr1
        ld l,(hl)
        ld h,0
        add hl,de
        ex de,hl
fr1:    ld (ix+ESP),e
        ld (ix+ESP+1),d
        ret
hide:   ld (ix+ESP+1),0
        ret

; Oso, jabali y lobo: pasean entre dos puntos
upwalk: inc (ix+ETM)
walk:   ld b,(ix+EPAR)
        ld a,(ix+EPX)
        bit 0,(ix+EDIR)
        jr nz,uw2
        add a,b
        ld (ix+EPX),a
        cp (ix+EMAX)
        jr c,uw3
        set 0,(ix+EDIR)
        jr uw3
uw2:    sub b
        ld (ix+EPX),a
        cp (ix+EMIN)
        jr z,uw4
        jr nc,uw3
uw4:    res 0,(ix+EDIR)
uw3:    ld a,(ix+ETM)
        and 4
        jr frame

; Tronco: igual, y se lleva al alpinista si va encima
uplog:  ld c,(ix+EPX)
        call upwalk
        ld a,(hride)
        ld b,a
        ld a,ixl
        cp b
        ret nz
        ld a,(ix+EPX)
        sub c
        ld b,a
        ld a,(HX)
        add a,b
        ld (HX),a
        ret

; Aguila y murcielago: van y vienen, y se lanzan sobre el alpinista
upfly:  inc (ix+ETM)
        ld a,(ix+EPX)
        bit 0,(ix+EDIR)
        jr nz,uf1
        add a,2
        cp (ix+EMAX)
        jr c,uf2
        set 0,(ix+EDIR)
        jr uf2
uf1:    sub 2
        cp (ix+EMIN)
        jr z,uf1b
        jr nc,uf2
uf1b:   res 0,(ix+EDIR)
uf2:    ld (ix+EPX),a
        ld a,(ix+EDIR)  ; bits 2-7: pasos que dura la bajada
        rrca
        rrca
        and 63
        ld b,a
        ld a,(ix+EST)
        or a
        jr z,uf4
        dec (ix+EST)
        jr nz,uf2b
        ld (ix+ETM),0
uf2b:   cp b
        jr z,uf3
        jr c,uf3
        inc (ix+EPY)
        inc (ix+EPY)
        jr uf6
uf3:    dec (ix+EPY)
        dec (ix+EPY)
        jr uf6
uf4:    ld a,(ix+ETM)   ; EPAR = pasos entre dos ataques
        cp (ix+EPAR)
        jr c,uf6
        ld a,(HX)
        sub (ix+EPX)
        add a,56
        cp 112
        jr nc,uf6
        ld a,(HY)
        sub (ix+EPY)
        jr c,uf6
        cp 56
        jr c,uf5
        ld a,56
uf5:    and $FE
        jr z,uf6
        ld (ix+EST),a   ; tantos pasos como pixeles: mitad baja, mitad sube
        add a,a
        ld b,a
        ld a,(ix+EDIR)
        and 3
        or b
        ld (ix+EDIR),a
uf6:    jp uw3

; Piedra y carambano: esperan, tiemblan y caen
uprock: ld a,(ix+EST)
        or a
        jr nz,uk1
        call hide
        dec (ix+ETM)
        ret nz
        inc (ix+EST)
        ld (ix+ETM),16
        ld a,(ix+EMIN)
        ld (ix+EPY),a
        xor a
        jp frame
uk1:    dec a
        jr nz,uk2
        ld a,(ix+EPX)
        xor 2
        ld (ix+EPX),a
        dec (ix+ETM)
        ret nz
        inc (ix+EST)
        ld (ix+EMAX),1
        ret
uk2:    inc (ix+ETM)
        bit 0,(ix+ETM)
        jr z,uk3
        ld a,(ix+EMAX)
        cp 6
        jr nc,uk3
        inc (ix+EMAX)
uk3:    ld a,(ix+EPY)
        add a,(ix+EMAX)
        ld (ix+EPY),a
        cp 176
        jr nc,uk4
        add a,14
        ld b,a
        ld a,(ix+EPX)
        add a,4
        ld c,a
        call cellc
        and CSOL
        ret z
        ld hl,fxrock
        call sfxlow
; IX: espera para volver a salir (a partir de la segunda vuelta, la mitad)
uk4:    ld (ix+EST),0
        call rnd
        and 15
        add a,(ix+EPAR)
        ld b,a
        ld a,(round)
        or a
        ld a,b
        jr z,uk5
        srl a
uk5:    ld (ix+ETM),a
        jp hide

; Bola de nieve: sale de (EMIN, EMAX) y rueda cuesta abajo
uproll: ld a,(ix+EST)
        or a
        jr nz,ul1
        call hide
        dec (ix+ETM)
        ret nz
        inc (ix+EST)
        ld a,(ix+EMIN)
        ld (ix+EPX),a
        ld a,(ix+EMAX)
        ld (ix+EPY),a
        xor a
        jp frame
ul1:    inc (ix+ETM)
        ld a,(ix+ETM)
        and 3
        jr nz,ul2
        ld a,(ix+EDIR)  ; da vueltas
        xor 1
        ld (ix+EDIR),a
ul2:    ld b,2
        bit 1,(ix+EDIR)
        jr z,ul3
        ld b,-2
ul3:    ld a,(ix+EPX)
        add a,b
        cp 240
        jp nc,uk4
        ld (ix+EPX),a
        add a,8
        ld c,a
        ld a,(ix+EPY)
        add a,8
        ld b,a
        call cellc      ; se estrella contra una pared?
        and CSOL
        jp nz,uk4
        ld a,(ix+EPY)
        and 7
        jr nz,ul4
        ld a,(ix+EPY)
        add a,16
        ld b,a
        call cellc
        and CSTD
        ret nz
ul4:    ld a,(ix+EPY)
        add a,4
        ld (ix+EPY),a
        cp 176
        jp nc,uk4
        ret

; Yeti: pasea y, si tiene al alpinista a su altura, le tira nieve. La bola
; es el personaje siguiente
upyeti: ld a,(ix+EST)
        or a
        jr z,uy1
        dec (ix+EST)
        ret
uy1:    inc (ix+ETM)
        ld a,(ix+ETM)
        cp 64
        jp c,walk
        ld (ix+ETM),32
        ld a,(HY)
        sub (ix+EPY)
        add a,24
        cp 48
        jp nc,walk
        ld a,(ix+16+EST)
        or a
        jp nz,walk
        ld (ix+ETM),a
        ld (ix+EST),12
        inc (ix+16+EST)
        ld b,0
        ld a,(HX)
        cp (ix+EPX)
        jr nc,uy2
        inc b
uy2:    ld (ix+EDIR),b
        ld (ix+16+EDIR),b
        ld a,(ix+EPX)
        add a,8
        ld (ix+16+EPX),a
        ld a,(ix+EPY)
        add a,12
        ld (ix+16+EPY),a
        ld hl,s_yeti3
        ld (ix+ESP),l
        ld (ix+ESP+1),h
        ld hl,fxthrow
        jp sfxset

upshot: ld a,(ix+EST)
        or a
        jp z,hide
        xor a
        call frame
        ld b,3
        bit 0,(ix+EDIR)
        jr z,us1
        ld b,-3
us1:    ld a,(ix+EPX)
        add a,b
        ld (ix+EPX),a
        cp 246
        ret c
        ld (ix+EST),0
        jp hide

; Rayo: chispas sobre el alpinista durante 22 pasos y luego cae ahi
upbolt: ld a,(ix+EST)
        or a
        jr nz,ub1
        call hide
        dec (ix+ETM)
        ret nz
        inc (ix+EST)
        ld (ix+ETM),22
        ld hl,s_sprk
        ld (ix+ESP),l
        ld (ix+ESP+1),h
        ld (ix+EPY),24
        ld a,(HX)
        ld (ix+EPX),a
        add a,8         ; hasta donde llega: el primer suelo
        ld c,a
        ld b,40
ub0:    call cellc
        and CSTD
        jr nz,ub0b
        ld a,b
        add a,8
        ld b,a
        cp 192
        jr c,ub0
ub0b:   ld (ix+EMAX),b
        ret
ub1:    dec a
        jr nz,ub2
        ld a,(ix+EDIR)
        xor 1
        ld (ix+EDIR),a
        dec (ix+ETM)
        ret nz
        ld (ix+ETM),6
        inc (ix+EST)
        ld a,7
        ld (bcol),a
        ld hl,fxthun
        jp sfxset
ub2:    xor a
        ld (bcol),a
        ld a,(HX)
        sub (ix+EPX)
        add a,9
        cp 19
        jr nc,ub3
        ld a,(HY)
        cp (ix+EMAX)
        call c,kill
ub3:    dec (ix+ETM)
        ret nz
        jp uk4

; Alud: un frente de nieve que entierra la pantalla de izquierda a derecha
upava:  ld hl,fxrumb
        ld a,(ix+EST)
        or a
        jr nz,uv1
        ld a,(ix+ETM)
        and 7
        call z,sfxlow
        dec (ix+ETM)
        ret nz
        inc (ix+EST)
        ret
uv1:    call sfxlow
        ld a,(ix+EPX)
        cp 248
        ret nc
        ld b,a
        ld a,(tick)     ; avanza 3 pixeles cada 2 pasos
        and 1
        inc a
        add a,b
        ld (ix+EPX),a
        ld b,a
        ld a,(HX)
        add a,7
        cp b
        call c,kill
        ld a,(ix+EPX)    ; ha tapado otra columna entera?
        rrca
        rrca
        rrca
        and 31
        ld c,(ix+EMIN)
        cp c
        ret z
        inc (ix+EMIN)
        ld b,23
uv2:    ld a,30
        call putcell
        dec b
        ld a,b
        dec a
        jr nz,uv2
        ret
; El polvo va saltando delante (el alud es siempre el personaje 1)
uppuff: ld a,(ENTS+16+EST)
        or a
        jp z,hide
        xor a
        call frame
        ld a,(ENTS+16+EPX)
        cp 236
        jp nc,hide
        ld b,a
        call rnd
        and 7
        add a,b
        sub 6
        jr nc,uq1
        xor a
uq1:    ld (ix+EPX),a
        call rnd
        and 15
        add a,(ix+EPAR)
        ld (ix+EPY),a
        call rnd
        ld (ix+EDIR),a
        ret

upflag: ld a,(tick)
        and 8
        jp frame

; ---------------------------------------------------------------------
;  El alpinista
; ---------------------------------------------------------------------
; Lo que sube (-) o baja (+) en cada paso del salto: 26 pixeles de alto
jumpt:  db -4,-4,-3,-3,-3,-2,-2,-2,-1,-1,-1,0,0
        db 1,1,2,2,3,3,4
JLAST   EQU 19

hero:   ld a,(gev)
        or a
        ret nz
        ld (hmov),a
        ld a,(hst)
        cp 2
        jp z,climb
        ld a,(keys)     ; andar (tambien en el aire)
        and KR+KL
        jr z,hr2
        cp KR+KL
        jr z,hr2
        ld (hsdir),a
        ld hl,hslide
        ld (hl),10
        jr hr3
hr2:    ld a,(hst)      ; en el hielo se resbala
        or a
        jp nz,hr9
        ld a,(hground)
        and CICE
        jp z,hr9
        ld hl,hslide
        ld a,(hl)
        or a
        jp z,hr9
        dec (hl)
        ld a,(hsdir)
hr3:    ld hl,ENTS+EDIR
        rra
        jr c,hright
        ld (hl),1
        ld a,(HX)
        sub 2
        jr c,hr9
        ld e,a
        add a,4
        jr hr5
hright: ld (hl),0
        ld a,(HX)
        add a,2
        cp 241
        jr c,hr4
        ld a,(screen)   ; sale por la derecha
        cp 2
        jr z,hr9
        ld a,(flags)
        bit 3,a
        jr nz,hr9
        ld a,1
        ld (gev),a
        ret
hr4:    ld e,a
        add a,11
hr5:    ld c,a          ; C = x del lado que avanza, E = x nueva
        ld a,e
        ld (tmpx),a
        ld a,(HY)
        add a,2
        call wall
        jr nz,hr9
        ld a,(HY)
        add a,8
        call wall
        jr nz,hr9
        ld a,(HY)
        add a,15
        call wall
        jr z,hr8
        ld a,(hst)      ; escalon de una celda: lo sube andando
        or a
        jr nz,hr9
        ld a,(HY)
        cp 26
        jr c,hr9
        sub 6
        call wall
        jr nz,hr9
        ld a,(HY)
        sub 8
        ld (HY),a
hr8:    ld a,(tmpx)
        ld (HX),a
        ld a,1
        ld (hmov),a
hr9:    ld a,(hst)
        or a
        jp nz,hair

; --- En el suelo ---
        ld a,(hride)
        or a
        jr z,hg1
        push ix
        ld ix,(hride)
        call onlog
        ld a,(ix+EPY)
        pop ix
        jr nc,hg0
        sub 16
        ld (HY),a
        ld a,CSTD
        ld (hground),a
        jr hg5
hg0:    xor a
        ld (hride),a
hg1:    call under
        ld (hground),a
        and CSTD
        jr nz,hg2
        ld a,1          ; no hay suelo
        ld (hst),a
        ld a,NOJ
        ld (hji),a
        xor a
        ld (hfall),a
        jr hair
hg2:    ld hl,hcrum
        ld a,(hground)
        and CCRU
        jr nz,hg3
        ld (hl),a
        jr hg5
hg3:    inc (hl)        ; el puente aguanta 9 pasos
        ld a,(hl)
        cp 9
        jr c,hg5
        ld (hl),5
        ld hl,fxcrum
        call sfxlow
        ld a,(HX)
        add a,4
        call crumb
        ld a,(HX)
        add a,11
        call crumb
hg5:    ld a,(keys)
        bit 3,a
        jr z,hg6
        call grab
        jp c,hpose
hg6:    ld a,(keys)
        bit 2,a
        jr z,hg7
        ld a,(HY)       ; baja por la cuerda que tiene a los pies
        add a,16
        call ropeat
        jr nc,hg7
        ld a,(HY)
        add a,2
        ld (HY),a
        jp hpose
hg7:    ld a,(kedge)
        and KJ
        jp z,hpose
jump:   ld a,1
        ld (hst),a
        xor a
        ld (hji),a
        ld (hfall),a
        ld (hride),a
        ld (hcrum),a
        ld hl,fxjump
        call sfxset
        jp hpose

; --- En el aire ---
hair:   ld hl,hji
        ld e,(hl)
        ld d,0
        ld a,e
        cp JLAST
        jr nc,ha1
        inc (hl)
ha1:    ld hl,jumpt
        add hl,de
        ld a,(hl)
        or a
        jr z,ha9
        jp p,ha4
        ld hl,HY        ; sube
        add a,(hl)
        cp 16
        jr nc,ha2
        ld a,16
ha2:    ld (tmpx),a
        inc a
        ld b,a
        ld a,(HX)
        add a,4
        ld c,a
        call cellc
        and CSOL
        jr nz,ha3
        ld a,c
        add a,7
        ld c,a
        call cellc
        and CSOL
        jr nz,ha3
        ld a,(tmpx)
        ld (HY),a
        jr ha9
ha3:    ld a,NOJ        ; da con la cabeza
        ld (hji),a
        jr ha9
ha4:    ld b,a          ; baja, de pixel en pixel
ha5:    push bc
        ld hl,hfall
        inc (hl)
        ld hl,HY
        inc (hl)
        ld a,(hl)
        cp 176
        jr nc,ha8
        and 7
        jr nz,ha6
        call under
        and CSTD
        jr nz,ha7
ha6:    call logs
        jr c,ha7b
        pop bc
        djnz ha5
        jr ha9
ha7:    xor a
        ld (hride),a
ha7b:   pop bc
        xor a
        ld (hcrum),a
        ld (hst),a
        ld a,(hfall)
        cp FALLMX
        call nc,kill2
        jr hpose
ha8:    pop bc          ; al abismo
        jp kill2
ha9:    ld a,(keys)     ; se agarra a una cuerda con Q
        bit 3,a
        jr z,hpose
        ld a,(hji)
        cp 5
        call nc,grab

; --- Que dibujo le toca, y que esta tocando ---
hpose:  ld a,(hst)
        or a
        jr z,hp1
        dec a
        ld hl,s_jmp
        jr z,hp4
        ld a,(HY)
        rrca
        rrca
        rrca
        and 1
        ld (ENTS+EDIR),a
        ld hl,s_clb
        jr hp4
hp1:    ld hl,s_std
        ld a,(hmov)
        or a
        jr z,hp4
        ld a,(tick)
        rra
        and 3
        bit 0,a
        jr z,hp4
        ld hl,s_wk1
        dec a
        jr z,hp4
        ld hl,s_wk2
hp4:    ld (ENTS+ESP),hl
        ld a,(HX)
        add a,8
        ld c,a
        ld a,(HY)
        add a,14
        ld b,a
        call cellc
        bit 3,a
        jp nz,kill
        and CITM
        call nz,item
        ld a,(HY)
        add a,5
        ld b,a
        call cellc
        and CITM
        ret z
; B = y, C = x, HL = mapa: coge lo que hay ahi
item:   ld a,(hl)
        push af
        call pixcell
        ld hl,fxitem
        call sfxset
        pop af
        cp 12
        jr z,it1
        ld hl,10
        jp addsc
it1:    ld hl,lives
        ld a,(hl)
        cp 99
        ret nc
        inc (hl)
        jp drawlives

; Vacia la celda del pixel B = y, C = x. Conserva BC
pixcell: push bc
        ld a,b
        rrca
        rrca
        rrca
        and 31
        ld b,a
        ld a,c
        rrca
        rrca
        rrca
        and 31
        ld c,a
        xor a
        call putcell
        pop bc
        ret

; A = y, C = x: NZ si ahi hay pared
wall:   ld b,a
        call cellc
        and CSOL
        ret

; A = x: rompe el puente que tiene debajo
crumb:  ld c,a
        ld a,(HY)
        add a,16
        ld b,a
        call cellc
        and CCRU
        ret z
        jr pixcell

; -> A = clases de lo que tiene bajo los pies
under:  ld a,(HY)
        add a,16
        ld b,a
        ld a,(HX)
        add a,4
        ld c,a
        call cellc
        push af
        ld a,c
        add a,7
        ld c,a
        call cellc
        pop de
        or d
        ret

; Cae sobre un tronco? -> acarreo y (hride)
logs:   push ix
        ld ix,ENTS+16
        ld b,NENT-1
lo1:    ld a,(ix+ET)
        cp TLOG
        jr nz,lo2
        ld a,(HY)
        add a,16
        sub (ix+EPY)
        cp 3
        jr nc,lo2
        call onlog
        jr nc,lo2
        ld (hride),ix
        pop ix
        scf
        ret
lo2:    ld de,16
        add ix,de
        djnz lo1
        pop ix
        or a
        ret
; IX = tronco: acarreo si el alpinista esta encima (en horizontal)
onlog:  ld a,(HX)
        add a,11
        sub (ix+EPX)
        cp 30
        ret

; Hay cuerda a la altura de las manos? Se agarra (acarreo)
grab:   ld a,(HY)
        add a,13
; A = y: si hay una cuerda cerca de su centro, se pone en ella (acarreo)
ropeat: ld b,a
        ld a,(HX)
        add a,8
        ld c,a
        call cellc
        and CCLB
        jr nz,ro1
        ld a,c
        sub 5
        ld c,a
        call cellc
        and CCLB
        jr nz,ro1
        ld a,c
        add a,9
        ld c,a
        call cellc
        and CCLB
        ret z           ; (AND deja el acarreo a 0)
ro1:    ld a,c
        and $F8
        sub 4
        ld (HX),a
        ld a,2
        ld (hst),a
        xor a
        ld (hfall),a
        ld (hride),a
        ld (hground),a
        ld a,(HY)       ; en la cuerda, siempre y par
        and $FE
        ld (HY),a
        scf
        ret

; --- En la cuerda ---
climb:  ld a,(HX)
        add a,8
        ld c,a
        ld a,(kedge)    ; salta de la cuerda
        and KJ
        jp nz,jump
        ld a,(keys)
        bit 3,a
        jr z,cl3
        ld a,(HY)
        add a,13
        ld b,a
        call cellc
        and CCLB
        jr z,cl2
        ld a,(HY)
        sub 2
        ld (HY),a
        cp 17
        jr nc,cl9
        ld a,16
        ld (HY),a
        ld a,(flags)    ; sale por arriba
        bit 3,a
        jr z,cl9
        ld a,1
        ld (gev),a
        ret
cl2:    ld a,(HY)       ; ha llegado arriba
        and 7
        jr nz,cl9
        call under
        and CSTD
        jr z,cl9
        xor a
        ld (hst),a
        jr cl9
cl3:    bit 2,a
        jr z,cl9
        ld a,(HY)
        add a,17
        ld b,a
        call cellc
        bit 2,a
        jr z,cl4
        ld a,(HY)
        add a,2
        ld (HY),a
        jr cl9
cl4:    and CSTD
        jr z,cl9
        xor a
        ld (hst),a
cl9:    jp hpose

; ---------------------------------------------------------------------
;  Teclado y sonido
; ---------------------------------------------------------------------
; Teclas: semifila, bit, que hace
ktab:   db $DF,1,KR,$DF,2,KL,$FD,1,KD,$FB,1,KU
        db $7F,1,KJ,$7F,4,KJ,$BF,1,KP
        db $EF,4,KR,$F7,16,KL,$EF,16,KD,$EF,8,KU,$EF,1,KJ
readin: ld hl,ktab
        ld bc,$0C00     ; 12 teclas
rk1:    ld a,(hl)
        inc hl
        in a,($FE)
        cpl
        and (hl)
        inc hl
        jr z,rk2
        ld a,c
        or (hl)
        ld c,a
rk2:    inc hl
        djnz rk1
        ld a,$FE        ; CAPS + ESPACIO: abandona
        in a,($FE)
        rra
        jr c,rk3
        ld a,$7F
        in a,($FE)
        rra
        jr c,rk3
        ld c,KQ
rk3:    ld a,(kempf)
        or a
        jr z,rk4
        in a,($1F)
        and $1F
        or c
        ld c,a
rk4:    ld a,(kprev)
        cpl
        and c
        ld (kedge),a
        ld a,c
        ld (kprev),a
        ld (keys),a
        ret

; Efectos: ciclos y semiperiodo (0 = ruido) de cada paso; 0 termina
fxjump: db 10,60,12,50,14,42,16,36,0
fxitem: db 20,40,20,30,24,24,30,18,0
fxrock: db 60,0,40,0,20,0,0
fxthrow: db 12,30,10,40,8,60,0
fxthun: db 200,0,200,0,180,0,120,0,60,0,0
fxrumb: db 14,0,2,200,10,0,0
fxcrum: db 40,0,6,120,30,0,0

; HL = efecto: sfxlow solo si no suena otro
sfxlow: ld de,(sfxp)
        ld a,d
        or e
        ret nz
sfxset: ld (sfxp),hl
        ret

; Un trozo del efecto en cada paso
playsfx: ld hl,(sfxp)
        ld a,h
        or l
        jr z,ps1
        ld a,(hl)
        inc hl
        ld b,a
        or a
        jr nz,ps0
        ld h,a
        ld l,a
        ld (sfxp),hl
        jr ps1
ps0:    ld c,(hl)
        inc hl
        ld (sfxp),hl
        ld a,(bcol)
        ld e,a
        ld a,c
        or a
        jr z,noise
tn0:    ld a,e
        or $10
        out ($FE),a
        ld d,c
tn1:    dec d
        jr nz,tn1
        ld a,e
        out ($FE),a
        ld d,c
tn2:    dec d
        jr nz,tn2
        djnz tn0
        ret
noise:  call rnd
        and $10
        or e
        out ($FE),a
        ld c,10
nz1:    dec c
        jr nz,nz1
        djnz noise
ps1:    ld a,(bcol)
        out ($FE),a
        ret

; HL = melodia: nota (semiperiodo, 0 = silencio), ciclos (2 bytes) y pausa
; en interrupciones; $FF termina. tmusic vuelve al pulsar una tecla, que
; sigue pulsada para que BASIC la lea con INKEY$
tmusic: ld a,1
        ld (muskey),a
        ld hl,tsong
        jr mu1
music:  xor a
        ld (muskey),a
mu1:    ld a,(hl)
        cp $FF
        ret z
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        push bc
        ld l,a
        ld h,0
        ex de,hl        ; HL = ciclos, DE = semiperiodo
mu2:    ld a,h
        or l
        jr z,mu3
        ld a,$10
        call t16
        xor a
        call t16
        dec hl
        call anykey
        jr z,mu2
        pop bc
        pop hl
        ret
mu3:    pop bc
        pop hl
        inc b
mu4:    dec b
        jr z,mu1
        halt
        call anykey
        jr z,mu4
        ret
t16:    out ($FE),a
        push de
t16a:   dec de
        ld a,d
        or e
        jr nz,t16a
        pop de
        ret
; NZ si hay que volver porque hay una tecla pulsada
anykey: ld a,(muskey)
        or a
        ret z
akey:   xor a
        in a,($FE)
        cpl
        and $1F
        ret

; Musica de la partida: un paso. La nota suena en el tiempo que sobra de
; cada paso (waittick), asi que no frena el juego; con un efecto, calla.
; Cada byte: 3 bits de duracion (en 6 pasos) y 5 de nota (0 silencio);
; un 0 y una direccion: sigue por ahi
mustep: ld a,(nomus)
        or a
        ret nz
        ld hl,mcnt
        dec (hl)
        jr z,ms0
        ld a,(hl)
        dec a
        ret nz
        ld (mper),a     ; un paso de silencio separa las notas
        ret
ms0:    ld hl,(mptr)
ms1:    ld a,(hl)
        inc hl
        or a
        jr nz,ms2
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jr ms1
ms2:    ld (mptr),hl
        ld c,a
        and 31
        ld e,a
        ld d,0
        ld hl,mnotes
        add hl,de
        ld a,(hl)
        ld (mper),a
        ld a,c
        rlca
        rlca
        rlca
        and 7
        ld b,a
        add a,a
        add a,b
        add a,a
        ld (mcnt),a
        ret
; Empieza el tema de la montana
mustart: ld a,(level)
        add a,a
        ld e,a
        ld d,0
        ld hl,mthem
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (mptr),de
        ld hl,$0100     ; mper = 0, mcnt = 1
        ld (mper),hl
        ret

; Espera al siguiente paso (dos interrupciones desde el anterior); mientras,
; toca la nota de la musica
waittick: ld hl,23672
        ld a,(lastf)
        ld b,a
        ld a,(sfxp+1)
        or a
        jr nz,wt1
        ld a,(mper)
        or a
        jr z,wt1
        ld c,a
        ld a,(bcol)
        ld e,a
wm1:    ld a,e
        xor $10
        ld e,a
        out ($FE),a
        ld d,c
wm2:    dec d
        jr nz,wm2
        ld a,(hl)
        sub b
        cp 2
        jr nc,wm4
        ld d,c
wm3:    dec d
        jr nz,wm3
        ld a,(hl)
        sub b
        cp 2
        jr c,wm1
wm4:    ld a,(bcol)
        out ($FE),a
        ld a,(hl)
        sub b
        jr wt2
wt1:    ld a,(lastf)
        ld b,a
        ld a,(hl)
        sub b
        cp 2
        jr nc,wt2
        halt
        jr wt1
wt2:    cp 3
        ld a,(hl)
        ld (lastf),a
        ret c
        ld hl,lagc
        inc (hl)
        ret
; B = interrupciones
waitf:  halt
        djnz waitf
        ret
; B = interrupciones, o hasta que se pulse una tecla (primero, que se suelte)
waitk:  halt
        call akey
        jr nz,waitk
wk1:    halt
        call akey
        ret nz
        djnz wk1
        ret

; ---------------------------------------------------------------------
;  Marcador
; ---------------------------------------------------------------------
hud:    ld hl,$4000     ; borra las filas 0 y 1
hu1:    ld (hl),0
        inc l
        bit 6,l
        jr z,hu1
        ld l,0
        inc h
        bit 3,h
        jr z,hu1
        ld h,$58
hu2:    ld (hl),0
        inc l
        bit 6,l
        jr z,hu2
        ld hl,thud
        call printm
        ld a,$45
        ld (pattr),a
        ld bc,$0100
        ld a,(level)
        call lvname
        call prints
        ld a,$46
        ld (pattr),a
        ld bc,$0017
        ld hl,(hiscore)
        call pscore
        call drawlives
        ld a,$47
        ld (pattr),a
        ld bc,$011B
        ld de,gclock
        call putgl
        call drawtime
drawscore: ld a,$47
        ld (pattr),a
        ld bc,$0007
        ld hl,(score)
pscore: call pnum5
        ld a,'0'
        jp putch
drawlives: ld a,$47
        ld (pattr),a
        ld bc,$0117
        ld hl,(lives)
        ld h,0
        jp pnum2
drawtime: ld a,$46
        ld (pattr),a
        ld bc,$011D
        ld hl,(time)
        jp pnum3

; HL = puntos / 10 que se suman. Conserva BC
addsc:  push bc
        ld de,(score)
        add hl,de
        jr nc,as1
        ld hl,$FFFF
as1:    ld (score),hl
        ld de,(nextl)
        or a
        sbc hl,de
        jr c,as2
        ld hl,1000      ; una vida cada 10000 puntos
        add hl,de
        jr nc,as3
        ld hl,$FFFF
as3:    ld (nextl),hl
        ld hl,fxitem
        call sfxset
        ld a,(lives)
        cp 99
        jr nc,as2
        inc a
        ld (lives),a
        call drawlives
as2:    call drawscore
        pop bc
        ret

; A = montana -> HL nombre, DE altura
lvname: add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,lvtab
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push de
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        ret

; ---------------------------------------------------------------------
;  La partida
; ---------------------------------------------------------------------
game:   xor a
        ld (round),a
        ld h,a
        ld l,a
        ld (sfxp),hl
        ld hl,(startp)
        ld (score),hl
        ex de,hl
        ld hl,0
        ld bc,1000      ; la siguiente vida, en el proximo multiplo de 10000
gm1:    add hl,bc
        sbc hl,de       ; (sin acarreo: la suma no se pasa de 65535)
        add hl,de
        jr c,gm1
        jr z,gm1
        ld (nextl),hl
        ld a,12
        ld (lives),a
        ld a,(startl)
        dec a
        ld (level),a
        ld a,$FF
        ld (kprev),a
        ld a,(starts)
        dec a
        jr gl1
glevel: xor a
gl1:    ld (screen),a
        call intro
        call mustart
        ld hl,TIMEMX    ; menos tiempo a partir de la segunda vuelta
        ld a,(round)
        or a
        jr z,gt1
        ld hl,TIMEMX-80
gt1:    ld (time),hl
gscreen: call hud
        call build
        ld a,12
        ld (tdiv),a
        xor a
        ld (keys),a
        ld (kedge),a
        out ($FE),a
        call logic
        ld a,(23672)
        ld (lastf),a
gloop:  call waittick
        call render
        call playsfx
        call mustep
        call readin
        ld a,(keys)
        bit 6,a
        jp nz,gquit
        ld a,(kedge)
        bit 5,a
        call nz,pause
        call logic
        ld a,(tdiv)
        cp 12
        call z,drawtime
        ld a,(gev)
        or a
        jr z,gloop
        dec a
        jr z,gnext
        dec a
        jr z,gdie

; Ha tocado la bandera
        ld hl,s_win
        ld (ENTS+ESP),hl
        call render
        ld hl,tcumbre
        call printm
        ld hl,mwin
        call music
        ld a,(level)    ; 1000 puntos por cada numero de montana
        inc a
        ld b,a
gw1:    ld hl,100
        call addsc
        djnz gw1
gw2:    ld hl,(time)    ; y el tiempo que sobra, a 10 cada unidad
        ld a,h
        or l
        jr z,gw3
        dec hl
        ld (time),hl
        call drawtime
        ld hl,1
        call addsc
        ld a,(time)
        and 3
        jr nz,gw2
        ld a,$10
        out ($FE),a
        halt
        xor a
        out ($FE),a
        jr gw2
gw3:    ld b,60
        call waitf
        ld hl,level
        inc (hl)
        ld a,(hl)
        cp 6
        jp nz,glevel
        ld (hl),0
        call ending
        ld hl,round
        inc (hl)
        jp glevel

gnext:  ld hl,screen
        inc (hl)
        ld hl,20        ; 200 puntos por pantalla
        call addsc
        jp gscreen

gdie:   ld hl,s_ded
        ld (ENTS+ESP),hl
        call render
        ld hl,mdead
        call music
        ld b,20
        call waitf
        ld a,(inflv)
        or a
        jr nz,gd1
        ld hl,lives
        dec (hl)
        jr z,gquit
gd1:    ld hl,(time)    ; si no queda casi tiempo, le da otro poco
        ld de,150
        or a
        sbc hl,de
        jp nc,gscreen
        ld (time),de
        jp gscreen

gquit:  xor a
        out ($FE),a
        ld hl,tover
        call printm
        ld hl,mover
        call music
        ld b,50
        call waitf
        ld bc,(score)
        ret

pause:  ld hl,tpause
        call printm
pz1:    halt
        call readin
        ld a,(kedge)
        bit 5,a
        jr z,pz1
        call hud
        ld a,(23672)
        ld (lastf),a
        ret

; Las seis cumbres, la que toca y lo que se va a encontrar
intro:  call cls
        ld hl,tintro
        call printm
        xor a
in1:    push af
        ld c,a
        ld hl,level
        cp (hl)
        ld a,$C6        ; la que toca, parpadeando
        jr z,in2
        ld a,$44        ; las coronadas
        jr c,in2
        ld a,$05
in2:    ld (pattr),a
        ld a,17         ; de abajo arriba, cada vez mas altas
        sub c
        sub c
        ld b,a
        ld a,c
        inc c
        inc c
        push bc
        call lvname
        pop bc
        call prints
        ld a,' '
        call putch
        ex de,hl
        call prints
        pop af
        inc a
        cp 6
        jr nz,in1
        ld a,(level)
        add a,a
        ld e,a
        ld d,0
        ld hl,lvhelp
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld a,$47
        ld (pattr),a
        ld bc,$1401
        call prints
        ld hl,s_win
        ld bc,$18D8
        ld a,$46
        call figure
        ld hl,mstart
        call music
        ld b,150
        jp waitk

ending: call cls
        ld hl,tend
        call printm
        ld hl,s_win
        ld bc,$6050
        ld a,$46
        call figure
        ld hl,s_yeti3
        ld bc,$5890
        ld a,$47
        call figure
        ld hl,tsong
        call music
        ld b,250
        jp waitk

; Dibujo suelto en una pantalla negra: HL, B = y, C = x, A = color
figure: ld ix,ENTS
        ld (ix+ECOL),a
        ld (ix+EPX),c
        ld (ix+EPY),b
        ld (ix+ESP),l
        ld (ix+ESP+1),h
        ld (ix+EDIR),0
        xor a
        ld (sky),a
        jp drawe

; Portada: la ultima pantalla de la lista, con sus personajes, y el titulo
cover:  ld a,18
        call buildn
        call render
        ld hl,tcover
        ld bc,$0304
        jp bigtx

; Personajes de las instrucciones: dibujo, x, y, color
instr:  call clsbg
        ld hl,ilist
is1:    ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or a
        ret z
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        ex de,hl
        call figure
        pop hl
        jr is1
ilist:  dw s_bear
        db 8,88,$42
        dw s_wolf
        db 48,90,$47
        dw s_eagl
        db 88,90,$46
        dw s_bat
        db 128,92,$43
        dw s_rock
        db 160,90,$47
        dw s_sprk
        db 192,92,$46
        dw s_yeti
        db 224,80,$47
        dw 0

; ---------------------------------------------------------------------
;  Textos (solo ASCII: la ROM no tiene acentos)
; ---------------------------------------------------------------------
thud:   db 0,0,3,"PUNTOS",0
        db 0,16,3,"RECORD",0
        db 1,17,3,"VIDAS",0,$FF
gclock: db %00111100,%01010010,%10010001,%10010001 ; el reloj del tiempo
        db %10011101,%10000001,%01000010,%00111100
tcumbre: db 20,5,7," CUMBRE CONQUISTADA! ",0,$FF
tover:  db 12,8,3," FIN DE PARTIDA ",0,$FF
tpause: db 0,0,7,"PAUSA: PULSA ENTER PARA SEGUIR  ",0,$FF
tintro: db 1,3,8,"TU PROXIMA CUMBRE",0,$FF
tend:   db 3,1,8,"HAS CORONADO LAS SEIS CUMBRES!",0
        db 6,2,7,"HASTA EL YETI TE FELICITA.",0
        db 18,1,6,"PERO SIEMPRE HAY OTRA VUELTA,",0
        db 19,1,6,"CON MENOS TIEMPO Y MAS PELIGRO.",0,$FF
tcover: db "SUMMIT",0
lvtab:  dw n1,a1,n2,a2,n3,a3,n4,a4,n5,a5,n6,a6
n1:     db "BOSQUES ARTICOS",0
n2:     db "LAS AGUJAS",0
n3:     db "PICO DEL TRUENO",0
n4:     db "CUMBRE BLANCA",0
n5:     db "PARED NEGRA",0
n6:     db "TECHO DEL MUNDO",0
a1:     db "1240 M",0
a2:     db "2380 M",0
a3:     db "2790 M",0
a4:     db "3410 M",0
a5:     db "4120 M",0
a6:     db "8010 M",0
lvhelp: dw h1,h2,h3,h4,h5,h6
h1:     db "BOSQUE: RIOS, JABALIES Y OSOS",0
h2:     db "ESCALADA: PIEDRAS Y AGUILAS",0
h3:     db "NOCHE DE TORMENTA: LOBOS, RAYOS",0
h4:     db "INVIERNO: HIELO, ALUDES, YETI",0
h5:     db "PARED DE NOCHE: CUERDAS, ABISMO",0
h6:     db "INVIERNO, NOCHE Y TORMENTA",0

muskey  EQU VARS+64
tmpx    EQU VARS+65
mper    EQU VARS+70     ; musica: periodo de la nota (0 silencio),
mcnt    EQU VARS+71     ; pasos que le quedan (va detras de mper)
mptr    EQU VARS+72     ; y la nota siguiente (2 bytes)

; ---------------------------------------------------------------------
;  Musica (generada): semiperiodo, ciclos, pausa; $FF termina
; ---------------------------------------------------------------------
tsong:  db 150,79,0,2,133,88,0,2,126,93,0,2,112,105,0,2,99,118,0,2
        db 126,93,0,2,99,235,0,3,105,111,0,2,133,88,0,2,105,222,0,3
        db 112,105,0,2,142,83,0,2,112,210,0,3,150,79,0,2,133,88,0,2
        db 126,93,0,2,112,105,0,2,99,118,0,2,126,93,0,2,99,118,0,2
        db 74,157,0,2,83,140,0,2,99,118,0,2,126,93,0,2,99,118,0,2
        db 83,48,2,6
        db 150,56,0,1,133,63,0,1,126,67,0,1,112,75,0,1,99,84,0,1
        db 126,67,0,1,99,168,0,2,105,79,0,1,133,63,0,1,105,159,0,2
        db 112,75,0,1,142,59,0,1,112,150,0,2,150,56,0,1,133,63,0,1
        db 126,67,0,1,112,75,0,1,99,84,0,1,126,67,0,1,99,84,0,1
        db 74,112,0,1,83,100,0,1,99,84,0,1,126,67,0,1,99,84,0,1
        db 83,144,1,4
        db $FF
mstart: db 150,45,0,1,133,50,0,1,126,53,0,1,112,60,0,1,99,67,0,1
        db 126,53,0,1,99,134,0,2
        db $FF
mwin:   db 126,53,0,1,126,53,0,1,126,53,0,1,126,160,0,3,99,134,0,2
        db 112,60,0,1,99,67,0,1,93,71,0,1,83,64,1,4
        db $FF
mdead:  db 99,50,0,1,105,48,0,1,112,45,0,1,119,42,0,1,126,120,0,2
        db $FF
mover:  db 150,120,0,2,150,120,0,2,150,60,0,1,126,213,0,4,133,67,0,1
        db 133,134,0,2,150,60,0,1,150,239,0,5
        db $FF

; Musica de la partida: tres temas originales (dia, invierno y noche)
mthem:  dw mday,mday,mnight,mwint,mnight,mnight
; Semiperiodo de cada nota, en vueltas de 32 ciclos: silencio, D4 a D6
mnotes:         db 0,184,163,154,137,129,122,108,102,96,91,80,76,71,67,63,60,53,50,47,44
mday:
        db 33,38,74,43,109
        db 43,42,72,132
        db 36,39,74,46,45,74
        db 203,70
        db 33,38,74,43,109
        db 46,45,75,136
        db 39,42,78,45,43,74
        db 202,64
        db 39,42,45,113,48,45
        db 110,42,71,68
        db 38,42,45,112,45,42
        db 107,41,134
        db 39,42,45,113,51,52
        db 81,78,74,78
        db 75,78,82,49,46
        db 208,70
        db 0
        dw mday
mwint:
        db 81,45,46,138
        db 80,43,45,137
        db 78,42,43,71,75
        db 205,64
        db 81,45,46,138
        db 80,43,45,73,80
        db 46,45,75,74,73
        db 199,64
        db 0
        dw mwint
mnight:
        db 38,43,38,39,72,39,38
        db 35,38,40,107,42,40
        db 33,38,42,43,76,43,42
        db 34,39,42,40,71,69
        db 38,40,43,112,46,43
        db 76,43,40,134
        db 42,44,80,47,44,43,42
        db 139,32,34,37,39
        db 0
        dw mnight

; ---------------------------------------------------------------------
;  Caracteres del decorado
; ---------------------------------------------------------------------
; Clase de cada uno: vacio, borde, relleno, repisa, cuerda, cuerda atada,
; agua, agua honda, pinchos, puente fragil, edelweiss, hielo, botiquin...
class:  db 0,CSOL+CSTD,CSOL+CSTD,CSTD,CCLB,CCLB+CSTD,CDIE,CDIE
        db CDIE,CSTD+CCRU,CITM,CSOL+CSTD+CICE,CITM
        ds 18
; Colores de dia y de noche; el bit 7 pone el papel del cielo
tattr:  db $80,0,0,0,$80,$80,$4D,$4D,$80,$82,$83,$2F,$7A,$80,$80,$80,$80,$82,$87,$87,$87,$87,$87,$86,$86,$86,$86,$87,$87,$87,$6F
        db $80,0,0,0,$86,$86,$0D,$0D,$87,$83,$83,$2F,$7A,$84,$84,$84,$84,$82,$81,$81,$85,$87,$85,$87,$87,$87,$87,$85,$85,$85,$6F
; Borde, relleno y repisa de cada terreno (bosque, roca, nieve), dia y noche
thattr: db $44,$02,$80,$04,$02,$86
        db $38,$38,$80,$07,$05,$87
        db $79,$7D,$81,$39,$39,$87
; Dibujos: 4 de cada terreno, los comunes y el vacio
tgfx:
; t0 bosque: hierba, tierra, tierra 2, repisa
        db %11111111,%11111111,%11011011,%01001010
        db %00010000,%01000010,%00001000,%10000010
        db %00100010,%10001000,%00100001,%00000100
        db %01010000,%10000010,%00010001,%01000100
        db %00110000,%01001000,%01001010,%00110000
        db %00000010,%01100000,%01100110,%00000110
        db %11111111,%10011001,%11111111,%01000010
        db %00100100,%00000000,%00000000,%00000000
; roca: borde, pared, pared 2, repisa
        db %11111111,%10000001,%00010000,%00100000
        db %01000010,%00000011,%00100000,%01000000
        db %00010000,%00100000,%01000001,%00000010
        db %00000100,%10000000,%01000000,%00100001
        db %10000000,%01100000,%00010001,%00001110
        db %00001000,%00010000,%11101000,%00000110
        db %11111111,%10100011,%01001101,%00110100
        db %00001000,%00000000,%00000000,%00000000
; nieve: borde, nieve, nieve 2, repisa
        db %11111111,%00000000,%00000000,%00100000
        db %00000010,%00000000,%01000000,%00000000
        db %00000000,%00000100,%00000000,%00100000
        db %00000000,%00000000,%00000010,%00000000
        db %00000000,%01100000,%00010000,%00000000
        db %00000110,%00001000,%00000000,%00000000
        db %11111111,%10000001,%10010011,%01011010
        db %00100100,%00000000,%00000000,%00000000
; 4 cuerda
        db %00011000,%00011000,%00110000,%00110000
        db %00011000,%00011000,%00001100,%00011000
; 5 cuerda atada a la repisa
        db %11111111,%10011001,%10111101,%11111111
        db %00100100,%00011000,%00011000,%00011000
; 6 agua (se mueve)
        db %00110000,%01001001,%10000110,%00000000
        db %00011000,%01100110,%00000000,%11000001
; 7 agua honda
        db %00000000,%01100000,%10011000,%00000000
        db %00000110,%11001001,%00110000,%00000000
; 8 pinchos
        db %00010000,%00010001,%00110001,%00110011
        db %01110011,%01110111,%01111111,%11111111
; 9 puente fragil
        db %11111111,%01011010,%00100100,%00000100
        db %00000000,%00000000,%00000000,%00000000
; 10 edelweiss (100 puntos)
        db %00100100,%01011010,%00111100,%01011010
        db %00100100,%00010000,%00110100,%00011000
; 11 hielo
        db %11111111,%00000000,%00110000,%01000010
        db %00000100,%00001000,%00000000,%00000001
; 12 botiquin (una vida)
        db %00111100,%01000010,%11111111,%11100111
        db %10000001,%11100111,%11100111,%11111111
; 13-17 pino: punta, izquierda, centro, derecha, tronco
        db %00010000,%00011000,%00101000,%00111100
        db %01010100,%01111110,%10101010,%11111111
        db %00000001,%00000010,%00000111,%00001010
        db %00011111,%00101010,%01111111,%10101010
        db %10101010,%11111111,%01010101,%11111111
        db %10101010,%11111111,%01010101,%11111111
        db %10000000,%01000000,%11100000,%01010000
        db %11111000,%01010100,%11111110,%01010101
        db %00111100,%00101100,%00101100,%00111000
        db %00101100,%00101100,%01101110,%11111111
; 18-20 montes lejanos: cuesta arriba, cuesta abajo, nieve
        db %00000001,%00000010,%00000100,%00001000
        db %00010000,%00100000,%01000000,%10000000
        db %10000000,%01000000,%00100000,%00010000
        db %00001000,%00000100,%00000010,%00000001
        db %00000000,%00100000,%00000000,%00000100
        db %00000000,%01000000,%00000000,%00001000
; 21-22 estrellas
        db %00000000,%00010000,%00010000,%01111100
        db %00010000,%00010000,%00000000,%00000000
        db %00000000,%00000000,%00000100,%00000000
        db %00000000,%00000000,%01000000,%00000000
; 23-26 sol o luna
        db %00000111,%00011111,%00111111,%01111111
        db %01111111,%11111111,%11111111,%11111111
        db %11100000,%11111000,%11111100,%11111110
        db %11111110,%11111111,%11111111,%11111111
        db %11111111,%11111111,%11111111,%01111111
        db %01111111,%00111111,%00011111,%00000111
        db %11111111,%11111111,%11111111,%11111110
        db %11111110,%11111100,%11111000,%11100000
; 27-29 nube
        db %00000000,%00000111,%00011000,%00100000
        db %01000000,%10000001,%10000000,%01111111
        db %00111100,%01000011,%10000000,%00000000
        db %00010000,%00011000,%00000000,%11111111
        db %00000000,%11100000,%00011000,%00000100
        db %00000010,%01000001,%00000001,%11111110
; 30 alud
        db %10101111,%11011101,%01110111,%11101101
        db %10111101,%11110111,%01011101,%11101101
        ds 8

; ---------------------------------------------------------------------
;  Fondos y pantallas
; ---------------------------------------------------------------------
; Cada pantalla: terreno (0 bosque, 1 roca, 2 nieve), marcas (1 noche,
; 2 lluvia, 4 nieve, 8 se sale por arriba), cielo, fondo, x e y del
; alpinista, el plano comprimido y los personajes: tipo, x, y, minimo,
; maximo, parametro, sentido y contador; 0 termina.
baktab: dw bk0,bk1,bk2,bk3
scrtab: dw sc0,sc1,sc2,sc3,sc4,sc5,sc6,sc7,sc8
        dw sc9,sc10,sc11,sc12,sc13,sc14,sc15,sc16,sc17,sc18
; Fondo: dia
;   |    mn          {_}             |
;   |    op                  {__}    |
;   |            /\                  |
;   |           /: \        /\       |
;   |          / :  \      /: \      |
;   |     /\  / :  : \    / :  \   /\|
;   |    /: \/   :    \  /    : \ /: |
;   |   / :  \ :       \/   :    /  :|
;   |  /   :  \                 /    |
;   | /        \                     |
bk0:
        db 31,68,23,24,31,10,27,28,29,31,17,25,26,31,18,27,60,29,31,48,18,19,31,29
        db 18,20,0,19,224,18,19,31,17,18,0,20,32,19,160,18,20,0,19,31,11,18,19,32
        db 18,0,20,32,20,0,19,96,18,0,20,32,19,64,18,19,96,18,20,0,19,18,64,20
        db 96,19,32,18,96,20,0,19,0,18,20,96,18,0,20,32,19,0,20,192,19,18,64,20
        db 96,18,32,20,32,18,64,20,32,19,31,17,18,128,18,224,19,31,255,31,54
; Fondo: noche
;   |  *       .       .        .    |
;   |      .      .         mn     . |
;   | .                 .   op       |
;   |    .    *                .     |
;   |            .   /\   *          |
;   |  .            / :\          .  |
;   |        /\    / :  \     /\     |
;   |   .   /: \  / :  : \   /: \    |
;   |      / :  \/        \ / :  \  .|
;   |     /   :  \         /    : \  |
;   |    /        \               :\ |
;   |   /                           \|
bk1:
        db 31,34,21,192,22,192,22,224,22,31,10,22,160,22,31,9,23,24,128,22,32,22,31,17
        db 22,64,25,26,31,11,22,96,21,31,16,22,31,17,22,64,18,19,64,21,31,12,22,31
        db 12,18,0,20,19,31,10,22,31,10,18,19,96,18,0,20,32,19,128,18,19,224,22,64
        db 18,20,0,19,32,18,0,20,32,20,0,19,64,18,20,0,19,31,10,18,0,20,32,19
        db 18,224,19,0,18,0,20,32,19,32,22,128,18,64,20,32,19,31,9,18,96,20,0,19
        db 160,18,224,19,31,15,20,19,96,18,31,27,19,31,255,31,33
; Fondo: tormenta
;   |{__}{_}{___}{__}{_}{____}{_}{__}|
;   | {___}{__}  {___}{___}{__} {__} |
;   |                   /\           |
;   |                  / :\          |
;   |     /\          / :  \         |
;   |    / :\    /\  / :  : \    /\  |
;   |   / :  \  /: \/        \  / :\ |
;   |  /    : \/    \         \/ :  \|
;   | /        \               \     |
bk2:
        db 27,60,29,27,28,29,27,92,29,27,60,29,27,28,29,27,124,29,27,28,29,27,60,29
        db 0,27,92,29,27,60,29,32,27,92,29,27,92,29,27,60,29,0,27,60,29,31,116,18
        db 19,31,29,18,0,20,19,31,15,18,19,31,10,18,0,20,32,19,31,13,18,0,20,19
        db 96,18,19,32,18,0,20,32,20,0,19,96,18,19,128,18,0,20,32,19,32,18,20,0
        db 19,18,224,19,32,18,0,20,19,64,18,96,20,0,19,18,96,19,31,9,19,18,0,20
        db 32,19,0,18,224,19,31,15,19,31,255,31,70
; Fondo: picos
;   | {__}                   mn      |
;   |         /\      {__}   op      |
;   |        /::\                /\  |
;   |       / :: \              /::\ |
;   |      / :: : \    /\      / :: \|
;   |     /  : :   \  /::\    / :  : |
;   |    /  :    :  \/ :: \  /   :   |
;   |   /             / :  \/  :     |
;   |  /             /   :  \        |
bk3:
        db 31,65,27,60,29,31,19,23,24,31,15,18,19,160,27,60,29,64,25,26,31,14,18,52
        db 19,31,16,18,19,31,9,18,0,52,0,19,31,14,18,52,19,192,18,0,52,0,20,0
        db 19,96,18,19,160,18,0,52,0,19,128,18,32,20,0,20,64,19,32,18,52,19,96,18
        db 0,20,32,20,128,18,32,20,96,20,32,19,18,0,52,0,19,32,18,64,20,160,18,31
        db 13,18,0,20,32,19,18,32,20,192,18,31,13,18,64,20,32,19,31,255,31,105
; 1-1 BOSQUES ARTICOS
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |    A           f         A     |
;   |   (H)                   (H)    |
;   |   (H)       ------      (H)    |
;   |    I                     I  ===|
;   |==========          ============|
;   |##########====    ==############|
;   |##############~~~~##############|
;   |##############wwww##############|
;   |##############wwww##############|
;   |################################|
sc0:    db 0,0,$68,0,8,128
        db 31,255,31,133,13,31,11,10,31,9,13,224,14,15,16,31,19,14,15,16,192,14,15,16
        db 192,163,160,14,15,16,224,17,31,21,17,32,225,129,31,10,225,97,226,34,97,96,33,226
        db 226,226,34,102,226,226,226,98,103,226,226,226,98,103,226,226,226,226,226,162
        db 2,192,132,160,216,1,0,0          ; jabali
        db 0
; 1-2 BOSQUES ARTICOS
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |  A          f                  |
;   | (H)                  A    ---  |
;   | (H)                 (H)        |
;   |  I                  (H)        |
;   |  I                   I       ==|
;   |======              ==========##|
;   |######              ############|
;   |######~~~~~~~~~~~~~~############|
;   |######wwwwwwwwwwwwww############|
sc1:    db 0,0,$68,0,8,144
        db 31,255,31,163,13,31,10,10,31,19,14,15,16,31,18,13,96,67,64,14,15,16,31,17
        db 14,15,16,31,10,17,31,18,14,15,16,31,10,17,31,19,17,192,225,31,14,225,33,226
        db 31,14,226,226,34,230,166,226,226,34,231,167,226,98
        db 5,56,168,48,80,1,0,0             ; tronco
        db 5,104,168,96,136,1,0,0           ; tronco
        db 1,192,144,168,216,1,0,0          ; oso
        db 0
; 1-3 BOSQUES ARTICOS
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                      T======   |
;   |                      r#######  |
;   |                      r######## |
;   |    f                 r#########|
;   |                      r#########|
;   |           -----   ----#########|
;   |                       #########|
;   |      ----             #########|
;   |                       #########|
;   |  ----         A      ##########|
;   |              (H)     ##########|
;   |        ---   (H)    ###########|
;   |               I    ############|
;   |=====    =========^^############|
;   |#####^^^^#######################|
;   |################################|
;   |################################|
sc2:    db 1,0,$68,0,8,144
        db 31,182,5,161,31,25,4,194,31,24,4,226,128,10,31,17,4,226,2,31,22,4,226,2
        db 31,11,131,64,99,226,2,31,23,226,2,160,99,31,13,226,2,31,23,226,2,32,99,31
        db 9,13,160,226,34,31,14,14,15,16,128,226,34,224,67,64,14,15,16,96,226,66,31,15
        db 17,96,226,98,129,96,225,1,40,226,226,2,104,226,226,226,226,226,226,226,226,226,226,194
        db 4,192,80,16,144,60,1,0           ; aguila
        db 2,88,148,72,120,1,0,0            ; jabali
        db 13,216,40,0,0,0,0,0              ; bandera
        db 0
; 2-1 LAS AGUJAS
;   |                        r       |
;   |                        r       |
;   |                        r       |
;   |            f           r       |
;   |                        r       |
;   |        T-------     ------     |
;   |        r                       |
;   |        r                       |
;   |        r                       |
;   |        r                       |
;   |      --------     T----        |
;   |                   r            |
;   |                   r            |
;   |                   r            |
;   |                   r         f  |
;   |                   r      ----- |
;   |       ----     --------        |
;   |                                |
;   |=====      ===        =====     |
;   |#####      ###        #####     |
;   |#####^^^^^^###^^^^^^^^#####^^^^^|
;   |################################|
sc3:    db 1,8,$68,0,8,144
        db 31,24,4,31,31,4,31,31,4,31,19,10,31,11,4,31,31,4,31,15,5,195,128,163
        db 31,13,4,31,31,4,31,31,4,31,31,4,31,29,227,128,5,99,31,27,4,31,31,4
        db 31,31,4,31,31,4,31,9,10,31,21,4,160,131,224,99,128,227,31,40,129,160,65,224
        db 129,128,130,160,66,224,130,128,130,168,66,232,130,136,226,226,226,226
        db 6,128,16,16,0,60,0,30            ; piedra
        db 6,96,16,16,0,90,0,70             ; piedra
        db 0
; 2-2 LAS AGUJAS
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                             ===|
;   |                             ###|
;   |          f            ---   ###|
;   |                             ###|
;   |                 %%%%        ###|
;   |                             ###|
;   |           ----             ####|
;   |                            ####|
;   |       ---                  ####|
;   |                           #####|
;   |=====                      #####|
;   |#####                      #####|
;   |####                        ####|
;   |####                         ###|
;   |###                          ###|
;   |###                           ##|
sc4:    db 1,0,$68,0,8,128
        db 31,221,65,31,29,66,31,10,10,31,12,67,64,66,31,29,66,31,17,105,224,66,31,29
        db 66,31,11,99,31,13,98,31,28,98,192,67,31,18,98,31,27,130,129,31,22,226,34,31
        db 22,226,2,31,24,226,31,25,162,31,26,162,31,27,34
        db 4,160,88,48,192,50,0,0           ; aguila
        db 4,64,56,16,176,90,0,0            ; aguila
        db 0
; 2-3 LAS AGUJAS
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |              ===T              |
;   |              ###r              |
;   |             ####r              |
;   |             ####r              |
;   |             ####r              |
;   |             ####r    f         |
;   |            #####-------        |
;   |            #####               |
;   |             ###          ---   |
;   |              ##                |
;   |               #      T---      |
;   |                      r         |
;   |                      r         |
;   |                      r     f   |
;   |                      r    ---  |
;   |====    ===    ===  ------      |
;   |####    ###    ###  ######      |
;   |####^^^^###^^^^###^^######^^^^^^|
sc5:    db 1,0,$68,0,8,152
        db 31,142,65,5,31,28,66,4,31,27,98,4,31,27,98,4,31,27,98,4,31,27,98,4
        db 96,10,31,21,130,195,31,20,130,31,28,66,31,10,67,31,17,34,31,31,2,160,5,67
        db 31,28,4,31,31,4,31,31,4,128,10,31,25,4,96,67,32,97,96,65,96,65,32,163
        db 160,98,96,66,96,66,32,162,160,98,104,66,104,66,40,162,168
        db 6,152,48,48,0,70,0,40            ; piedra
        db 6,216,32,32,0,80,0,90            ; piedra
        db 4,192,72,152,224,60,0,0          ; aguila
        db 13,112,32,0,0,0,0,0              ; bandera
        db 0
; 3-1 PICO DEL TRUENO
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |   A          f           A     |
;   |  (H)                    (H)    |
;   |  (H)       ====         (H)    |
;   |   I       =####=         I     |
;   |=======   =######=   ===========|
;   |#######   ########   ###########|
;   |#######~~~########~~~###########|
;   |#######www########www###########|
sc6:    db 0,3,$47,2,8,144
        db 31,255,31,196,13,31,10,10,31,11,13,192,14,15,16,31,20,14,15,16,160,14,15,16
        db 192,97,31,9,14,15,16,192,17,192,1,98,1,31,9,17,128,193,64,1,162,1,64,225
        db 65,194,64,226,64,226,226,34,70,226,70,226,226,34,71,226,71,226,66
        db 3,208,146,168,224,2,0,0          ; lobo
        db 12,0,24,0,0,60,0,50              ; rayo
        db 0
; 3-2 PICO DEL TRUENO
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |               f                |
;   |            -------             |
;   |                             ===|
;   |====                      ==####|
;   |####                      ######|
;   |####~~~~~~~~~~~~~~~~~~~~~~######|
;   |####wwwwwwwwwwwwwwwwwwwwww######|
sc7:    db 0,3,$47,2,8,144
        db 31,255,31,240,10,31,28,195,31,42,193,31,22,33,226,31,22,226,34,230,230,166,226,34
        db 231,231,167,162
        db 5,40,168,32,80,1,0,0             ; tronco
        db 5,160,168,112,176,1,0,0          ; tronco
        db 14,160,112,64,224,30,0,0         ; murcielago
        db 12,0,24,0,0,90,0,90              ; rayo
        db 0
; 3-3 PICO DEL TRUENO
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                      T======   |
;   |                      r######   |
;   |                      r######   |
;   |                      r######   |
;   |         f            r######   |
;   |     T------    -------######   |
;   |     r                 ######   |
;   |     r                 ######   |
;   |     r                  ####    |
;   |  -------               ####    |
;   |             f           ##     |
;   |           -----         ##     |
;   |                          +     |
;   |                                |
;   |=====   ====    =====    ====   |
;   |#####   ####    #####    ####   |
;   |####     ##      ###      ##    |
;   |####     ##      ###      ##    |
sc8:    db 1,3,$47,2,8,144
        db 31,150,5,161,31,25,4,162,31,25,4,162,31,25,4,162,31,12,10,31,12,4,162,224
        db 5,163,96,195,162,224,4,31,17,162,224,4,31,17,162,224,4,31,18,98,160,195,31,15
        db 98,31,17,10,31,11,34,31,16,131,31,9,34,31,31,12,31,37,129,64,97,96,129,96
        db 97,64,130,64,98,96,130,96,98,64,98,128,34,160,66,160,34,96,98,128,34,160,66,160
        db 34,96
        db 14,112,72,64,192,40,0,0          ; murcielago
        db 14,64,120,32,160,70,0,0          ; murcielago
        db 12,0,24,0,0,70,0,60              ; rayo
        db 13,208,32,0,0,0,0,0              ; bandera
        db 0
; 4-1 CUMBRE BLANCA
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                       f     ===|
;   |                          ======|
;   |                      ====######|
;   |                 =====##########|
;   |             iiii###############|
;   |  A        ==###################|
;   | (H)     ==#####################|
;   |  I     =#######################|
;   |====%%%%########################|
;   |####    ########################|
;   |###      #######################|
;   |###^^^^^^#######################|
sc9:    db 2,4,$68,3,8,144
        db 31,255,31,88,10,128,65,31,26,161,31,22,97,162,31,17,129,226,34,31,13,107,226,194
        db 32,13,224,33,226,226,66,0,14,15,16,128,33,226,226,130,32,17,128,1,226,226,194,97
        db 105,226,226,226,98,96,226,226,226,66,160,226,226,226,34,168,226,226,194
        db 7,216,88,216,88,50,2,20          ; bola de nieve
        db 7,216,88,216,88,50,2,45          ; bola de nieve
        db 0
; 4-2 CUMBRE BLANCA
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |          f                     |
;   |         ----                   |
;   |                           A    |
;   |                          (H)  =|
;   |      ===          ----   (H)  #|
;   |     =###===               I  =#|
;   |=====#######=   iiii    =======#|
;   |#############   ####    ########|
;   |#############   ####    ########|
;   |#############^^^####^^^^########|
sc10:    db 2,4,$68,3,16,144
        db 31,255,31,139,10,31,30,99,31,46,13,31,30,14,15,16,32,1,160,65,31,10,99,64
        db 14,15,16,32,2,128,1,66,65,31,15,17,32,1,2,129,194,1,64,107,96,193,226,162
        db 64,98,96,226,226,130,64,98,96,226,226,130,72,98,104,226
        db 10,0,16,0,0,0,0,50               ; alud
        db 11,0,16,0,0,24,0,0               ; polvo
        db 11,0,16,0,0,78,0,0               ; polvo
        db 11,0,16,0,0,132,0,0              ; polvo
        db 0
; 4-3 CUMBRE BLANCA
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |    ======                      |
;   |   ########                     |
;   |    #####   ---   f             |
;   |      ##                        |
;   |       #        ----            |
;   |                                |
;   |                    ----        |
;   |                                |
;   |                                |
;   |      ====================T-    |
;   |                          r     |
;   |                          r     |
;   |                          r  f  |
;   |                          r     |
;   |=======   iiiiii   =========    |
;   |#######   ######   #########    |
;   |#######   ######   #########    |
;   |#######^^^######^^^#########^^^^|
sc11:    db 2,4,$68,3,8,144
        db 31,132,161,31,25,226,31,25,130,64,67,64,10,31,19,34,31,31,2,224,99,31,64,99
        db 31,78,225,225,97,5,3,31,30,4,31,31,4,31,31,4,32,10,31,28,4,128,193,64
        db 171,64,225,1,96,194,64,162,64,226,2,96,194,64,162,64,226,2,96,194,72,162,72,226
        db 2,104
        db 8,96,96,64,144,1,0,0             ; yeti
        db 9,0,16,0,0,0,0,0                 ; su bola
        db 15,136,128,128,0,60,0,30         ; carambano
        db 4,96,40,80,192,40,0,0            ; aguila
        db 13,48,32,0,0,0,0,0               ; bandera
        db 0
; 5-1 PARED NEGRA
;   |     r                          |
;   |     r                          |
;   |     r                          |
;   |     r                          |
;   |     r            f             |
;   |   -----     T-----             |
;   |             r                  |
;   |             r                  |
;   |             r                  |
;   |             r                  |
;   |         -------    %%%%   T--- |
;   |                           r    |
;   |                           r    |
;   |                           r    |
;   |                           r    |
;   |                           r    |
;   |              f            r    |
;   |                         -----  |
;   |=====   ===   ===   ===         |
;   |#####   ###   ###   ###         |
;   |####     ##    #     ##         |
;   |####     #     #     #          |
sc12:    db 1,9,$0F,1,8,144
        db 128,4,31,31,4,31,31,4,31,31,4,31,31,4,31,12,10,31,16,131,128,5,131,31
        db 26,4,31,31,4,31,31,4,31,31,4,31,27,195,96,105,64,5,67,31,28,4,31,31
        db 4,31,31,4,31,31,4,31,31,4,31,18,10,31,12,4,31,29,131,32,129,64,65,64
        db 65,64,65,31,9,130,64,66,64,66,64,66,31,9,98,128,34,96,2,128,34,31,9,98
        db 128,2,128,2,128,2,31,10
        db 14,144,72,16,208,30,0,0          ; murcielago
        db 14,96,120,48,192,60,0,0          ; murcielago
        db 6,152,16,16,0,80,0,50            ; piedra
        db 0
; 5-2 PARED NEGRA
;   |                            r   |
;   |                            r   |
;   |                            r   |
;   |     r    r    r    r       r   |
;   |     r    r    r    r       r   |
;   |     r    r    r    r       r   |
;   |     r    r    r    r       r   |
;   |     r    r    r    r       r   |
;   |     r    r    r    r       r   |
;   |     r    r    r    r  +    r   |
;   |     r    r    r    r    -----  |
;   |     r    r    r    r           |
;   |===  r    r    r    r           |
;   |###  r    r    r    r           |
;   |##                              |
;   |##                              |
;   |##                              |
;   |##                              |
;   |#                               |
;   |#                               |
;   |#                               |
;   |#                               |
sc13:    db 1,9,$0F,1,0,96
        db 31,28,4,31,31,4,31,31,4,224,4,96,4,96,4,96,4,192,4,224,4,96,4,96
        db 4,96,4,192,4,224,4,96,4,96,4,96,4,192,4,224,4,96,4,96,4,96,4,192
        db 4,224,4,96,4,96,4,96,4,192,4,224,4,96,4,96,4,96,4,192,4,224,4,96
        db 4,96,4,96,4,32,12,96,4,224,4,96,4,96,4,96,4,96,131,192,4,96,4,96
        db 4,96,4,31,11,65,32,4,96,4,96,4,96,4,31,11,66,32,4,96,4,96,4,96
        db 4,31,11,34,31,30,34,31,30,34,31,30,34,31,30,2,31,31,2,31,31,2,31,31
        db 2,31,31
        db 14,96,80,32,176,20,0,0           ; murcielago
        db 6,104,24,24,0,70,0,40            ; piedra
        db 6,144,24,24,0,70,0,80            ; piedra
        db 0
; 5-3 PARED NEGRA
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |  ======                        |
;   | ########                       |
;   | ########  ---                  |
;   | #######                        |
;   | #######        %%%%            |
;   | ######                         |
;   |  #####              ----       |
;   |  ####                          |
;   |   ###                    T---  |
;   |   ##                     r     |
;   |                          r     |
;   |                          r     |
;   |           f              r     |
;   |                          r     |
;   |=====   %%%%   ===   %%%% ----  |
;   |#####          ###              |
;   |####            #               |
;   |####                            |
sc14:    db 1,1,$0F,1,8,144
        db 31,130,161,31,25,226,31,24,226,32,67,31,19,194,31,25,194,224,105,31,13,162,31,27
        db 130,31,14,99,31,9,98,31,29,66,31,20,5,67,128,34,31,21,4,31,31,4,31,31
        db 4,31,16,10,31,14,4,31,31,4,128,129,64,105,64,65,64,105,0,99,32,130,31,10
        db 66,31,14,98,31,12,2,31,15,98,31,28
        db 14,112,120,48,192,40,0,0         ; murcielago
        db 14,80,72,64,208,30,0,0           ; murcielago
        db 6,160,48,48,0,70,0,40            ; piedra
        db 6,104,32,32,0,80,0,70            ; piedra
        db 13,24,32,0,0,0,0,0               ; bandera
        db 0
; 6-1 TECHO DEL MUNDO
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                  f             |
;   |                                |
;   |                %%%%           =|
;   |                              =#|
;   |           ---        ---    =##|
;   |                            ====|
;   |====iiii    ====iiiiiiiiii==####|
;   |########    ####################|
;   |#######      ###################|
;   |#####          #################|
sc15:    db 2,5,$47,2,8,144
        db 31,255,31,147,10,31,61,105,31,11,1,31,30,1,2,31,11,67,224,67,96,1,34,31
        db 28,225,107,96,97,235,43,33,226,98,96,226,226,226,66,160,226,226,226,31,10,226,226,2
        db 3,184,146,136,200,2,0,0          ; lobo
        db 12,0,24,0,0,60,0,50              ; rayo
        db 7,216,136,216,136,90,2,40        ; bola de nieve
        db 0
; 6-2 TECHO DEL MUNDO
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                 f              |
;   |               ----             |
;   |        A                       |
;   |       (H)                    ==|
;   |       (H)            =====   ##|
;   |        I      %%%%   #####   ##|
;   |=====  =====^        =#####%%%##|
;   |#####  #######      ######    ##|
;   |#####^^#######      ######    ##|
;   |##############^^^^^^######^^^^##|
sc16:    db 2,5,$47,3,16,144
        db 31,255,31,146,10,31,29,99,31,21,13,31,30,14,15,16,31,20,33,192,14,15,16,31
        db 12,129,64,34,224,17,160,105,64,130,64,34,129,32,129,8,224,1,130,73,194,32,194,160
        db 162,96,194,40,194,160,162,96,226,226,168,162,104,34
        db 10,0,16,0,0,0,0,60               ; alud
        db 11,0,16,0,0,24,0,0               ; polvo
        db 11,0,16,0,0,78,0,0               ; polvo
        db 11,0,16,0,0,132,0,0              ; polvo
        db 0
; 6-3 TECHO DEL MUNDO
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                       =====    |
;   |                      #######   |
;   |            f     --- #######   |
;   |                                |
;   |           ----                 |
;   |                                |
;   |      ----          ----        |
;   |                                |
;   |                                |
;   |     ====================T---   |
;   |                         r      |
;   |                         r      |
;   |                         r      |
;   |                         r    f |
;   |=====  iiii  %%%%   =========== |
;   |#####  ####         ##########  |
;   |#####   ##           ########   |
;   |####    ##            ######    |
sc17:    db 2,5,$47,2,8,144
        db 31,151,129,31,26,194,31,15,10,128,67,0,194,31,46,99,31,55,99,31,10,99,31,77
        db 225,225,97,5,67,31,28,4,31,31,4,31,31,4,31,31,4,96,10,0,129,32,107,32
        db 105,64,225,65,0,130,32,98,31,9,226,34,32,130,64,34,31,11,226,64,98,96,34,31
        db 12,162,96
        db 12,0,24,0,0,80,0,70              ; rayo
        db 14,96,48,48,128,50,0,0           ; murcielago
        db 15,128,128,128,0,70,0,30         ; carambano
        db 13,200,32,0,0,0,0,0              ; bandera
        db 0
; Portada
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                                |
;   |                       ====     |
;   |                     ==#####    |
;   |                   ==########=  |
;   |                  =###########==|
;   |                ==##############|
;   |    A          =################|
;   |   (H)        =#################|
;   |   (H)     ====#################|
;   |    I    ==#####################|
;   |=========#######################|
;   |################################|
sc18:    db 2,5,$47,1,208,88
        db 31,255,31,120,97,31,26,33,130,31,23,33,226,1,31,20,1,226,66,33,31,16,33,226
        db 162,96,13,31,10,1,226,226,64,14,15,16,224,1,226,226,2,64,14,15,16,128,97,226
        db 226,2,96,17,96,33,226,226,130,225,1,226,226,226,226,226,226,194
        db 8,96,136,96,96,1,0,0             ; yeti
        db 3,8,162,8,8,1,0,0                ; lobo
        db 4,24,104,24,24,1,1,0             ; aguila
        db 13,192,88,0,0,0,0,0              ; bandera
        db 0

; ---------------------------------------------------------------------
;  Dibujos de los personajes: bytes de ancho, filas y los datos. Los que
;  tienen dos posiciones van seguidos. No separarlos: las mascaras siguen
;  el mismo orden a partir de MASKS.
; ---------------------------------------------------------------------
; ALPINISTA: de pie
s_std:  db 2,16
        db %00000111,%10000000
        db %00001111,%11000000
        db %00001111,%11000000
        db %00001011,%01000000
        db %00000100,%10000000
        db %00110111,%10000000
        db %01111111,%10000000
        db %01111011,%11000000
        db %01110111,%11100000
        db %01110111,%10100000
        db %00110111,%10000000
        db %00000111,%10000000
        db %00000111,%11000000
        db %00001100,%11000000
        db %00001100,%11000000
        db %00001110,%11100000
; andando, pierna adelante
s_wk1:  db 2,16
        db %00000111,%10000000
        db %00001111,%11000000
        db %00001111,%11000000
        db %00001011,%01000000
        db %00000100,%10000000
        db %00110111,%10000000
        db %01111111,%10000000
        db %01111011,%11010000
        db %01110111,%11110000
        db %01110111,%10000000
        db %00110111,%10000000
        db %00000111,%10000000
        db %00000111,%11000000
        db %00001100,%11100000
        db %00111000,%00110000
        db %00110000,%00111000
; andando, piernas juntas
s_wk2:  db 2,16
        db %00000111,%10000000
        db %00001111,%11000000
        db %00001111,%11000000
        db %00001011,%01000000
        db %00000100,%10000000
        db %00110111,%10000000
        db %01111111,%10000000
        db %01111011,%10000000
        db %01110111,%10000000
        db %01110111,%11000000
        db %00110111,%10000000
        db %00000111,%10000000
        db %00000111,%10000000
        db %00000111,%00000000
        db %00001111,%00000000
        db %00001111,%10000000
; saltando
s_jmp:  db 2,16
        db %00000111,%10001000
        db %00001111,%11011000
        db %00001111,%11010000
        db %00001011,%01110000
        db %00000100,%11100000
        db %00110111,%11000000
        db %01111111,%10000000
        db %01111011,%10000000
        db %01110111,%10000000
        db %01110111,%10000000
        db %00110111,%11000000
        db %00000111,%11100000
        db %00011111,%10110000
        db %00110000,%00110000
        db %00100000,%00011000
        db %00000000,%00000000
; trepando por la cuerda
s_clb:  db 2,16
        db %00000001,%10110000
        db %00000011,%10110000
        db %00000111,%10110000
        db %00001111,%10100000
        db %00001111,%11000000
        db %00001111,%11100000
        db %00011111,%11100000
        db %00110111,%11100000
        db %00110111,%11100000
        db %00010111,%11100000
        db %00000111,%11100000
        db %00000111,%11000000
        db %00001110,%11000000
        db %00001100,%11000000
        db %00000001,%11000000
        db %00000001,%10000000
; caido
s_ded:  db 2,16
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000110
        db %00111100,%00001110
        db %01111110,%11011100
        db %11111111,%01111100
        db %10111111,%11111111
        db %10111111,%11110111
        db %01111110,%11110011
        db %00000000,%00000000
; en la cumbre, con la bandera
s_win:  db 2,16
        db %00000111,%10011111
        db %00001111,%11011111
        db %00001111,%11011111
        db %00001011,%01010000
        db %01000100,%10010000
        db %01100111,%10110000
        db %00110111,%11111000
        db %00011111,%11110000
        db %00000111,%11000000
        db %00000111,%10000000
        db %00000111,%10000000
        db %00000111,%10000000
        db %00000111,%11000000
        db %00001100,%11000000
        db %00001100,%11000000
        db %00001110,%11100000
; OSO 1
s_bear: db 3,16
        db %00000000,%00000000,%00000000
        db %00000000,%00000110,%00110000
        db %00000111,%11100111,%11111100
        db %00111111,%11111011,%11111100
        db %01111111,%11111101,%11101110
        db %01111111,%11111111,%11111110
        db %01111111,%11111111,%11111111
        db %01111111,%11111111,%11111011
        db %01111111,%11111111,%11111000
        db %01111111,%11111111,%11100000
        db %01111111,%11111111,%11000000
        db %00111111,%11111111,%11000000
        db %00111111,%00001111,%11000000
        db %00111110,%00000111,%11000000
        db %00111100,%00000111,%10000000
        db %00111110,%00000111,%11000000
; OSO 2
s_bear2:db 3,16
        db %00000000,%00000000,%00000000
        db %00000000,%00000110,%00110000
        db %00000111,%11100111,%11111100
        db %00111111,%11111011,%11111100
        db %01111111,%11111101,%11101110
        db %01111111,%11111111,%11111110
        db %01111111,%11111111,%11111111
        db %01111111,%11111111,%11111011
        db %01111111,%11111111,%11111000
        db %01111111,%11111111,%11100000
        db %01111111,%11111111,%11000000
        db %00111111,%11111111,%11000000
        db %00111111,%10011111,%11100000
        db %00011110,%11101110,%11110000
        db %00001111,%01000111,%01110000
        db %00001111,%10000111,%10000000
; JABALI 1
s_boar: db 2,12
        db %00001010,%10000000
        db %00111111,%11100000
        db %01111111,%11110100
        db %01111111,%11111110
        db %11111111,%11101111
        db %11111111,%11111111
        db %01111111,%11111101
        db %01111111,%11111010
        db %01111111,%11110000
        db %00111100,%11110000
        db %00110000,%01100000
        db %00111000,%01110000
; JABALI 2
s_boar2:db 2,12
        db %00001010,%10000000
        db %00111111,%11100000
        db %01111111,%11110100
        db %01111111,%11111110
        db %11111111,%11101111
        db %11111111,%11111111
        db %01111111,%11111101
        db %01111111,%11111010
        db %01111111,%11110000
        db %00111100,%11110000
        db %00011101,%10110000
        db %00001101,%00011000
; LOBO 1
s_wolf: db 3,14
        db %00000000,%00000000,%00100100
        db %00000000,%00000000,%00111100
        db %10000000,%00000000,%00111110
        db %11000000,%00000000,%01111011
        db %01100001,%11111110,%11111111
        db %01111111,%11111111,%11111100
        db %00111111,%11111111,%11111110
        db %00111111,%11111111,%11110000
        db %00111111,%11111111,%11000000
        db %00111110,%00011111,%10000000
        db %00111000,%00001110,%00000000
        db %01110000,%00000110,%00000000
        db %01100000,%00000110,%00000000
        db %01110000,%00000111,%00000000
; LOBO 2
s_wolf2:db 3,14
        db %00000000,%00000000,%00100100
        db %00000000,%00000000,%00111100
        db %10000000,%00000000,%00111110
        db %11000000,%00000000,%01111011
        db %01100001,%11111110,%11111111
        db %01111111,%11111111,%11111100
        db %00111111,%11111111,%11111110
        db %00111111,%11111111,%11110000
        db %00111111,%11111111,%11000000
        db %00111110,%00011111,%10000000
        db %00011110,%00111110,%00000000
        db %00011011,%01100111,%00000000
        db %00001101,%11000001,%10000000
        db %00001110,%11000001,%11000000
; AGUILA 1
s_eagl: db 3,14
        db %00011000,%00000000,%11000000
        db %00011110,%00000001,%11000000
        db %00001111,%10000011,%11000000
        db %00001111,%11000111,%11000000
        db %00000111,%11101111,%10000000
        db %00000011,%11111111,%10000000
        db %00000001,%11111111,%10111000
        db %00111000,%11111111,%11110110
        db %00011111,%11111111,%11111101
        db %00001111,%11111111,%11110011
        db %00000011,%11111111,%11000000
        db %00000000,%11111110,%00000000
        db %00000000,%01010000,%00000000
        db %00000000,%11011000,%00000000
; AGUILA 2
s_eagl2:db 3,14
        db %00000000,%00000000,%00000000
        db %00000000,%00000000,%00000000
        db %00000000,%00000000,%00111000
        db %00111000,%01111111,%11110110
        db %00011111,%11111111,%11111110
        db %00001111,%11111111,%11110011
        db %00000111,%11111111,%11100000
        db %00001111,%11111111,%11000000
        db %00011111,%11011111,%10000000
        db %00111111,%00011111,%00000000
        db %00111100,%00011110,%00000000
        db %01110000,%00011100,%00000000
        db %01100000,%00011000,%00000000
        db %01000000,%00010000,%00000000
; MURCIELAGO 1
s_bat:  db 2,10
        db %11000000,%00000011
        db %11110010,%01001111
        db %11111101,%10111111
        db %11111111,%11111111
        db %11111110,%01111111
        db %11011111,%11111011
        db %10001111,%11110001
        db %00000111,%11100000
        db %00000001,%10000000
        db %00000000,%00000000
; MURCIELAGO 2
s_bat2: db 2,10
        db %00000000,%00000000
        db %00000010,%01000000
        db %00000001,%10000000
        db %00000111,%11100000
        db %00011101,%10111000
        db %01111111,%11111110
        db %11111111,%11111111
        db %11110111,%11101111
        db %11000011,%11000011
        db %10000001,%10000001
; PIEDRA
s_rock: db 2,14
        db %00000111,%11000000
        db %00011000,%01110000
        db %00100000,%00111000
        db %01000110,%00011100
        db %01000000,%00001100
        db %10000001,%00001111
        db %10000000,%00001111
        db %10011000,%00011111
        db %10000000,%00111110
        db %01000000,%10111110
        db %01100000,%01111110
        db %00111011,%11111100
        db %00011111,%11111000
        db %00000111,%11100000
; BOLA DE NIEVE
s_ball: db 2,16
        db %00000111,%11100000
        db %00011000,%00011000
        db %00100000,%00000100
        db %01001100,%00000010
        db %01010000,%00000010
        db %10000000,%00000001
        db %10000000,%01000001
        db %10010000,%00000001
        db %10000000,%00010001
        db %10000010,%00000001
        db %10000000,%00000011
        db %01000000,%01000110
        db %01001000,%00001110
        db %00100000,%00111100
        db %00011001,%11110000
        db %00000111,%11100000
; BOLA QUE TIRA EL YETI
s_shot: db 1,8
        db %00111100
        db %01000010
        db %10100001
        db %10000001
        db %10000011
        db %10000111
        db %01111110
        db %00111100
; CARAMBANO
s_icic: db 1,16
        db %11111111
        db %10111101
        db %10101101
        db %01001101
        db %01011101
        db %01011101
        db %01011100
        db %00101100
        db %00101100
        db %00101000
        db %00101000
        db %00011000
        db %00011000
        db %00010000
        db %00010000
        db %00010000
; YETI 1
s_yeti: db 3,24
        db %00000001,%11111110,%00000000
        db %00000110,%00000001,%10000000
        db %00001000,%00000000,%01000000
        db %00010001,%11111110,%00100000
        db %00010010,%11011001,%00100000
        db %00110010,%11011001,%00110000
        db %01010010,%00000001,%00101000
        db %10011001,%01111010,%01100100
        db %10001001,%10110110,%01000100
        db %10000111,%00000011,%10000100
        db %10000000,%00000000,%00000010
        db %10000010,%00000010,%00000010
        db %01000100,%00000001,%00000100
        db %01000100,%10001001,%00000100
        db %01001000,%00000000,%10001000
        db %00110100,%00000000,%10110000
        db %00100100,%01000001,%00010000
        db %00111100,%00000001,%11100000
        db %00000100,%00000001,%00000000
        db %00000100,%00100001,%00000000
        db %00000100,%01010001,%00000000
        db %00001000,%10001000,%10000000
        db %00001000,%10001000,%10000000
        db %00001111,%10001111,%10000000
; YETI 2
s_yeti2:db 3,24
        db %00000001,%11111110,%00000000
        db %00000110,%00000001,%10000000
        db %00001000,%00000000,%01000000
        db %00010001,%11111110,%00100000
        db %00010010,%11011001,%00100000
        db %00110010,%11011001,%00110000
        db %01010010,%00000001,%00101000
        db %10011001,%01111010,%01100100
        db %10001001,%10110110,%01000100
        db %10000111,%00000011,%10000100
        db %10000000,%00000000,%00000010
        db %10000010,%00000010,%00000010
        db %01000100,%00000001,%00000100
        db %01000100,%10001001,%00000100
        db %01001000,%00000000,%10001000
        db %00110100,%00000000,%10110000
        db %00100100,%01000001,%00010000
        db %00111100,%00000001,%11100000
        db %00000100,%00000001,%00000000
        db %00000100,%00100001,%00000000
        db %00001000,%01010001,%00000000
        db %00001000,%10010000,%10000000
        db %00001111,%10001000,%10000000
        db %00000000,%00001111,%10000000
; YETI tirando nieve
s_yeti3:db 3,24
        db %01100001,%11111110,%00011000
        db %10010110,%00000001,%10100100
        db %10011000,%00000000,%01100100
        db %10010001,%11111110,%00100100
        db %10010010,%11011001,%00100100
        db %10001010,%11011001,%01000100
        db %01001010,%00000001,%01001000
        db %01000101,%01111010,%10001000
        db %00100011,%10110111,%00010000
        db %00100001,%00000010,%00010000
        db %00010000,%00000000,%00100000
        db %00001000,%00000000,%01000000
        db %00000100,%00000001,%00000000
        db %00000100,%10001001,%00000000
        db %00000100,%00000001,%00000000
        db %00000100,%00000001,%00000000
        db %00000100,%01000001,%00000000
        db %00000100,%00000001,%00000000
        db %00000100,%00000001,%00000000
        db %00000100,%00100001,%00000000
        db %00000100,%01010001,%00000000
        db %00001000,%10001000,%10000000
        db %00001000,%10001000,%10000000
        db %00001111,%10001111,%10000000
; TRONCO
s_log:  db 3,8
        db %01111111,%11111111,%11111110
        db %10010000,%00000000,%00001001
        db %10101001,%11110000,%11001011
        db %10101000,%00000000,%00001011
        db %10101000,%01111001,%11101011
        db %10010000,%00000000,%00001001
        db %01111111,%11111111,%11111110
        db %00111100,%00111100,%01111000
; RAYO
s_bolt: db 2,16
        db %00000001,%10000000
        db %00000011,%10000000
        db %00000111,%00000000
        db %00001110,%00000000
        db %00011100,%00000000
        db %00111111,%11000000
        db %00111111,%11000000
        db %00000011,%10000000
        db %00000111,%00000000
        db %00001110,%00000000
        db %00011111,%11000000
        db %00011111,%11000000
        db %00000011,%00000000
        db %00000011,%00000000
        db %00000001,%10000000
        db %00000001,%10000000
; CHISPAS: ahi va a caer un rayo
s_sprk: db 2,8
        db %10001001,%00010010
        db %01001001,%00100100
        db %00100000,%00000100
        db %11000111,%10001110
        db %00010011,%00100000
        db %00100100,%10010000
        db %01000100,%10001000
        db %00000100,%01000000
; BANDERA 1
s_flag: db 2,16
        db %10000000,%00000000
        db %11100000,%00000000
        db %11111111,%00000000
        db %11111111,%11001100
        db %11111111,%11111110
        db %11111111,%11111110
        db %11111111,%11111110
        db %11100111,%11111110
        db %10000000,%01111000
        db %10000000,%00000000
        db %10000000,%00000000
        db %10000000,%00000000
        db %10000000,%00000000
        db %10000000,%00000000
        db %10000000,%00000000
        db %11100000,%00000000
; BANDERA 2
s_flag2:db 2,16
        db %10000000,%00000000
        db %10001110,%00000000
        db %11111111,%10000000
        db %11111111,%11110000
        db %11111111,%11111100
        db %11111111,%11111100
        db %11111111,%11111100
        db %11110011,%11111100
        db %10000000,%11110000
        db %10000000,%00000000
        db %10000000,%00000000
        db %10000000,%00000000
        db %10000000,%00000000
        db %10000000,%00000000
        db %10000000,%00000000
        db %11100000,%00000000
; POLVO DEL ALUD
s_puff: db 2,16
        db %00000110,%00110000
        db %00011001,%11001000
        db %00100000,%00000110
        db %01000010,%00000010
        db %01000000,%00001010
        db %10001000,%00000001
        db %10000000,%00100001
        db %01000000,%00000110
        db %01001000,%01001000
        db %10000000,%00000100
        db %10000001,%00000010
        db %10010000,%00001010
        db %01000001,%00000010
        db %01100000,%00000100
        db %00011001,%10011000
        db %00000110,%01100000
sprend: db 0

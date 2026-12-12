; =====================================================================
;  GOLIAT - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Juego de plataformas original para ZX Spectrum 48K (funciona igual en
;  un 128K). Se usa desde GOLIAT.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" (4 caracteres por cada 3 bytes) y lo copia a 45056.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    45056  prepara el generador de numeros al azar
;    45059  juega una partida completa; devuelve en BC los puntos / 10
;    45062  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;    45064  dibuja el titulo y los personajes en la presentacion
;    45067  1 = leer tambien el joystick Kempston (lo escribe BASIC)
;    45068  fase en la que empieza la partida (1-4; normalmente 1)
;    45069  1 = TOMI no muere al chocar (truco para practicar)
;    45070  toca una vez la musica de la presentacion; vuelve antes si se pulsa una tecla
;    45073  1 = vidas infinitas (para probar la dificultad), 0 = normal
;    45074  dibuja el motivo de la portada (vigas, TOMI, ANA y GOLIAT)
;
;  La historia: GOLIAT, un coloso mecanico, se ha hecho con la fundicion
;  y tiene atrapada a ANA, la ingeniera. TOMI, el remachador, sube a por
;  ella en cuatro fases:
;    1 LA FUNDICION  vigas inclinadas; GOLIAT lanza engranajes que ruedan
;                    cuesta abajo, bajan a veces por las escaleras y, al
;                    caer en el horno, sueltan chispas que persiguen. Los
;                    dos primeros de cada vida (muy deprisa) y luego uno de
;                    cada cuatro caen en diagonal atravesando las vigas
;                    hasta el suelo.
;    2 EL ANDAMIO    subida vertical por escaleras; caen remaches desde
;                    arriba y las tomas de vapor soplan cada poco.
;    3 LA CADENA     cintas transportadoras que cambian de sentido, cajas
;                    que viajan en ellas y dos ascensores (uno sube y otro
;                    baja). Arriba del todo el ascensor aplasta.
;    4 EL NUCLEO     quita los 8 fusibles del nucleo y GOLIAT se apaga y
;                    se desploma. Luego todo vuelve a empezar mas dificil.
;  Saltar un peligro da 100 puntos (los puntos se ven un momento); la llave gigante rompe engranajes,
;  chispas y cajas durante unos segundos (300, 500 u 800 puntos) pero con
;  ella no se puede saltar ni subir escaleras. Los objetos (maletin,
;  casco y aceitera) dan 300, 500 y 800. La bonificacion baja con el
;  tiempo; si llega a 0 se pierde una vida. Caer desde mas de 20 pixeles
;  tambien mata. Se empieza con 5 vidas;
;  una vida extra a los 10000 puntos.
;
;  Pantalla: filas 0 y 1 marcador; el juego usa los pixeles 16 a 191.
;  Los personajes son de 16 x 16 pixeles y se mueven de pixel en pixel;
;  Y es la fila de sus pies (la de encima del suelo que pisan). El fondo
;  se guarda entero en BGSCR/BGATT: para borrar un personaje se copia su
;  rectangulo desde ahi, y se dibuja con OR. Cada personaje pinta del
;  color suyo solo las celdas vacias del fondo. El juego avanza a 25
;  pasos por segundo (uno cada dos interrupciones).
; =====================================================================

EMPTY   EQU $07         ; atributo de una celda vacia
NOBJ    EQU 16          ; objetos (0 TOMI, 1 llave, 2 ANA, 3.. el resto)
OBJ     EQU $E300       ; NOBJ x 16 bytes
FLOORY  EQU $E100       ; suelos: 32 columnas x 8 alturas ($FF libre)
FLOORD  EQU $E200       ; de cada suelo: bits 0-1 cuesta abajo (1 der,
                        ; 2 izq), bits 4-5 cinta transportadora (1-2)
LADS    EQU $E400       ; escaleras: columna, arriba, abajo, rota ($FF fin)
ITEMS   EQU $E440       ; objetos: tipo, x, y, numero (12 x 4)
NITEM   EQU 12
CONVL   EQU $E480       ; celdas de las cintas: columna, y, cinta ($FF fin)
BGATT   EQU $E500       ; copia de los atributos del fondo
BGSCR   EQU $E800       ; copia de los pixeles del fondo
BGHI    EQU $A8         ; BGSCR - $4000 (byte alto)
BGAHI   EQU $8D         ; BGATT - $5800 (byte alto)

; Campos de un objeto (IX)
OT      EQU 0           ; tipo
OX      EQU 1           ; x (pixel izquierdo, par, 0-238)
OY      EQU 2           ; y de los pies
OS      EQU 3           ; estado
OD      EQU 4           ; sentido (0 derecha, 1 izquierda)
OF      EQU 5           ; contador de animacion
OC      EQU 6           ; salto que ya dio puntos / cuenta
ODR     EQU 7           ; 1 = esta dibujado en OOX, OOY
OOX     EQU 8
OOY     EQU 9
OSPL    EQU 10          ; dibujo (0 = no se ve)
OSPH    EQU 11
OA      EQU 12          ; color; bit 7 = dibujo dado la vuelta
OV      EQU 13          ; velocidad vertical
OP      EQU 14          ; parametro (fin de la escalera, deriva)
OQ      EQU 15          ; ha rebotado / vapor activo

TPLY    EQU 1
TWR     EQU 2
TANA    EQU 3
THEART  EQU 4
TCOG    EQU 5           ; 5 a 10 hacen dano
TSPK    EQU 6
TBOLT   EQU 7
TCRATE  EQU 8
TSTM    EQU 9
TFLM    EQU 10
TLIFT   EQU 11
TPOOF   EQU 12
TPTS    EQU 13          ; puntos que se ven un momento

JLEN    EQU 15          ; pasos de la tabla del salto
WRTIME  EQU 200         ; pasos que dura la llave (8 s)
MAXCOG  EQU 6
DIAGP   EQU 64          ; probabilidad (de 256) de un engranaje en diagonal
PTST    EQU 25          ; pasos que se ven los puntos (1 s)

        ORG 45056
        jp setup
        jp game
hiscore: dw 0
        jp titlegfx
kempf:  db 0
startph: db 1           ; 45068: fase en la que empieza la partida (1-4)
invul:  db 0            ; 45069: 1 = los choques no matan (truco)
        jp tmusic       ; 45070: musica de la presentacion
inflv:  db 0            ; 45073: 1 = vidas infinitas (para probar)
        jp titleart     ; 45074: dibuja el motivo de la portada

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

; HL baja una linea de pixeles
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

; B = fila, C = columna (celdas) -> HL en la pantalla / en los atributos
celladdr: ld a,b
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
attrad: ld a,b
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

; A = x -> C = columna del centro del personaje
ocolumn: add a,8
        rrca
        rrca
        rrca
        and $1F
        ld c,a
        ret

; A = caracter, B = fila, C = columna, color en (pattr); C avanza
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
        call celladdr
        push bc
        ld b,8
pc1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pc1
        pop bc
        call attrad
        ld a,(pattr)
        ld (hl),a
        pop hl
        pop de
        pop bc
        inc c
        ret

; HL = texto terminado en 0
prints: ld a,(hl)
        or a
        ret z
        call putch
        inc hl
        jr prints

; A = caracter al doble de tamano (2 x 2 celdas), B = fila, C = columna
putbig: push bc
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
        push bc
        ld a,b
        add a,a
        add a,a
        add a,a
        ld b,a
        ld a,c
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,8
pb1:    push af
        ld a,(de)
        inc de
        push de
        ld h,a
        ld l,8
pb2:    sla h
        push af
        rl e
        rl d
        pop af
        rl e
        rl d
        dec l
        jr nz,pb2
        push de
        call pixad
        pop de
        ld (hl),d
        inc l
        ld (hl),e
        dec l
        call nextln
        ld (hl),d
        inc l
        ld (hl),e
        inc b
        inc b
        pop de
        pop af
        dec a
        jr nz,pb1
        pop bc
        call attrad
        ld a,(pattr)
        ld (hl),a
        inc l
        ld (hl),a
        ld de,31
        add hl,de
        ld (hl),a
        inc l
        ld (hl),a
        pop hl
        pop de
        pop bc
        inc c
        inc c
        ret

; HL = texto grande, B = fila, C = columna
pbigs:  ld a,(hl)
        or a
        ret z
        call putbig
        inc hl
        jr pbigs

; HL = numero -> 5 cifras
pnum5:  ld de,10000
        call pdig
        ld de,1000
        call pdig
pnum3:  ld de,100
        call pdig
pnum2:  ld de,10
        call pdig
        ld a,l
        add a,'0'
        jp putch
pdig:   ld a,'0'-1
pd1:    inc a
        or a
        sbc hl,de
        jr nc,pd1
        add hl,de
        jp putch

; Borra la pantalla
cls:    ld hl,$4000
        ld de,$4001
        ld bc,6143
        ld (hl),0
        ldir
        ld hl,$5800
        ld de,$5801
        ld bc,767
        ld (hl),EMPTY
        ldir
        ret

; Guarda la pantalla como fondo
savebg: ld hl,$4000
        ld de,BGSCR
        ld bc,6144
        ldir
        ld hl,$5800
        ld de,BGATT
        ld bc,768
        ldir
        ret

; B = primera fila, C = filas: las devuelve del fondo a la pantalla
restrows: push bc
        ld c,0
        call celladdr
        ld c,8
rr1:    push hl
        ld a,h
        add a,BGHI
        ld d,a
        ld e,l
        ex de,hl
        push bc
        ld bc,32
        ldir
        pop bc
        pop hl
        inc h
        dec c
        jr nz,rr1
        pop bc
        push bc
        ld c,0
        call attrad
        ld a,h
        add a,BGAHI
        ld d,a
        ld e,l
        ex de,hl
        ld bc,32
        ldir
        pop bc
        inc b
        dec c
        jr nz,restrows
        ret

; ---------------------------------------------------------------------
;  Dibujo de los personajes
; ---------------------------------------------------------------------
; B = y arriba, C = x, (srows) filas -> HL atributo de la primera celda,
; B filas de celdas, C columnas
attrbox: ld a,(srows)
        dec a
        add a,b
        srl a
        srl a
        srl a
        cp 24
        jr c,ab1
        ld a,23
ab1:    ld e,a
        ld a,b
        srl a
        srl a
        srl a
        ld d,a
        ld a,e
        sub d
        inc a
        push af
        ld l,d
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,c
        srl a
        srl a
        srl a
        or l
        ld l,a
        ld de,$5800
        add hl,de
        ld a,c
        and 7
        ld c,2
        jr z,ab2
        inc c
ab2:    pop af
        ld b,a
        ret

; IX: borra el objeto de donde se dibujo (copia el fondo). ODR = filas
rest:   ld a,(ix+ODR)
        or a
        ret z
        ld (srows),a
        ld (ix+ODR),0
        ld b,(ix+OOY)
        ld c,(ix+OOX)
        push bc
        call pixad
        ld a,(srows)
        ld b,a
rs1:    ld a,h
        add a,BGHI
        ld d,a
        ld e,l
        ld a,(de)
        ld (hl),a
        inc e
        inc l
        ld a,(de)
        ld (hl),a
        inc e
        inc l
        ld a,(de)
        ld (hl),a
        dec l
        dec l
        call nextln
        djnz rs1
        pop bc
        call attrbox
ar1:    push bc
        push hl
ar2:    ld a,h
        add a,BGAHI
        ld d,a
        ld e,l
        ld a,(de)
        ld (hl),a
        inc hl
        dec c
        jr nz,ar2
        pop hl
        ld de,32
        add hl,de
        pop bc
        djnz ar1
        ret

; IX: dibuja el objeto en su sitio; de cada tipo solo las filas con
; dibujo (tabla shtab: filas vacias arriba, filas)
drwo:   ld a,(ix+OT)
        or a
        ret z
        ld l,(ix+OSPL)
        ld h,(ix+OSPH)
        ld a,h
        or l
        ret z
        push hl
        ld a,(ix+OT)
        add a,a
        ld e,a
        ld d,0
        ld hl,shtab-2
        add hl,de
        ld c,(hl)
        inc hl
        ld a,(hl)
        ld (srows),a
        pop hl
        ld a,c
        add a,a
        add a,l
        ld l,a
        jr nc,dw1
        inc h
dw1:    ld a,(ix+OY)
        sub 16
        ret c
        cp 16
        ret c
        add a,c
        cp 192
        ret nc
        ld b,a
        ld a,192
        sub b
        ld e,a
        ld a,(srows)
        cp e
        jr c,dw2
        ld a,e
        ld (srows),a
dw2:    ld (ix+ODR),a
        ld c,(ix+OX)
        ld (ix+OOY),b
        ld (ix+OOX),c
        push bc
        ld a,(ix+OA)
        call sprite
        pop bc
        ld a,(ix+OA)
        ; B = y arriba, C = x, A = color: pinta las celdas vacias del fondo
attrpaint: and $7F
        ld (pcol),a
        call attrbox
ap1:    push bc
        push hl
ap2:    ld a,h
        add a,BGAHI
        ld d,a
        ld e,l
        ld a,(de)
        cp EMPTY
        jr nz,ap3
        ld a,(pcol)
        ld (hl),a
ap3:    inc hl
        dec c
        jr nz,ap2
        pop hl
        ld de,32
        add hl,de
        pop bc
        djnz ap1
        ret

; Dibujo entero de 16 x 16 (presentacion y victoria)
sprite16: push af
        ld a,16
        ld (srows),a
        pop af
; HL = dibujo (2 bytes por fila), B = y arriba, C = x, (srows) filas,
; A bit 7 = dado la vuelta
sprite: and $80
        ld (smir),a
        ex de,hl
        call pixad
        ld a,(srows)
        ld b,a
        ld a,c
        and 7
        ld c,a
sp1:    push bc
        ld a,(de)
        inc de
        ld b,a
        ld a,(de)
        inc de
        push de
        ld e,a
        ld a,(smir)
        or a
        jr z,sp2
        ld a,e
        call rev
        ld d,a
        ld a,b
        call rev
        ld e,a
        ld b,d
sp2:    ld d,0
        ld a,c
        or a
        jr z,sp4
sp3:    srl b
        rr e
        rr d
        dec a
        jr nz,sp3
sp4:    ld a,(hl)
        or b
        ld (hl),a
        inc l
        ld a,(hl)
        or e
        ld (hl),a
        inc l
        ld a,(hl)
        or d
        ld (hl),a
        dec l
        dec l
        call nextln
        pop de
        pop bc
        djnz sp1
        ret

; A -> A con los bits al reves
rev:    push bc
        ld c,a
        ld b,8
rv1:    rr c
        rla
        djnz rv1
        pop bc
        ret

; Dibuja todos los objetos (TOMI y la llave juntos: se tocan siempre).
; TOMI y la llave van al final: si no, al borrar a ANA (o a otro que
; este pegado) se borraria tambien parte de TOMI
render: ld ix,OBJ
        call rest
        ld ix,OBJ+16
        call rest
        ld ix,OBJ+32
        ld b,NOBJ-2
rn1:    push bc
        call rest
        call drwo
        ld de,16
        add ix,de
        pop bc
        djnz rn1
        ld ix,OBJ
        call drwo
        ld ix,OBJ+16
        jp drwo

; HL = dibujo, B = y arriba, C = x (multiplo de 8), (xw) bytes de ancho,
; (xh) filas, (xflip) 1 = cabeza abajo: XOR en la pantalla y en el fondo
xorbg:  ld a,(xflip)
        or a
        jr z,xb0
        ld a,(xh)
        dec a
        ld e,a
        ld d,0
        ld a,(xw)
xbm:    add hl,de
        dec a
        jr nz,xbm
xb0:    ld (xsrc),hl
        call pixad
        ld a,(xh)
        ld b,a
xb1:    push bc
        push hl
        ld de,(xsrc)
        ld a,(xw)
        ld b,a
xb2:    ld a,(de)
        inc de
        ld c,a
        xor (hl)
        ld (hl),a
        ld a,h
        add a,BGHI
        ld h,a
        ld a,c
        xor (hl)
        ld (hl),a
        ld a,h
        sub BGHI
        ld h,a
        inc l
        djnz xb2
        ld a,(xflip)
        or a
        jr z,xb3
        ld a,(xw)
        add a,a
        ld c,a
        ld a,e
        sub c
        ld e,a
        jr nc,xb3
        dec d
xb3:    ld (xsrc),de
        pop hl
        call nextln
        pop bc
        djnz xb1
        ret

; Dibujo de 16 x 16 al fondo: HL dibujo, B y arriba, C x
xor16:  ld a,2
        ld (xw),a
        ld a,16
        ld (xh),a
        jr xorbg

; GOLIAT: HL = dibujo, en (mx, my)
xormon: ld a,(my)
        sub 32
        ld b,a
        ld a,(mx)
        ld c,a
        ld a,4
        ld (xw),a
        ld a,32
        ld (xh),a
        jr xorbg

; B = y arriba, C = x, D = alto, E = celdas de ancho, A = color
; (amode) 0: pinta las celdas vacias, 1: las de ese color vuelven a vacias
bgpaint: ld (pcol),a
        ld a,b
        add a,d
        dec a
        srl a
        srl a
        srl a
        ld d,a
        ld a,b
        srl a
        srl a
        srl a
        ld b,a
        ld a,d
        sub b
        inc a
        ld d,a
        ld a,c
        srl a
        srl a
        srl a
        ld c,a
        call attrad
bp1:    push hl
        ld b,e
bp2:    ld a,h
        add a,BGAHI
        ld h,a
        ld a,(amode)
        or a
        ld a,(hl)
        jr nz,bp3
        cp EMPTY
        jr nz,bp5
        ld a,(pcol)
        jr bp4
bp3:    ld c,a
        ld a,(pcol)
        cp c
        jr nz,bp5
        ld a,EMPTY
bp4:    ld (hl),a
        ld c,a
        ld a,h
        sub BGAHI
        ld h,a
        ld (hl),c
        jr bp6
bp5:    ld a,h
        sub BGAHI
        ld h,a
bp6:    inc hl
        djnz bp2
        pop hl
        push de
        ld de,32
        add hl,de
        pop de
        dec d
        jr nz,bp1
        ret

; Pinta (A) o borra los colores de GOLIAT
monattr: ld (amode),a
        ld a,(my)
        sub 32
        ld b,a
        ld a,(mx)
        ld c,a
        ld de,$2004
        ld a,$44
        jr bgpaint

; HL = dibujo nuevo de GOLIAT
setmon: ld de,(mfrm)
        or a
        sbc hl,de
        add hl,de
        ret z
        push hl
        ex de,hl
        call xormon
        pop hl
        ld (mfrm),hl
        jp xormon

; ---------------------------------------------------------------------
;  Suelos y escaleras
; ---------------------------------------------------------------------
; C = columna, B = y, E = margen -> acarreo si hay suelo a esa altura:
; A = su y, D = su FLOORD
floorfind: ld a,c
        cp 32
        jr nc,ffno
        rlca
        rlca
        rlca
        ld l,a
        ld h,FLOORY/256
        ld d,8
ff1:    ld a,(hl)
        cp $FF
        jr z,ffno
        sub b
        jr nc,ff2
        neg
ff2:    cp e
        jr c,ffyes
        jr z,ffyes
        inc l
        dec d
        jr nz,ff1
ffno:   or a
        ret
ffyes:  ld a,(hl)
        inc h
        ld d,(hl)
        scf
        ret

; C = columna, B = y antes, E = y despues: el suelo mas alto que se
; cruza al bajar -> acarreo, A = y, D = FLOORD
floorland: ld a,c
        cp 32
        jr nc,ffno
        rlca
        rlca
        rlca
        ld l,a
        ld h,FLOORY/256
        ld d,8
        ld a,$FF
        ld (flbest),a
fl1:    ld a,(hl)
        cp $FF
        jr z,fl3
        add a,2
        cp b
        jr c,fl2
        ld a,(hl)
        cp e
        jr z,fl1a
        jr nc,fl2
fl1a:   ld a,(flbest)
        cp (hl)
        jr c,fl2
        jr z,fl2
        ld a,(hl)
        ld (flbest),a
        inc h
        ld a,(hl)
        ld (flbestd),a
        dec h
fl2:    inc l
        dec d
        jr nz,fl1
fl3:    ld a,(flbest)
        cp $FF
        jr z,ffno
        ld a,(flbestd)
        ld d,a
        ld a,(flbest)
        scf
        ret

; HL -> segmentos de suelo: columna desde, hasta, y, pendiente (cuartos
; de pixel por columna), cinta. Los apunta en FLOORY y los dibuja.
bfloors: ld a,(hl)
        cp $FF
        jr nz,bf0
        inc hl
        ret
bf0:    ld (sc0),a
        inc hl
        ld a,(hl)
        ld (sc1),a
        inc hl
        ld a,(hl)
        ld (sy0),a
        inc hl
        ld a,(hl)
        ld (sdy),a
        inc hl
        ld a,(hl)
        ld (sfl),a
        inc hl
        push hl
        ld a,(sdy)
        ld c,0
        or a
        jr z,bf1
        ld c,1
        jp p,bf1
        ld c,2
bf1:    ld a,(sfl)
        rlca
        rlca
        rlca
        rlca
        or c
        ld (sdir),a
        ld a,(sc0)
        ld c,a
bf2:    ld a,(sc0)
        ld b,a
        ld a,c
        sub b
        ld b,a
        ld hl,0
        ld a,(sdy)
        ld e,a
        ld d,0
        bit 7,e
        jr z,bf3
        dec d
bf3:    ld a,b
        or a
        jr z,bf5
bf4:    add hl,de
        djnz bf4
bf5:    sra h
        rr l
        sra h
        rr l
        ld a,(sy0)
        add a,l
        ld b,a
        ld a,c
        rlca
        rlca
        rlca
        ld l,a
        ld h,FLOORY/256
bf6:    ld a,(hl)
        cp $FF
        jr z,bf7
        inc l
        jr bf6
bf7:    ld (hl),b
        inc h
        ld a,(sdir)
        ld (hl),a
        call girder
        ld a,(sfl)
        or a
        jr z,bf8
        ld hl,(convp)
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld (hl),a
        inc hl
        ld (hl),$FF
        ld (convp),hl
bf8:    ld a,(sc1)
        cp c
        jr z,bf9
        inc c
        jr bf2
bf9:    pop hl
        jp bfloors

; Dibuja una viga (o una cinta) en la columna C con la cara de arriba en B
girder: push bc
        push bc
        ld a,c
        add a,a
        add a,a
        add a,a
        ld c,a
        call pixad
        ld de,gtile
        ld a,(sfl)
        or a
        jr z,gi1
        ld de,ctile
gi1:    ld b,5
gi2:    ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        call nextln
        djnz gi2
        pop bc
        ld a,(sfl)
        or a
        ld a,(gattr)
        jr z,gi3
        ld a,$46
gi3:    ld e,a
        ld a,b
        add a,4
        srl a
        srl a
        srl a
        ld d,a
        ld a,b
        srl a
        srl a
        srl a
        ld b,a
        call attrad
        ld (hl),e
        ld b,d
        call attrad
        ld (hl),e
        pop bc
        ret

; HL -> escaleras: columna, y aproximada de arriba, rota
bladders: ld de,LADS
bl0:    ld a,(hl)
        cp $FF
        jr z,blend
        ld c,a
        inc hl
        ld b,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        ld (lbrk),a
        push de
        ld e,6
        call floorfind
        ld (lyt),a
        add a,10
        ld b,a
        ld e,191
        call floorland
        ld (lyb),a
        pop de
        ld a,c
        ld (de),a
        inc de
        ld a,(lyt)
        ld (de),a
        inc de
        ld a,(lyb)
        ld (de),a
        inc de
        ld a,(lbrk)
        ld (de),a
        inc de
        push de
        call ladder
        pop de
        pop hl
        jr bl0
blend:  ld a,$FF
        ld (de),a
        inc hl
        ret

; Dibuja la escalera de la columna C entre (lyt) y (lyb)
ladder: ld a,c
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,(lyt)
        ld b,a
        call pixad
        ld a,(lyb)
        sub b
        ld e,a
        ld d,0
ld1:    ld a,(lbrk)
        or a
        jr z,ld2
        ld a,d
        cp 8
        jr c,ld2
        cp 16
        jr c,ld4
ld2:    ld a,d
        and 3
        cp 2
        ld a,$42
        jr nz,ld3
        ld a,$7E
ld3:    or (hl)
        ld (hl),a
ld4:    call nextln
        inc d
        ld a,d
        cp e
        jr nz,ld1
        ; color en las celdas vacias
        ld a,c
        rrca
        rrca
        rrca
        ld c,a
        ld a,(lyt)
        srl a
        srl a
        srl a
        ld b,a
        ld a,(lyb)
        dec a
        srl a
        srl a
        srl a
        ld d,a
ld5:    call attrad
        ld a,(hl)
        cp EMPTY
        jr nz,ld6
        ld (hl),$45
ld6:    ld a,b
        cp d
        ret z
        inc b
        jr ld5

; ---------------------------------------------------------------------
;  Teclado, joystick y sonido
; ---------------------------------------------------------------------
; Bits: 0 derecha (P, 8), 1 izquierda (O, 5), 2 abajo (A, 6), 3 arriba
; (Q, 7), 4 salto (ESPACIO, M, 0), 5 pausa (ENTER), 6 abandona
; (CAPS+ESPACIO). Con Kempston se le suman sus bits, que son los mismos.
readin: ld c,0
        ld a,$DF
        in a,($FE)
        rra
        jr c,ri1
        set 0,c
ri1:    rra
        jr c,ri2
        set 1,c
ri2:    ld a,$FB
        in a,($FE)
        rra
        jr c,ri3
        set 3,c
ri3:    ld a,$FD
        in a,($FE)
        rra
        jr c,ri4
        set 2,c
ri4:    ld a,$7F
        in a,($FE)
        ld b,a
        bit 2,a
        jr nz,ri5
        set 4,c
ri5:    ld a,$FE
        in a,($FE)
        rra
        ld a,b
        jr nc,ri6
        rra
        jr c,ri7
        set 4,c
        jr ri7
ri6:    rra
        jr c,ri7
        set 6,c
ri7:    ld a,$EF
        in a,($FE)
        rra
        jr c,ri8
        set 4,c
ri8:    rra
        rra
        jr c,ri9
        set 0,c
ri9:    rra
        jr c,ri10
        set 3,c
ri10:   rra
        jr c,ri11
        set 2,c
ri11:   ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,ri12
        set 1,c
ri12:   ld a,$BF
        in a,($FE)
        rra
        jr c,ri13
        set 5,c
ri13:   ld a,(kempf)
        or a
        jr z,ri14
        in a,($1F)
        and $1F
        or c
        ld c,a
ri14:   ld a,(kprev)
        cpl
        and c
        ld (kedge),a
        ld a,c
        ld (kprev),a
        ld (keys),a
        ret

; B = ciclos, C = semiperiodo (0 = ruido)
tone:   ld a,c
        or a
        jr z,noise
tn0:    ld a,$10
        out ($FE),a
        ld d,c
tn1:    dec d
        jr nz,tn1
        xor a
        out ($FE),a
        ld d,c
tn2:    dec d
        jr nz,tn2
        djnz tn0
        ret
noise:  call rnd
        and $10
        out ($FE),a
        ld c,12
nz1:    dec c
        jr nz,nz1
        djnz noise
        xor a
        out ($FE),a
        ret

; Un trozo del efecto de sonido en curso en cada paso del juego
playsfx: ld hl,(sfxp)
        ld a,h
        or l
        ret z
        ld b,(hl)
        ld a,b
        or a
        jr z,ps0
        inc hl
        ld c,(hl)
        inc hl
        ld (sfxp),hl
        jr tone
ps0:    ld (sfxp),a
        ld (sfxp+1),a
        ret

; HL = efecto, solo si no suena otro
sfxlow: ld de,(sfxp)
        ld a,d
        or e
        ret nz
        ld (sfxp),hl
        ret

; HL = melodia: semiperiodo (x26 T), ciclos (2 bytes); 0 = silencio de
; tantas interrupciones; $FF = fin
music:  ld a,(hl)
        cp $FF
        ret z
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        or a
        jr z,mu3
        ld l,a
        ld h,0
        ex de,hl
mu1:    ld a,$10
        call t16
        xor a
        call t16
        dec hl
        ld a,h
        or l
        jr nz,mu1
        jr mu4
mu3:    ld b,e
mu3a:   halt
        djnz mu3a
mu4:    pop hl
        jr music
t16:    out ($FE),a
        push de
t16a:   dec de
        ld a,d
        or e
        jr nz,t16a
        pop de
        ret

; Musica de la presentacion: suena una vez, o hasta que se pulsa una tecla (que
; sigue pulsada al volver, para que BASIC la lea con INKEY$). Al acabar, BASIC
; cambia de pantalla (titulo o instrucciones) y la vuelve a llamar
tmusic: ld hl,tsong
tm1:    xor a
        in a,($FE)
        cpl
        and $1F
        ret nz
        ld a,(hl)
        cp $FF
        ret z           ; fin de la melodia
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        or a
        jr z,tm3
        ld l,a
        ld h,0
        ex de,hl
tm2:    ld a,$10
        call t16
        xor a
        call t16
        in a,($FE)
        cpl
        and $1F
        jr nz,tm4
        dec hl
        ld a,h
        or l
        jr nz,tm2
tm3:    halt
        xor a
        in a,($FE)
        cpl
        and $1F
        jr nz,tm4
        djnz tm3
        pop hl
        jr tm1
tm4:    pop hl
        ret

; Espera al siguiente paso (dos interrupciones desde el anterior)
waittick: ld hl,23672
wt1:    ld a,(lastf)
        ld b,a
        ld a,(hl)
        sub b
        cp 2
        jr nc,wt2
        halt
        jr wt1
wt2:    cp 3
        jr c,wt3
        ld a,(lagc)
        inc a
        ld (lagc),a
        ld a,(hl)
        ld (lastf),a
        ret
wt3:    ld a,b
        add a,2
        ld (lastf),a
        ret

; B = pasos de espera (los objetos siguen dibujados)
waitn:  push bc
        call waittick
        pop bc
        djnz waitn
        ret

; ---------------------------------------------------------------------
;  Marcador
; ---------------------------------------------------------------------
drawhud: ld a,$42
        ld (pattr),a
        ld bc,0
        ld hl,t1up
        call prints
        ld c,12
        ld hl,trec
        call prints
        ld c,23
        ld hl,tnivel
        call prints
        ld bc,$0100
        ld hl,tvidas
        call prints
        ld c,9
        ld hl,tfase
        call prints
        ld c,20
        ld hl,tbonus
        call prints
        call drawhi
        call drawlives
        call drawbonus
        ld a,$47
        ld (pattr),a
        ld bc,$010E
        ld a,(phase)
        add a,'0'
        call putch
        ld bc,29
        ld a,(round)
        inc a
        ld l,a
        ld h,0
        call pnum2
drawscore: ld a,$47
        ld (pattr),a
        ld bc,4
        ld hl,(score)
pscore: call pnum5
        ld a,'0'
        jp putch
drawhi: ld a,$46
        ld (pattr),a
        ld bc,16
        ld hl,(hiscore)
        jr pscore
drawlives: ld a,$47
        ld (pattr),a
        ld bc,$0106
        ld a,(lives)
        ld l,a
        ld h,0
        jp pnum2
drawbonus: ld a,$46
        ld (pattr),a
        ld bc,$011A
        ld a,(bonus)
        ld l,a
        ld h,0
        call pnum2
        ld a,'0'
        call putch
        ld a,'0'
        jp putch

; DE = puntos / 10
addscore: ld hl,(score)
        add hl,de
        jr nc,as1
        ld hl,$FFFF
as1:    ld (score),hl
        ld a,(extraf)
        or a
        jr nz,as2
        ld de,1000
        or a
        sbc hl,de
        jr c,as2
        ld a,1
        ld (extraf),a
        ld hl,lives
        inc (hl)
        call drawlives
        ld hl,sfxextra
        ld (sfxp),hl
as2:    jp drawscore

; ---------------------------------------------------------------------
;  La partida
; ---------------------------------------------------------------------
game:   ld hl,0
        ld (score),hl
        ld (itaken),hl
        ld a,5
        ld (lives),a
        xor a
        ld (round),a
        ld (extraf),a
        ld a,(startph)
        ld (phase),a
        ld a,(23672)
        ld (lastf),a
gloop:  call startphase
        call playphase
        cp 2
        jr z,gquit
        cp 1
        jr z,gwin
        ld a,(inflv)
        or a
        jr nz,gloop
        ld hl,lives
        dec (hl)
        jr nz,gloop
        call gameover
        jr gquit
gwin:   ld hl,0
        ld (itaken),hl
        ld a,(phase)
        cp 4
        jr nz,gw1
        call victory
        ld hl,round
        inc (hl)
        xor a
gw1:    inc a
        ld (phase),a
        jr gloop
gquit:  xor a
        out ($FE),a
        ld bc,(score)
        ret

; Dificultad: B = valor inicial, E = lo que baja cada nivel, D = minimo
lindec: ld a,(round)
        ld c,a
        ld a,b
        inc c
ld7:    dec c
        jr z,ld8
        sub e
        jr c,ld9
        cp d
        jr nc,ld7
ld9:    ld a,d
        ret
ld8:    cp d
        ret nc
        ld a,d
        ret

setdiff: ld b,100
        ld de,$2D0C
        call lindec
        ld (cogint),a
        ld b,70
        ld de,$190A
        call lindec
        ld (boltint),a
        ld b,90
        ld de,$280A
        call lindec
        ld (crateint),a
        ld b,195
        ld de,$5519
        call lindec
        cpl
        ld (descp),a
        ld b,205
        ld de,$AF0A
        call lindec
        cpl
        ld (bonus),a
        ld b,130
        ld de,$4614
        call lindec
        ld (spkint),a
        ; chispas: nivel 1 a 1/2 de velocidad, nivel 2 a 3/4, luego enteras
        ld a,(round)
        cp 2
        ld c,0
        jr nc,sd1
        add a,a
        inc a
        ld c,a
sd1:    ld a,c
        ld (spkslow),a
        ld a,(round)
        cp 2
        ld a,3
        jr c,sd2
        inc a
sd2:    ld (boltspd),a
        ld a,(round)
        srl a
        add a,2
        ld c,a
        ld a,(phase)
        cp 4
        jr nz,sd3
        ld a,(round)            ; fase 4: mas chispas (3, 4, 5, 6)
        add a,3
        cp 6
        jr c,sd4
        ld a,6
        jr sd4
sd3:    ld a,c
        cp 5
        jr c,sd4
        ld a,5
sd4:    ld (maxspk),a
        ret

; Monta la fase (phase)
startphase: xor a
        out ($FE),a
        ld hl,OBJ
        ld de,OBJ+1
        ld bc,NOBJ*16-1
        ld (hl),a
        ldir
        ld hl,FLOORY
        ld de,FLOORY+1
        ld bc,255
        ld (hl),$FF
        ldir
        ld hl,CONVL
        ld (convp),hl
        ld (hl),$FF
        ld (pflag),a
        ld (pst),a
        ld (pdir),a
        ld (wrt),a
        ld (panim),a
        ld (mst),a
        ld (bonust),a
        ld (amode),a
        ld (xflip),a
        ld h,a
        ld l,a
        ld (plift),hl
        ld (sfxp),hl
        ld (mfrm),hl
        ld a,1
        ld (firstcog),a
        inc a
        ld (diagn),a
        ld a,30
        ld (mtim),a
        ld a,80
        ld (spawnt),a
        ld a,120
        ld (belttm),a
        ld a,1
        ld (beltdir+1),a
        ld a,$FF
        ld (beltdir+2),a
        call setdiff
        call cls
        call drawhud
        ld a,(phase)
        dec a
        add a,a
        ld l,a
        ld h,0
        ld de,lvltab
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(hl)
        ld (gattr),a
        inc hl
        ld de,startx
        ld bc,8
        ldir
        call bfloors
        call bladders
        ld (lvlp),hl
        ld a,(phase)
        cp 3
        call z,cables
        call savebg
        ld hl,(lvlp)
        call bitems
        call bobjs
        call bdecor
        ; GOLIAT
        ld hl,G_IDLE
        ld (mfrm),hl
        call xormon
        xor a
        call monattr
        ; TOMI, la llave y ANA
        ld ix,OBJ
        ld (ix+OT),TPLY
        ld a,(startx)
        ld (px),a
        ld a,(starty)
        ld (py),a
        ld (ix+OBJ+16-OBJ),TWR
        ld ix,OBJ+32
        ld (ix+OT),TANA
        ld a,(anax)
        ld (ix+OX),a
        ld a,(anay)
        ld (ix+OY),a
        ld (ix+OA),$43
        ld hl,ANA1
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        call setpspr
        ; presentacion de la fase
        ld a,$47
        ld (pattr),a
        ld bc,$090A
        ld hl,tfase
        call pbigs
        ld a,(phase)
        add a,'0'
        call putbig
        ld a,(phase)
        dec a
        add a,a
        ld l,a
        ld h,0
        ld de,nametab
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,$45
        ld (pattr),a
        ld bc,$0C0A
        call prints
        ld a,$46
        ld (pattr),a
        ld bc,$0E0B
        ld hl,tready
        call prints
        ld hl,mstart
        call music
        ld b,30
        call waitn
        ld bc,$0906
        call restrows
        ld a,(23672)
        ld (lastf),a
        ret

; Los cables de los ascensores (fase 3)
cables: ld bc,$362F
        call cable
        ld bc,$36C7
cable:  call pixad
        ld a,192
        sub b
        ld b,a
cb1:    ld a,(hl)
        or $01
        ld (hl),a
        inc l
        ld a,(hl)
        or $80
        ld (hl),a
        dec l
        call nextln
        djnz cb1
        ret

; HL -> objetos que se recogen: tipo, x, y
bitems: ld de,ITEMS
        ld c,0
        xor a
        ld (fuses),a
bi0:    ld a,(hl)
        cp $FF
        jr z,bi9
        push hl
        push de
        push bc
        ld b,a
        ; ya cogido antes de perder la vida?
        ld hl,(itaken)
        ld a,c
        or a
        jr z,bi2
bi1:    srl h
        rr l
        dec a
        jr nz,bi1
bi2:    bit 0,l
        ld a,b
        jr z,bi3
        xor a
bi3:    pop bc
        pop de
        pop hl
        ld (de),a
        inc de
        inc hl
        push af
        ld a,(hl)
        ld (de),a
        inc de
        inc hl
        ld a,(hl)
        ld (de),a
        inc de
        inc hl
        ld a,c
        ld (de),a
        inc de
        pop af
        or a
        jr z,bi4
        cp 5
        jr nz,bi3a
        push hl
        ld hl,fuses
        inc (hl)
        pop hl
bi3a:   push hl
        push de
        push bc
        dec de
        dec de
        dec de
        dec de
        push de
        call itemdraw
        pop de
        xor a
        ld (amode),a
        call itemattr
        pop bc
        pop de
        pop hl
bi4:    inc c
        jr bi0
bi9:    ld a,$FF
        ld (de),a
        inc hl
        ret

; DE -> objeto (tipo, x, y): lo dibuja/borra con XOR
itemdraw: ld a,(de)
        dec a
        add a,a
        ld l,a
        ld h,0
        push de
        ld de,itgfx
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        pop de
        inc de
        ld a,(de)
        ld c,a
        inc de
        ld a,(de)
        sub 16
        ld b,a
        jp xor16
; DE -> objeto: pinta (amode 0) o borra (amode 1) su color
itemattr: ld a,(de)
        dec a
        push de
        ld e,a
        ld d,0
        ld hl,itcol
        add hl,de
        pop de
        ld a,(hl)
        push af
        inc de
        ld a,(de)
        ld c,a
        inc de
        ld a,(de)
        sub 16
        ld b,a
        pop af
        ld de,$1002
        jp bgpaint

; HL -> objetos moviles al empezar: tipo, x, y, parametro
bobjs:  ld a,(hl)
        cp $FF
        jr z,bo9
        push hl
        call newobj
        pop hl
        ld a,(hl)
        ld (ix+OT),a
        inc hl
        ld a,(hl)
        ld (ix+OX),a
        inc hl
        ld a,(hl)
        ld (ix+OY),a
        inc hl
        ld a,(hl)
        inc hl
        ld (ix+OD),a
        ld (ix+OC),a
        ld (ix+OA),$47
        ld a,(ix+OT)
        cp TLIFT
        jr nz,bobjs
        push hl
        ld hl,LIFT
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        pop hl
        jr bobjs
bo9:    inc hl
        ret

; HL -> decorados del fondo: dibujo (0 horno, 1 toma de vapor), x, y, color
bdecor: ld a,(hl)
        cp $FF
        ret z
        push hl
        ld de,FURN
        or a
        jr z,bd1
        ld de,PIPE
bd1:    inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        sub 16
        ld b,a
        inc hl
        ld a,(hl)
        ld (dcol),a
        push bc
        ex de,hl
        call xor16
        pop bc
        xor a
        ld (amode),a
        ld de,$1002
        ld a,(dcol)
        call bgpaint
        pop hl
        ld de,4
        add hl,de
        jr bdecor

; IX = un objeto libre (desde el 3) -> acarreo; lo deja limpio
newobj: ld ix,OBJ+48
        ld b,NOBJ-3
no1:    ld a,(ix+OT)
        or a
        jr z,no2
        ld de,16
        add ix,de
        djnz no1
        or a
        ret
no2:    xor a
        ld (ix+OS),a
        ld (ix+OD),a
        ld (ix+OF),a
        ld (ix+OC),a
        ld (ix+OV),a
        ld (ix+OP),a
        ld (ix+OQ),a
        ld (ix+OSPL),a
        ld (ix+OSPH),a
        scf
        ret

; A = tipo -> A = cuantos hay
counttype: ld c,a
        ld b,NOBJ
        ld hl,OBJ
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

; Juega la fase: A = 0 muere, 1 superada, 2 abandona
playphase: call waittick
        call render
        call playsfx
        call readin
        ld a,(keys)
        bit 6,a
        jr z,pp1
        ld a,2
        ret
pp1:    bit 5,a
        call nz,pause
        ld hl,tick
        inc (hl)
        call phaseupd
        call objupd
        call plyupd
        call collide
        ld a,(pflag)
        or a
        jr z,playphase
        cp 1
        jr z,ppdie
        call phasewin
        ld a,1
        ret
ppdie:  call death
        xor a
        ret

pause:  ld a,$46
        ld (pattr),a
        ld bc,$0114
        ld hl,tpause
        call prints
pa1:    call readin
        bit 5,a
        jr nz,pa1
pa2:    halt
        call readin
        bit 5,a
        jr z,pa2
pa3:    call readin
        bit 5,a
        jr nz,pa3
        ld a,$42
        ld (pattr),a
        ld bc,$0114
        ld hl,tbonus
        call prints
        call drawbonus
        ld a,(23672)
        ld (lastf),a
        ret

; ---------------------------------------------------------------------
;  Lo que hace cada fase en cada paso
; ---------------------------------------------------------------------
phaseupd: ld hl,bonust
        inc (hl)
        ld a,(hl)
        cp 50
        jr c,pu1
        ld (hl),0
        ld hl,bonus
        ld a,(hl)
        or a
        jr z,pu0
        dec (hl)
        push af
        call drawbonus
        pop af
        dec a
        jr nz,pu1
pu0:    ld a,1
        ld (pflag),a
        ret
pu1:    ld a,(phase)
        dec a
        jr z,ph1upd
        dec a
        jp z,ph2upd
        dec a
        jp z,ph3upd
        jp ph4upd

; Fase 1: GOLIAT se golpea el pecho, coge un engranaje y lo tira
ph1upd: ld hl,mtim
        dec (hl)
        jp nz,p1a
        ld a,(mst)
        or a
        jr nz,p1throw
        ld a,TCOG
        call counttype
        cp MAXCOG
        jr nc,p1wait
        call newobj
        jr nc,p1wait
        ld (ix+OT),TCOG
        ld a,(mx)
        add a,26
        ld (ix+OX),a
        ld a,(my)
        sub 14
        ld (ix+OY),a
        ld (ix+OS),3
        ld (ix+OA),$46
        ld (heldp),ix
        ld hl,G_THR
        call setmon
        ld a,1
        ld (mst),a
        ld a,14
        ld (mtim),a
        ret
p1throw: ld ix,(heldp)
        ld a,(ix+OT)
        cp TCOG
        jr nz,p1t1
        ld a,(ix+OS)
        cp 3
        jr nz,p1t1
        ld (ix+OS),1
        ld (ix+OP),1
        call diagq
        jr nc,p1t0
        ld (ix+OS),4
        ld (ix+OD),0
        ld (ix+OV),b
        ld (ix+OP),c
p1t0:   ld hl,sfxthrow
        ld (sfxp),hl
p1t1:   ld hl,G_IDLE
        call setmon
        xor a
        ld (mst),a
p1wait: call rnd
        and 15
        ld hl,cogint
        add a,(hl)
        ld (mtim),a
        ret
p1a:    ld a,(mst)
        or a
        ret nz
        ld a,(mtim)
        cp 33
        ret nc
        and 8
        ld hl,G_IDLE
        jr z,p1b
        ld hl,G_UP
        ld a,(mtim)
        and 7
        jr nz,p1b
        push hl
        ld hl,sfxstomp
        call sfxlow
        pop hl
p1b:    jp setmon

; Fase 2: GOLIAT sacude el andamio y caen remaches cerca de TOMI
ph2upd: ld hl,mtim
        dec (hl)
        jr nz,p2a
        ld a,(boltint)
        ld (hl),a
        call newobj
        ret nc
        ld (ix+OT),TBOLT
        ld (ix+OY),32
        ld (ix+OA),$47
        call aimx
        ld (ix+OX),a
        ld hl,sfxthrow
        call sfxlow
        ld hl,G_UP
        jp setmon
p2a:    ld a,(boltint)
        sub (hl)
        cp 8
        ret nz
        ld hl,G_IDLE
        jp setmon

; A = una x al azar cerca de TOMI (par, 0-238)
aimx:   call rnd
        and 62
        sub 32
        ld e,a
        ld d,0
        bit 7,e
        jr z,ai1
        dec d
ai1:    ld a,(px)
        ld l,a
        ld h,0
        add hl,de
        bit 7,h
        jr nz,ai2
        ld a,h
        or a
        jr nz,ai3
        ld a,l
        cp 239
        ret c
ai3:    ld a,238
        ret
ai2:    xor a
        ret

; Fase 3: las cintas cambian de sentido y GOLIAT tira cajas al hueco
ph3upd: ld hl,belttm
        dec (hl)
        jr nz,p3a
        call rnd
        and 63
        add a,140
        ld (hl),a
        ld hl,beltdir+1
        ld a,(hl)
        neg
        ld (hl),a
        inc hl
        ld a,(hl)
        neg
        ld (hl),a
p3a:    call beltanim
        ld hl,mtim
        dec (hl)
        jr nz,p3c
        ld a,(crateint)
        ld (hl),a
        ld a,TCRATE
        call counttype
        cp 4
        ret nc
        call newobj
        ret nc
        ld (ix+OT),TCRATE
        ld (ix+OX),104
        ld (ix+OY),50
        ld (ix+OS),1
        ld (ix+OA),$45
        ld hl,sfxthrow
        call sfxlow
        ld hl,G_THR
        jp setmon
p3c:    ld a,(crateint)
        sub (hl)
        cp 8
        ret nz
        ld hl,G_IDLE
        jp setmon

; Mueve el dibujo de las cintas (uno de cada dos pasos)
; (una cinta en cada paso: cada una se mueve uno de cada dos)
beltanim: ld a,(tick)
        and 1
        inc a
        ld (bcur),a
        ld e,a
        ld d,0
        ld hl,beltdir
        add hl,de
        ld a,(hl)
        ld hl,beltph
        add hl,de
        add a,(hl)
        and 3
        ld (hl),a
        ld e,a
        ld a,$CC
        inc e
ba2:    dec e
        jr z,ba3
        rrca
        jr ba2
ba3:    ld (bpat),a
        ld hl,CONVL
ba1:    ld a,(hl)
        cp $FF
        ret z
        add a,a
        add a,a
        add a,a
        ld c,a
        inc hl
        ld b,(hl)
        inc b
        inc hl
        ld a,(bcur)
        cp (hl)
        inc hl
        jr nz,ba1
        push hl
        ld a,(bpat)
        ld d,a
        call pixad
        call beltrow
        call nextln
        ld a,d
        rlca
        rlca
        ld d,a
        call beltrow
        pop hl
        jr ba1
        call beltrow
        call nextln
        ld a,d
        rlca
        rlca
        ld d,a
        call beltrow
        pop hl
        jr ba1
; HL = pantalla, D = dibujo nuevo de la fila: lo pone en el fondo y en
; la pantalla (sin borrar lo que haya encima)
beltrow: push hl
        ld a,h
        add a,BGHI
        ld h,a
        ld a,(hl)
        xor d
        ld e,a
        ld (hl),d
        pop hl
        ld a,(hl)
        xor e
        ld (hl),a
        ret

; Fase 4: GOLIAT camina hacia TOMI con los brazos en alto (aviso) y suelta
; dos remaches: uno bajo el y otro cerca de TOMI; salen chispas
ph4upd: ld hl,spawnt
        dec (hl)
        jr nz,p4a
        ld a,(spkint)
        ld (hl),a
        ld a,TSPK
        call counttype
        ld hl,maxspk
        cp (hl)
        jr nc,p4a
        call newobj
        jr nc,p4a
        call rnd
        and 3
        add a,a
        ld e,a
        ld d,0
        ld hl,sp4pts
        add hl,de
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld a,(py)               ; nunca nace en el piso de TOMI:
        sub b                   ; prueba otra vez en el paso siguiente
        add a,18
        cp 37
        jr nc,p4n
        ld a,1
        ld (spawnt),a
        jr p4a
p4n:    ld (ix+OX),c
        ld (ix+OY),b
        ld (ix+OT),TSPK
        ld a,c
        cp 128
        ld a,0
        jr c,p4s
        inc a
p4s:    ld (ix+OD),a
        ld hl,sfxspark
        call sfxlow
p4a:    ld hl,mtim
        dec (hl)
        jr z,p4b
        ld a,(hl)
        cp 10
        ret nz
        ; aviso: un paso hacia TOMI y brazos en alto
        ld a,(mx)
        add a,8
        ld c,a
        ld a,(px)
        cp c
        ld a,(mx)
        jr c,p4l
        cp 128
        jr nc,p4d
        add a,8
        jr p4m
p4l:    cp 73
        jr c,p4d
        sub 8
p4m:    push af
        ld a,1
        call monattr
        ld hl,(mfrm)
        call xormon
        pop af
        ld (mx),a
        ld hl,(mfrm)
        call xormon
        xor a
        call monattr
        ld hl,sfxstomp
        ld (sfxp),hl
p4d:    ld hl,G_UP
        jp setmon
p4b:    ld a,(boltint)
        add a,5
        ld (hl),a
        ld hl,G_IDLE
        call setmon
        ld a,(mx)
        add a,8
        ld c,64
        call p4bolt
        ld hl,p4alt             ; el segundo remache: en el nivel 1 solo
        inc (hl)                ; una vez de cada dos
        ld a,(round)
        or a
        jr nz,p4two
        bit 0,(hl)
        ret nz
p4two:  call aimx
        ld c,32
; A = x, C = y: un remache que cae
p4bolt: ld (p4x),a
        call newobj
        ret nc
        ld (ix+OT),TBOLT
        ld a,(p4x)
        ld (ix+OX),a
        ld (ix+OY),c
        ld (ix+OA),$47
        ret

; ---------------------------------------------------------------------
;  Los objetos moviles
; ---------------------------------------------------------------------
objupd: ld ix,OBJ+32
        ld b,NOBJ-2
ou1:    push bc
        ld a,(ix+OT)
        add a,a
        ld e,a
        ld d,0
        ld hl,otab
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld de,ou2
        push de
        jp (hl)
ou2:    ld de,16
        add ix,de
        pop bc
        djnz ou1
onone:  ret

oana:   ld hl,ANA1
        ld a,(tick)
        and 16
        jr z,oa1
        ld hl,ANA2
oa1:    ld (ix+OSPL),l
        ld (ix+OSPH),h
        ret

oflm:   ld hl,FLM1
        ld a,(tick)
        and 2
        ld a,$42
        jr z,ofm0
        ld hl,FLM2
        ld a,$46
ofm0:    ld (ix+OSPL),l
        ld (ix+OSPH),h
        ld (ix+OA),a
        ret

opoof:  ld hl,POOF
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        dec (ix+OC)
        ret nz
ofree:  ld (ix+OT),0
        ret

olift:  ld a,(ix+OD)
        or a
        ld a,(ix+OY)
        jr nz,ol2
        dec a
        cp 54+16
        jr nc,ol3
        ld a,190+16
        jr ol3
ol2:    inc a
        cp 191+16
        jr c,ol3
        ld a,54+16
ol3:    ld (ix+OY),a
        ret

obolt:  ld hl,BOLT
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        ld a,(boltspd)
        add a,(ix+OY)
        cp 205
        jr nc,ofree
        ld (ix+OY),a
        ret

ostm:   ld a,(ix+OC)
        inc a
        cp 120
        jr c,st1
        xor a
st1:    ld (ix+OC),a
        ld (ix+OQ),0
        ld hl,0
        cp 70
        jr c,st2
        ld hl,STM0
        cp 85
        jr c,st2
        ld (ix+OQ),1
        ld hl,STM1
        and 2
        jr z,st2
        ld hl,STM2
st2:    ld (ix+OSPL),l
        ld (ix+OSPH),h
        ret

; Engranaje: 0 rueda, 1 cae, 2 baja una escalera, 3 en manos de GOLIAT,
; 4 cae en diagonal
ocog:   inc (ix+OF)
        ld a,(ix+OF)
        and 2
        ld hl,COG1
        jr z,oc0
        ld hl,COG2
oc0:    ld (ix+OSPL),l
        ld (ix+OSPH),h
        ld a,(ix+OS)
        or a
        jr z,ocroll
        dec a
        jp z,ofall
        dec a
        jr z,ocdl
        dec a
        ret z
        jp ocdiag
        ; bajando una escalera
ocdl:        ld a,(ix+OY)
        add a,2
        cp (ix+OP)
        jr nc,ocl1
        ld (ix+OY),a
        ret
ocl1:   ld a,(ix+OP)
        ld (ix+OY),a
        ld (ix+OS),0
        ld a,(ix+OX)
        call ocolumn
        ld b,(ix+OY)
        ld e,1
        call floorfind
        ld a,d
        and 3
        jr nz,ocl2
        call rnd
        and 1
        inc a
ocl2:   dec a
        ld (ix+OD),a
        ret
ocroll: ld a,(ix+OX)
        and 7
        cp 4
        jr nz,ocr1
        call cogladder
        ret c
ocr1:   ld c,2
        ld a,(ix+OD)
        or a
        jr z,ocr2
        ld c,$FE
ocr2:   ld a,(ix+OX)
        add a,c
        cp 239
        jr c,ocr3
        ld a,(ix+OD)
        xor 1
        ld (ix+OD),a
        ret
ocr3:   ld (nx),a
        call ocolumn
        ld b,(ix+OY)
        ld e,3
        call floorfind
        jr nc,ocedge
        ld (ix+OY),a
        ld a,(nx)
        ld (ix+OX),a
        ld a,d
        and 3
        jr z,ocr4
        dec a
        ld (ix+OD),a
ocr4:   ld a,(phase)
        dec a
        ret nz
        ld a,(ix+OY)
        cp 180
        ret c
        ld a,(ix+OX)
        cp 12
        ret nc
        jp furnace
ocedge: ld a,(nx)
        ld (ix+OX),a
        ld (ix+OS),1
        ld (ix+OV),0
        ld (ix+OP),1
        ld (ix+OQ),0
        ret

; Engranaje que cae en diagonal: atraviesa las vigas y solo se para en
; el suelo de abajo del todo
ocdiag: ld c,(ix+OP)
        ld a,(ix+OD)
        or a
        jr z,odg1
        ld a,c
        neg
        ld c,a
odg1:   ld a,(ix+OX)
        add a,c
        cp 239
        jr c,odg2
        ld a,(ix+OD)
        xor 1
        ld (ix+OD),a
        ld a,(ix+OX)
odg2:   ld (ix+OX),a
        call ocolumn
        ld a,(ix+OY)
        ld b,a
        add a,(ix+OV)
        ld e,a
        call floorland
        jr nc,odg3
        cp 170
        jr c,odg3
        ld (ix+OY),a
        ld (ix+OS),0
        ld a,d
        and 3
        ret z
        dec a
        ld (ix+OD),a
        ret
odg3:   ld (ix+OY),e
        ret

; Acarreo si el engranaje que se lanza cae en diagonal hacia la esquina
; de abajo a la derecha; B = pixeles que
; baja y C = los que avanza en cada paso (los primeros van muy deprisa)
diagq:  ld hl,diagn
        ld a,(hl)
        or a
        jr z,dq1
        dec (hl)
        ld bc,$0608
        scf
        ret
dq1:    ld bc,$0304
        call rnd
        cp DIAGP
        ret

; Caida de un engranaje o una caja (con deriva si OP = 1)
ofall:  ld a,(ix+OV)
        bit 7,a
        jr nz,of1
        cp 4
        jr nc,of2
of1:    inc a
        ld (ix+OV),a
of2:    ld a,(ix+OP)
        or a
        jr z,of4
        ld a,(ix+OD)
        or a
        ld a,(ix+OX)
        jr nz,of3a
        inc a
        jr of3
of3a:   dec a
of3:    cp 239
        jr nc,of4
        ld (ix+OX),a
of4:    ld a,(ix+OV)
        bit 7,a
        jr nz,ofup
        or a
        ret z
        ld e,a
        ld a,(ix+OY)
        ld b,a
        add a,e
        cp 205
        jp nc,ofree
        ld e,a
        push de
        ld a,(ix+OX)
        call ocolumn
        pop de
        call floorland
        jr c,ofland
        ld (ix+OY),e
        ret
ofup:   add a,(ix+OY)
        ld (ix+OY),a
        ret
ofland: ld (ix+OY),a
        ld a,(ix+OT)
        cp TCOG
        jr nz,ofl2
        ld a,d
        and 3
        jr z,ofl1
        dec a
        ld (ix+OD),a
ofl1:   ld a,(ix+OQ)
        or a
        jr nz,ofl2
        ld (ix+OQ),1
        ld (ix+OV),$FC
        ret
ofl2:   ld (ix+OS),0
        ret

; Engranaje justo encima de una escalera: decide si baja por ella
cogladder: ld a,(ix+OX)
        call ocolumn
        ld hl,LADS
cg1:    ld a,(hl)
        cp $FF
        ret z
        cp c
        jr nz,cg2
        inc hl
        ld a,(ix+OY)
        sub (hl)
        inc a
        cp 3
        jr nc,cg3
        inc hl
        ld e,(hl)
        ld a,(descp)
        ld b,a
        ld a,(py)
        sub 8
        cp (ix+OY)
        jr c,cg4
        ld a,b
        add a,70
        jr nc,cg5
        ld a,250
cg5:    ld b,a
cg4:    call rnd
        cp b
        ret nc
        ld (ix+OS),2
        ld (ix+OP),e
        scf
        ret
cg3:    dec hl
cg2:    inc hl
        inc hl
        inc hl
        inc hl
        jr cg1

; Un engranaje cae en el horno: a veces sale una chispa
furnace: ld (ix+OT),0
        ld hl,sfxfurn
        ld (sfxp),hl
        ld a,(firstcog)
        or a
        jr nz,fu1
        call rnd
        cp 110
        ret nc
fu1:    xor a
        ld (firstcog),a
        ld a,TSPK
        call counttype
        ld hl,maxspk
        cp (hl)
        ret nc
        push ix
        call newobj
        jr nc,fu2
        ld (ix+OT),TSPK
        ld (ix+OX),16
        ld (ix+OY),187
fu2:    pop ix
        ret

; Chispa: 0 anda por el suelo, 1 sube, 2 baja por una escalera
ospk:   inc (ix+OF)
        ld a,(ix+OF)
        ld c,a
        and 2
        ld hl,SPK1
        ld a,$42
        jr z,os0
        ld hl,SPK2
        ld a,$46
os0:    ld (ix+OSPL),l
        ld (ix+OSPH),h
        ld (ix+OA),a
        ld a,(spkslow)          ; 1: se para 1 paso de cada 2; 3: 1 de 4
        or a
        jr z,os1
        and c
        ret z
os1:    ld a,(ix+OS)
        or a
        jr z,oswalk
        dec a
        ld a,(ix+OY)
        jr nz,os2
        dec a
        jr os3
os2:    inc a
os3:    ld (ix+OY),a
        cp (ix+OP)
        ret nz
        ld (ix+OS),0
        ret
oswalk: ld a,(ix+OX)
        and 7
        cp 4
        jr nz,osw1
        call spkladder
        ret c
osw1:   call rnd
        cp 5
        jr nc,osw2
        ld a,(ix+OD)
        xor 1
        ld (ix+OD),a
        jr osw3
osw2:   cp 45
        jr nc,osw3
        ld a,(pst)              ; si TOMI esta saltando no se vuelve hacia el:
        cp 1                    ; si no, al saltarla le sigue y es imposible
        jr z,osw3
        ld a,(py)
        sub (ix+OY)
        add a,4
        cp 9
        jr nc,osw3
        ld a,(px)
        cp (ix+OX)
        ld a,0
        jr nc,osw2a
        inc a
osw2a:  ld (ix+OD),a
osw3:   ld a,(ix+OD)
        or a
        ld a,(ix+OX)
        jr nz,osw4
        inc a
        jr osw5
osw4:   dec a
osw5:   cp 239
        jr nc,osflip
        ld (nx),a
        call ocolumn
        ld b,(ix+OY)
        ld e,2
        call floorfind
        jr nc,osflip
        ld (ix+OY),a
        ld a,(nx)
        ld (ix+OX),a
        ret
osflip: ld a,(ix+OD)
        xor 1
        ld (ix+OD),a
        ret

; Chispa encima o al pie de una escalera sana: decide si la usa
spkladder: ld a,(ix+OX)
        call ocolumn
        ld hl,LADS
sl1:    ld a,(hl)
        cp $FF
        ret z
        cp c
        jr nz,sl9
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        dec hl
        dec hl
        dec hl
        or a
        jr nz,sl9
        inc hl
        ld a,(ix+OY)
        cp (hl)
        jr z,sldown
        inc hl
        cp (hl)
        jr z,slup
        dec hl
        dec hl
sl9:    ld de,4
        add hl,de
        jr sl1
slup:   dec hl
        ld e,(hl)
        ld b,40
        ld a,(py)
        cp (ix+OY)
        jr nc,su1
        ld b,200
su1:    call rnd
        cp b
        ret nc
        ld (ix+OS),1
        ld (ix+OP),e
        scf
        ret
sldown: inc hl
        ld e,(hl)
        ld b,30
        ld a,(ix+OY)
        ld d,a
        ld a,(py)
        cp d
        jr c,sd5
        jr z,sd5
        ld b,160
sd5:    call rnd
        cp b
        ret nc
        ld (ix+OS),2
        ld (ix+OP),e
        scf
        ret

; Caja: va con la cinta; si se acaba, cae
ocrate: ld hl,CRATE
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        ld a,(ix+OS)
        or a
        jp nz,ofall
        ld a,(ix+OX)
        call ocolumn
        ld b,(ix+OY)
        ld e,1
        call floorfind
        jr nc,ocrd
        call beltof
        ret z
        ld a,(ix+OX)
        add a,c
        cp 239
        ret nc
        ld (ix+OX),a
        call ocolumn
        ld b,(ix+OY)
        ld e,1
        call floorfind
        ret c
ocrd:   ld (ix+OS),1
        ld (ix+OV),0
        ld (ix+OP),0
        ret

; D = FLOORD -> Z si no es cinta; si no, C = su sentido (+1 / -1)
beltof: ld a,d
        rrca
        rrca
        rrca
        rrca
        and 3
        ret z
        ld e,a
        ld d,0
        ld hl,beltdir
        add hl,de
        ld c,(hl)
        ret

; ---------------------------------------------------------------------
;  TOMI
; ---------------------------------------------------------------------
plyupd: ld a,(pst)
        cp 1
        jp z,pjump
        cp 2
        jp z,pfall
        cp 3
        jp z,pclimb
        call liftride
        ld a,(pst)
        or a
        jp nz,pafter
        ld a,(pflag)
        or a
        jp nz,pafter
        ld a,(wrt)
        or a
        jr nz,pw3
        ld a,(kedge)
        bit 4,a
        jr z,pw1
        ; salta
        ld a,1
        ld (pst),a
        xor a
        ld (pjt),a
        ld h,a
        ld l,a
        ld (plift),hl
        ld a,(py)
        ld (pyst),a
        ld hl,jid
        inc (hl)
        ld a,(keys)
        ld c,0
        bit 0,a
        jr z,pj0
        ld c,2
pj0:    bit 1,a
        jr z,pj1
        ld c,$FE
pj1:    ld a,c
        ld (pjdx),a
        ld hl,sfxjump
        ld (sfxp),hl
        jp pafter
pw1:    ld a,(keys)
        bit 3,a
        jr z,pw2
        call ladup
        jr nc,pw3
        jr pclst
pw2:    bit 2,a
        jr z,pw3
        call laddn
        jr nc,pw3
pclst:  ld a,(hl)
        add a,a
        add a,a
        add a,a
        sub 4
        ld (px),a
        inc hl
        ld a,(hl)
        ld (pladt),a
        inc hl
        ld a,(hl)
        ld (pladb),a
        ld a,3
        ld (pst),a
        ld hl,0
        ld (plift),hl
        jp pafter
pw3:    ld a,(keys)
        ld c,0
        bit 0,a
        jr z,pw4
        ld c,2
        xor a
        ld (pdir),a
        ld a,(keys)
pw4:    bit 1,a
        jr z,pw5
        ld c,$FE
        ld a,1
        ld (pdir),a
pw5:    ld a,c
        or a
        jr z,pw6
        call pmove
        ld hl,panim
        inc (hl)
        ld a,(hl)
        and 3
        jr nz,pw7
        ld hl,sfxstep
        call sfxlow
        jr pw7
pw6:    xor a
        ld (panim),a
pw7:    ld a,(pst)
        or a
        jp nz,pafter
        call pbelt
        jp pafter

pclimb: ld a,(keys)
        bit 3,a
        jr z,pk1
        ld hl,py
        dec (hl)
        ld a,(pladt)
        cp (hl)
        jr nz,pk3
        jr pk2
pk1:    bit 2,a
        jp z,pafter
        ld hl,py
        inc (hl)
        ld a,(pladb)
        cp (hl)
        jr nz,pk3
pk2:    xor a
        ld (pst),a
        jp pafter
pk3:    ld a,(hl)
        and 3
        jp nz,pafter
        ld hl,sfxclimb
        call sfxlow
        jp pafter

pjump:  ld a,(pjt)
        cp JLEN
        jr nc,pj2
        inc a
        ld (pjt),a
        ld e,a
        ld d,0
        ld hl,jtab-1
        add hl,de
        ld a,(hl)
        jr pj3
pj2:    ld a,4
pj3:    ld (pdy),a
        ld a,(pjdx)
        ld c,a
        ld a,(px)
        add a,c
        cp 239
        jr nc,pj4
        ld (px),a
pj4:    ld a,(pdy)
        jr pvert

pfall:  ld a,(pvy)
        cp 4
        jr nc,pf1
        inc a
        ld (pvy),a
pf1:    ; A = cuanto baja (negativo = sube)
pvert:  or a
        jp m,pvup
        jr z,pafter
        ld e,a
        ld a,(py)
        ld b,a
        add a,e
        ld e,a
        ld (nyv),a
        ld a,(px)
        call ocolumn
        push bc
        push de
        call floorland
        pop de
        pop bc
        jr c,pvland
        call liftland
        jr c,pvlandl
        ld a,(nyv)
        ld (py),a
        cp 200
        jr c,pafter
        ld a,1
        ld (pflag),a
        jr pafter
pvlandl: ld (py),a
        ld (plift),ix
        jr pvl2
pvland: ld (py),a
        ld hl,0
        ld (plift),hl
pvl2:   xor a
        ld (pst),a
        ld (panim),a
        ld a,(pyst)
        ld b,a
        ld a,(py)
        sub b
        jr c,pafter
        cp 21
        jr c,pafter
        ld a,1
        ld (pflag),a
        jr pafter
pvup:   ld hl,py
        add a,(hl)
        ld (hl),a

pafter: call itemchk
        call wrenchupd
        call setpspr
        ; meta de las fases 1 a 3
        ld a,(pst)
        or a
        ret nz
        ld a,(phase)
        cp 4
        ret z
        ld a,(goaly)
        ld hl,py
        cp (hl)
        ret nz
        ld a,(px)
        ld hl,goalx
        cp (hl)
        ret c
        ld a,(pflag)
        or a
        ret nz
        ld a,2
        ld (pflag),a
        ret

; C = desplazamiento: anda si hay suelo; si no, empieza a caer
pmove:  ld a,(px)
        add a,c
        cp 239
        ret nc
        ld (nx),a
        call ocolumn
        ld a,(py)
        ld b,a
        ld e,3
        call floorfind
        jr nc,pm1
        ld (py),a
        ld a,(nx)
        ld (px),a
        ld hl,0
        ld (plift),hl
        ret
pm1:    ld a,(py)
        ld b,a
        ld e,a
        dec b
        dec b
        dec b
        inc e
        inc e
        inc e
        ld a,(nx)
        ld (px),a
        call liftland
        jr nc,startfall
        ld (py),a
        ld (plift),ix
        ret
startfall: ld a,2
        ld (pst),a
        xor a
        ld (pvy),a
        ld h,a
        ld l,a
        ld (plift),hl
        ld a,(py)
        ld (pyst),a
        ret

; Encima de un ascensor: va con el
liftride: ld hl,(plift)
        ld a,h
        or l
        ret z
        push hl
        pop ix
        ld a,(ix+OT)
        cp TLIFT
        jr nz,startfall
        ld a,(ix+OY)
        sub 16
        ld (py),a
        cp 58
        jr c,lrdie
        cp 184
        jr nc,startfall
        ld a,(px)
        add a,8
        sub (ix+OX)
        cp 16
        ret c
        jr startfall
lrdie:  ld a,1
        ld (pflag),a
        ret

; (px) centro, B = y antes, E = y despues: ascensor que se pisa al bajar
; -> acarreo, A = su y, IX = el ascensor
liftland: ld ix,OBJ+48
        ld a,NOBJ-3
ll1:    push af
        ld a,(ix+OT)
        cp TLIFT
        jr nz,ll2
        ld a,(px)
        add a,8
        sub (ix+OX)
        cp 16
        jr nc,ll2
        ld a,(ix+OY)
        sub 16
        ld c,a
        add a,2
        cp b
        jr c,ll2
        ld a,c
        cp e
        jr z,ll3
        jr nc,ll2
ll3:    pop af
        ld a,c
        scf
        ret
ll2:    push de
        ld de,16
        add ix,de
        pop de
        pop af
        dec a
        jr nz,ll1
        or a
        ret

; En una cinta: la cinta lo lleva
pbelt:  ld hl,(plift)
        ld a,h
        or l
        ret nz
        ld a,(px)
        call ocolumn
        ld a,(py)
        ld b,a
        ld e,1
        call floorfind
        ret nc
        call beltof
        ret z
        jp pmove

; Escalera hacia arriba (su pie en py) o hacia abajo (su cabeza en py)
; -> acarreo, HL -> la escalera
ladup:  ld a,2
        jr ladf
laddn:  ld a,1
ladf:   ld (lofs),a
        ld hl,LADS
lf1:    ld a,(hl)
        cp $FF
        ret z
        add a,a
        add a,a
        add a,a
        add a,4
        ld c,a
        ld a,(px)
        add a,8
        sub c
        jr nc,lf2
        neg
lf2:    cp 4
        jr nc,lfn
        push hl
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        pop hl
        or a
        jr nz,lfn
        push hl
        ld a,(lofs)
        ld e,a
        ld d,0
        add hl,de
        ld a,(py)
        cp (hl)
        pop hl
        jr z,lfyes
lfn:    inc hl
        inc hl
        inc hl
        inc hl
        jr lf1
lfyes:  scf
        ret

; Recoge los objetos que toca
itemchk: call pbox
        ld de,ITEMS
ic1:    ld a,(de)
        cp $FF
        ret z
        or a
        jr z,ic9
        push de
        inc de
        ld a,(de)
        add a,2
        ld (obox),a
        add a,11
        ld (obox+1),a
        inc de
        ld a,(de)
        sub 15
        ld (obox+2),a
        add a,13
        ld (obox+3),a
        ld hl,pbx
        call overlap
        pop de
        call c,collect
ic9:    inc de
        inc de
        inc de
        inc de
        jr ic1

; DE -> objeto que se recoge
collect: push de
        call itemdraw
        pop de
        push de
        ld a,1
        ld (amode),a
        call itemattr
        pop de
        ; apunta que ya no esta
        inc de
        inc de
        inc de
        ld a,(de)
        dec de
        dec de
        dec de
        ld hl,1
        or a
        jr z,cl2
cl1:    add hl,hl
        dec a
        jr nz,cl1
cl2:    ld bc,(itaken)
        ld a,l
        or c
        ld l,a
        ld a,h
        or b
        ld h,a
        ld (itaken),hl
        ld a,(de)
        ld b,a
        xor a
        ld (de),a
        push de
        ld a,b
        cp 1
        jr nz,cl3
        ld a,WRTIME
        ld (wrt),a
        ld hl,sfxitem
        ld (sfxp),hl
        pop de
        ret
cl3:    cp 5
        jr nz,cl4
        ld de,10
        call addscore
        ld hl,sfxfuse
        ld (sfxp),hl
        pop de
        push de
        ld hl,P100
        call itpop
        ld hl,fuses
        dec (hl)
        pop de
        ret nz
        ld a,2
        ld (pflag),a
        ret
cl4:    sub 2
        push af
        ld e,a
        ld d,0
        ld hl,itpts
        add hl,de
        ld e,(hl)
        call addscore
        ld hl,sfxitem
        ld (sfxp),hl
        pop af
        call ptsspr
        pop de
        push de
        call itpop
        pop de
        ret

; A = 0-2 -> HL = dibujo de 300, 500 u 800
ptsspr: add a,a
        ld e,a
        ld d,0
        ld hl,ptsgfx
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; DE = objeto recogido, HL = dibujo de sus puntos
itpop:  inc de
        ld a,(de)
        ld c,a
        inc de
        ld a,(de)
        sub 4
        ld b,a
        jp popxy

; Caja de TOMI en pbx
pbox:   ld a,(px)
        add a,4
        ld (pbx),a
        add a,7
        ld (pbx+1),a
        ld a,(py)
        sub 14
        ld (pbx+2),a
        add a,13
        ld (pbx+3),a
        ret

; HL -> caja (x0, x1, y0, y1): acarreo si se solapa con obox
overlap: ld de,obox+1
        ld a,(de)
        cp (hl)
        jr c,ovno
        inc hl
        dec de
        ld a,(de)
        ld c,a
        ld a,(hl)
        cp c
        jr c,ovno
        inc hl
        inc de
        inc de
        inc de
        ld a,(de)
        cp (hl)
        jr c,ovno
        inc hl
        dec de
        ld a,(de)
        ld c,a
        ld a,(hl)
        cp c
        jr c,ovno
        scf
        ret
ovno:   or a
        ret

; La llave: en alto y de frente, cuatro pasos de cada
wrenchupd: ld ix,OBJ+16
        ld a,(wrt)
        or a
        jr nz,wu1
        ld (ix+OSPL),a
        ld (ix+OSPH),a
        ld (wbx),a
        ld (wbx+1),a
        ret
wu1:    dec a
        ld (wrt),a
        ld c,a
        and 7
        jr nz,wu1a
        ld hl,sfxwr
        call sfxlow
wu1a:   ld a,(pdir)
        rrca
        and $80
        or $46
        ld (ix+OA),a
        ld a,c
        and 4
        jr nz,wufwd
        ld a,(py)
        cp 40
        jr c,wufwd
        ld a,(px)
        ld (ix+OX),a
        add a,2
        ld (wbx),a
        add a,11
        ld (wbx+1),a
        ld a,(py)
        sub 4
        ld (ix+OY),a
        sub 18
        ld (wbx+2),a
        add a,10
        ld (wbx+3),a
        ld hl,W_UP
        jr wuset
wufwd:  ld a,(pdir)
        or a
        ld a,(px)
        jr nz,wu2
        cp 229
        jr c,wu3
        ld a,228
wu3:    add a,10
        jr wu4
wu2:    sub 10
        jr nc,wu4
        xor a
wu4:    ld (ix+OX),a
        ld (wbx),a
        add a,15
        ld (wbx+1),a
        ld a,(py)
        ld (ix+OY),a
        sub 9
        ld (wbx+2),a
        add a,6
        ld (wbx+3),a
        ld hl,W_FWD
wuset:  ld (ix+OSPL),l
        ld (ix+OSPH),h
        ret

; Elige el dibujo de TOMI
setpspr: ld ix,OBJ
        ld a,(px)
        ld (ix+OX),a
        ld a,(py)
        ld (ix+OY),a
        ld a,(pst)
        cp 3
        jr z,spcl
        or a
        jr nz,spjp
        ld a,(panim)
        or a
        ld hl,P_STAND
        jr z,spset
        and 2
        ld hl,P_WALK1
        jr z,spset
        ld hl,P_WALK2
        jr spset
spjp:   ld hl,P_JUMP
spset:  ld a,(pdir)
        rrca
        and $80
        jr spst
spcl:   ld hl,P_CL1
        ld a,(py)
        and 4
        rrca
        rrca
        rrca
spst:   or $47
        ld (ix+OA),a
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        ret

; Choques de TOMI (y de la llave) con todo lo que hace dano
collide: call pbox
        ; tocar a GOLIAT tambien mata
        ld a,(mx)
        add a,4
        ld (obox),a
        add a,23
        ld (obox+1),a
        ld a,(my)
        sub 30
        ld (obox+2),a
        add a,29
        ld (obox+3),a
        ld hl,pbx
        call overlap
        jr nc,co0
        ld a,(invul)
        xor 1
        ld (pflag),a
co0:    ld ix,OBJ+48
        ld b,NOBJ-3
co1:    push bc
        ld a,(ix+OT)
        cp TCOG
        jp c,co9
        cp TLIFT
        jp nc,co9
        cp TSTM
        jr nz,co2
        ld a,(ix+OQ)
        or a
        jp z,co9
co2:    call objbox
        ld a,(wrt)
        or a
        jr z,co3
        ld a,(ix+OT)
        cp TBOLT
        jr z,co3
        cp TSTM
        jr nc,co3
        ld hl,wbx
        call overlap
        jr nc,co3
        call smash
        jr co9
co3:    ld hl,pbx
        call overlap
        jr nc,co4
        ld a,(invul)
        xor 1
        ld (pflag),a
        jr co9
co4:    ld a,(pst)
        cp 1
        jr nz,co9
        ld a,(ix+OT)
        cp TBOLT
        jr z,co9
        cp TSTM
        jr nc,co9
        ld a,(jid)
        cp (ix+OC)
        jr z,co9
        ld a,(px)
        ld c,a
        ld a,(ix+OX)
        sub c
        jr nc,co5
        neg
co5:    cp 10
        jr nc,co9
        ld a,(py)
        ld c,a
        ld a,(ix+OY)
        sub c
        jr c,co9
        jr z,co9
        cp 30
        jr nc,co9
        ld a,(jid)
        ld (ix+OC),a
        ld de,10
        call addscore
        ld hl,sfxover
        ld (sfxp),hl
        ld hl,P100
        call popup
co9:    ld de,16
        add ix,de
        pop bc
        dec b
        jp nz,co1
        ret

; IX -> su caja en obox
objbox: ld a,(ix+OT)
        sub TCOG
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,hbox
        add hl,de
        ld a,(ix+OX)
        add a,(hl)
        ld (obox),a
        inc hl
        ld a,(ix+OX)
        add a,(hl)
        ld (obox+1),a
        inc hl
        ld a,(ix+OY)
        sub (hl)
        ld (obox+2),a
        inc hl
        ld a,(ix+OY)
        sub (hl)
        ld (obox+3),a
        ret

; HL = dibujo de los puntos: se ven un momento encima del objeto IX
popup:  ld c,(ix+OX)
        ld a,(ix+OY)
        sub 6
        ld b,a
; HL = dibujo, C = x, B = y
popxy:  push ix
        push hl
        push bc
        call newobj
        pop bc
        pop hl
        jr nc,pp9
        ld (ix+OT),TPTS
        ld (ix+OX),c
        ld (ix+OY),b
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        ld (ix+OC),PTST
        ld (ix+OA),$46
pp9:    pop ix
        ret

; Puntos: suben un pixel cada dos pasos y se borran
opts:   ld a,(ix+OC)
        and 1
        jr nz,opt1
        dec (ix+OY)
opt1:   dec (ix+OC)
        ret nz
        jp ofree

; La llave rompe el objeto IX
smash:  ld (ix+OT),TPOOF
        ld (ix+OC),8
        ld (ix+OA),$47
        ld hl,POOF
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        call rnd
        and 3
        jr nz,sm1
        inc a
sm1:    dec a
        push af
        ld e,a
        ld d,0
        ld hl,itpts
        add hl,de
        ld e,(hl)
        call addscore
        pop af
        call ptsspr
        call popup
        ld hl,sfxsmash
        ld (sfxp),hl
        ret

; ---------------------------------------------------------------------
;  Final de la fase, muerte, victoria y fin de partida
; ---------------------------------------------------------------------
phasewin: xor a
        ld (wrt),a
        ld a,(phase)
        cp 4
        jp z,finale
        ; un corazon entre TOMI y ANA
        ld ix,OBJ+16
        ld a,(px)
        ld hl,anax
        add a,(hl)
        rra
        and $FE
        ld (ix+OX),a
        ld a,(py)
        sub 14
        ld (ix+OY),a
        ld (ix+OA),$42
        ld hl,HEART
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        call render
        ld hl,mwin
        call music
addbonus: ld a,(bonus)
        or a
        ret z
        dec a
        ld (bonus),a
        call drawbonus
        ld de,10
        call addscore
        ld bc,$1428
        call tone
        halt
        jr addbonus

death:  ld b,20
de1:    push bc
        ld ix,OBJ
        ld a,b
        and 3
        ld hl,P_STAND
        ld c,$47
        jr z,de2
        dec a
        ld hl,P_DIE
        jr z,de2
        dec a
        ld hl,P_STAND
        ld c,$C7
        jr z,de2
        ld hl,P_CL1
de2:    ld (ix+OSPL),l
        ld (ix+OSPH),h
        ld (ix+OA),c
        xor a
        ld (OBJ+16+OSPL),a
        ld (OBJ+16+OSPH),a
        call waittick
        call render
        pop bc
        push bc
        ld a,b
        add a,a
        add a,a
        add a,40
        ld c,a
        ld b,6
        call tone
        pop bc
        djnz de1
        ld ix,OBJ
        ld hl,P_DEAD
        ld (ix+OSPL),l
        ld (ix+OSPH),h
        ld (ix+OA),$47
        call waittick
        call render
        ld hl,mdie
        call music
        ld b,25
        jp waitn

; Fase 4 superada: GOLIAT se apaga y se desploma
finale: ld ix,OBJ+48
        ld b,NOBJ-3
fi1:    ld a,(ix+OT)
        cp TCOG
        jr c,fi2
        ld (ix+OT),0
fi2:    ld de,16
        add ix,de
        djnz fi1
        xor a
        ld (OBJ+16+OSPL),a
        ld (OBJ+16+OSPH),a
        call render
        ; tiembla
        ld b,16
fi3:    push bc
        ld a,b
        and 1
        ld hl,G_IDLE
        jr z,fi4
        ld hl,G_UP
fi4:    call setmon
        ld b,30
        ld c,0
        call tone
        ld b,3
        call waitn
        pop bc
        djnz fi3
        ld hl,G_IDLE
        call setmon
        ; cae hasta el suelo
        ld a,1
        call monattr
fi5:    ld hl,(mfrm)
        call xormon
        ld a,(my)
        add a,4
        ld (my),a
        ld hl,(mfrm)
        call xormon
        ld a,(my)
        add a,a
        ld c,a
        ld b,4
        call tone
        halt
        ld a,(my)
        cp 187
        jr c,fi5
        ld b,120
        ld c,0
        call tone
        ld hl,(mfrm)
        call xormon
        ld a,1
        ld (xflip),a
        ld hl,(mfrm)
        call xormon
        xor a
        ld (xflip),a
        ld hl,mvict
        call music
        call addbonus
        ld b,25
        jp waitn

victory: call cls
        ld a,$46
        ld (pattr),a
        ld bc,$0308
        ld hl,tvict
        call pbigs
        ld a,$45
        ld (pattr),a
        ld bc,$0706
        ld hl,tvict2
        call prints
        ld bc,$0908
        ld hl,tvict3
        call prints
        ; TOMI, el corazon y ANA
        ld hl,P_STAND
        ld bc,$5068
        xor a
        call sprite16
        ld bc,$5068
        ld a,$47
        call attrpaintd
        ld hl,HEART
        ld bc,$5078
        xor a
        call sprite16
        ld bc,$5078
        ld a,$42
        call attrpaintd
        ld hl,ANA1
        ld bc,$5088
        ld a,$80
        call sprite16
        ld bc,$5088
        ld a,$43
        call attrpaintd
        ; GOLIAT tumbado
        ld a,104
        ld (mx),a
        ld a,152
        ld (my),a
        ld a,1
        ld (xflip),a
        ld hl,G_IDLE
        call xormon
        xor a
        ld (xflip),a
        ld bc,$7868
        ld a,$44
        call monbox
        ld a,$47
        ld (pattr),a
        ld bc,$1406
        ld hl,tvict4
        call prints
        ld a,(round)
        add a,2
        ld l,a
        ld h,0
        call pnum2
        ld hl,mvict
        call music
        ld b,100
        jp waitn

; Pinta todas las celdas de un dibujo 16 x 16 (B y arriba, C x, A color)
attrpaintd: push af
        call attrbox
        pop af
apd1:   push bc
        push hl
apd2:   ld (hl),a
        inc hl
        dec c
        jr nz,apd2
        pop hl
        ld de,32
        add hl,de
        pop bc
        djnz apd1
        ret

gameover: ld bc,$0806
gov1:   push bc
        ld c,0
        call celladdr
        ld c,8
gov2:   push hl
        ld b,32
gov3:   ld (hl),0
        inc l
        djnz gov3
        pop hl
        inc h
        dec c
        jr nz,gov2
        pop bc
        push bc
        ld c,0
        call attrad
        ld b,32
gov4:   ld (hl),EMPTY
        inc hl
        djnz gov4
        pop bc
        inc b
        dec c
        jr nz,gov1
        ld a,$42
        ld (pattr),a
        ld bc,$0A05
        ld hl,tover
        call pbigs
        ld hl,mover
        call music
        ld b,50
        jp waitn

; ---------------------------------------------------------------------
;  Presentacion (49160): logotipo y personajes
; ---------------------------------------------------------------------
titlegfx: ld a,$46
        ld (pattr),a
        ld bc,$020A
        ld hl,tlogo
        call pbigs
        ld hl,tspr
        call tsprs
        jr ts2
; Dibuja los personajes de la tabla HL (dibujo, x, y arriba, color; 0 fin)
tsprs:
ts1:    ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        ret z
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        push af
        push bc
        ex de,hl
        xor a
        call sprite16
        pop bc
        pop af
        call attrpaintd
        pop hl
        jr ts1
ts2:    xor a
        ld (xflip),a
        ld a,8
        ld (mx),a
        ld a,80
        ld (my),a
        ld hl,G_UP
        call xormon
        ld bc,$3008
        ld a,$44
; Colorea un dibujo de 32 x 32 (B y arriba, C x, A color)
monbox: push bc
        call attrpaintd
        pop bc
        push bc
        ld a,c
        add a,16
        ld c,a
        ld a,$44
        call attrpaintd
        pop bc
        ld a,b
        add a,16
        ld b,a
        push bc
        ld a,$44
        call attrpaintd
        pop bc
        ld a,c
        add a,16
        ld c,a
        ld a,$44
        jp attrpaintd

; Motivo de la portada: dos vigas, TOMI, un engranaje, una chispa, ANA
; arriba con otro engranaje y GOLIAT lanzandolo
titleart: xor a
        ld (sfl),a
        ld (xflip),a
        ld a,$42
        ld (gattr),a
        ld c,31
tt1:    ld b,144
        ld a,c
        cp 22
        jr c,tt2
        ld b,120
        push bc
        call girder
        pop bc
        ld b,144
tt2:    push bc
        call girder
        pop bc
        dec c
        jp p,tt1
        ld hl,tart
        call tsprs
        ld a,112
        ld (mx),a
        ld a,144
        ld (my),a
        ld hl,G_THR
        call xormon
        ld bc,$7070
        ld a,$44
        jp monbox

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
gtile:  db $FF,$81,$5A,$24,$FF     ; viga
ctile:  db $FF,$CC,$CC,$FF,$66     ; cinta transportadora

; Filas vacias arriba y filas con dibujo de cada tipo de objeto
shtab:  db 0,16, 0,16, 0,16, 3,10, 4,12, 4,12, 4,11, 4,12, 0,16, 6,10
        db 0,4, 3,11, 0,5

; Salto: lo que se mueve TOMI en cada paso (luego cae de 4 en 4)
jtab:   db $FD,$FD,$FE,$FE,$FE,$FF,$FF,0,1,1,2,2,2,3,3

; Cajas de choque desde TOMI: x0, x1, y0 (sobre los pies), y1
hbox:   db 2,13,11,1           ; engranaje
        db 4,11,7,1            ; chispa (solo el cuerpo: las chispitas de
                               ; arriba no matan, y se puede saltar)
        db 5,10,12,2           ; remache
        db 3,12,8,1            ; caja (menor que el dibujo: con 14 x 11 era
                               ; imposible saltarla, faltaba un pixel)
        db 4,11,15,1           ; vapor
        db 3,12,8,1            ; fuego del horno

; Puntos / 10 de maletin, casco y aceitera (y de lo que rompe la llave)
itpts:  db 30,50,80
itgfx:  dw I_WREN,I_TOOL,I_HELM,I_OIL,I_FUSE
itcol:  db $47,$45,$46,$43,$46

otab:   dw onone,onone,onone,oana,onone,ocog,ospk,obolt,ocrate,ostm
        dw oflm,olift,opoof,opts

; Donde salen las chispas en la fase 4
sp4pts: db 8,151,224,115,24,79,232,187

; Personajes de la presentacion: dibujo, x, y arriba, color
tspr:   dw P_STAND
        db 16,96,$47
        dw ANA1
        db 144,96,$43
        dw COG1
        db 16,120,$46
        dw SPK1
        db 144,120,$42
        dw I_WREN
        db 16,144,$47
        dw I_TOOL
        db 144,144,$45
        dw 0

tart:   dw P_WALK1
        db 24,128,$47
        dw COG1
        db 72,128,$46
        dw SPK1
        db 200,128,$42
        dw COG1
        db 184,104,$46
        dw ANA1
        db 232,104,$43
        dw 0

lvltab: dw lvl1,lvl2,lvl3,lvl4
nametab: dw tname1,tname2,tname3,tname4

; Fases: color de las vigas; TOMI x, y; GOLIAT x, y; ANA x, y;
; meta x minima, y; suelos (columna desde, hasta, y, pendiente, cinta);
; escaleras (columna, y de arriba, rota); objetos (tipo, x, y);
; objetos moviles (tipo, x, y, parametro); decorados (dibujo, x, y, color)
lvl1:   db $42, 32,187, 8,58, 96,34, 0,34
        db 0,15,187,0,0
        db 16,31,187,$FF,0
        db 2,31,156,$FF,0
        db 0,29,117,1,0
        db 2,31,93,$FF,0
        db 0,9,58,0,0
        db 10,29,58,1,0
        db 11,16,34,0,0
        db $FF
        db 27,150,0, 9,154,1, 4,118,0, 13,120,1, 22,122,0
        db 27,86,0, 16,89,0, 8,91,1, 18,60,0, 7,58,1, 14,34,0
        db $FF
        db 1,24,140, 1,160,109, 2,96,119, 4,176,60
        db $FF
        db TFLM,0,171,0
        db $FF
        db 0,0,187,$42
        db $FF

lvl2:   db $43, 16,187, 80,48, 200,48, 160,48
        db 0,31,187,0,0
        db 2,13,159,0,0
        db 17,29,159,0,0
        db 0,9,131,0,0
        db 12,20,131,0,0
        db 23,31,131,0,0
        db 3,14,103,0,0
        db 18,28,103,0,0
        db 0,8,75,0,0
        db 11,22,75,0,0
        db 25,31,75,0,0
        db 9,26,48,0,0
        db $FF
        db 5,159,0, 27,159,0, 7,131,0, 19,131,0, 13,103,0, 25,103,0
        db 4,103,1, 6,75,0, 20,75,0, 17,48,0, 26,48,0
        db $FF
        db 1,32,89, 3,8,131, 4,224,159, 2,232,75
        db $FF
        db TSTM,80,159,0, TSTM,120,131,40, TSTM,176,103,80
        db TSTM,112,75,20, TSTM,136,187,60, TSPK,208,75,0
        db $FF
        db 1,80,159,$45, 1,120,131,$45, 1,176,103,$45, 1,112,75,$45
        db 1,136,187,$45
        db $FF

lvl3:   db $42, 8,187, 64,48, 176,48, 136,48
        db 0,4,187,0,0
        db 8,22,160,0,0
        db 8,22,124,0,1
        db 10,20,88,0,2
        db 8,12,48,0,0
        db 15,23,48,0,0
        db 27,31,150,0,0
        db 27,31,108,0,0
        db 26,31,66,0,0
        db $FF
        db 20,124,0, 10,124,1, 12,88,0, 18,88,1, 17,48,0, 29,108,0
        db 28,66,0
        db $FF
        db 2,224,108, 3,232,66, 4,72,160
        db $FF
        db TLIFT,40,202,0, TLIFT,40,152,0, TLIFT,40,102,0
        db TLIFT,192,76,1, TLIFT,192,126,1, TLIFT,192,176,1
        db TSPK,120,160,0
        db $FF
        db $FF

lvl4:   db $41, 16,187, 104,48, 168,48, 255,0
        db 0,31,187,0,0
        db 1,30,151,0,0
        db 2,29,115,0,0
        db 3,28,79,0,0
        db 9,22,48,0,0
        db $FF
        db 3,151,0, 15,151,0, 28,151,0, 7,115,0, 24,115,0
        db 4,79,0, 16,79,0, 27,79,0
        db $FF
        db 5,16,151, 5,224,151, 5,24,115, 5,216,115
        db 5,32,79, 5,104,79, 5,136,79, 5,208,79
        db 1,120,137, 4,64,187
        db $FF
        db TSPK,232,187,1, TSPK,8,115,0
        db $FF
        db $FF

; Efectos: ciclos y semiperiodo por paso (0 = ruido); 0 fin
sfxjump: db 4,90,4,80,4,70,4,60,4,52,0
sfxstep: db 2,160,0
sfxclimb: db 2,120,0
sfxover: db 6,40,6,34,8,28,0
sfxitem: db 6,60,6,45,6,36,10,30,0
sfxfuse: db 8,50,8,30,8,50,8,30,0
sfxsmash: db 30,0,30,0,20,0,0
sfxthrow: db 25,0,0
sfxstomp: db 18,0,0
sfxfurn: db 40,0,30,0,0
sfxspark: db 4,40,4,30,4,40,0
sfxwr:  db 3,100,0
sfxextra: db 8,60,8,50,8,40,8,30,8,25,0

; Notas (semiperiodo en unidades de 26 T)
NC4     EQU 255
NB4     EQU 133
NE4     EQU 202
NG4     EQU 170
NA4     EQU 151
NC5     EQU 126
ND5     EQU 112
NE5     EQU 100
NF5     EQU 94
NG5     EQU 84
NA5     EQU 74
NB5     EQU 66
NC6     EQU 62
NE6     EQU 49
NG6     EQU 41

; Melodias originales: nota, ciclos (1346 * interrupciones / nota)
mstart: db NC5
        dw 1346*5/NC5
        db NE5
        dw 1346*5/NE5
        db NG5
        dw 1346*5/NG5
        db NC6
        dw 1346*8/NC6
        db 0
        dw 4
        db NG5
        dw 1346*5/NG5
        db NC6
        dw 1346*14/NC6
        db $FF
mwin:   db NG5
        dw 1346*5/NG5
        db NA5
        dw 1346*5/NA5
        db NB5
        dw 1346*5/NB5
        db NC6
        dw 1346*10/NC6
        db NG5
        dw 1346*5/NG5
        db NE6
        dw 1346*16/NE6
        db $FF

; Musica de la presentacion (original): nota, ciclos, cuadros de silencio
; despues; la nota 0 es un silencio. Una semicorchea son 4 cuadros
tsong:
        db NC5
        dw 1346*7/NC5
        db 1
        db NE5
        dw 1346*7/NE5
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NE5
        dw 1346*7/NE5
        db 1
        db NA5
        dw 1346*11/NA5
        db 1
        db NG5
        dw 1346*3/NG5
        db 1
        db 0
        dw 0
        db 8
        db NE5
        dw 1346*7/NE5
        db 1
        db NF5
        dw 1346*7/NF5
        db 1
        db ND5
        dw 1346*7/ND5
        db 1
        db NB4
        dw 1346*7/NB4
        db 1
        db ND5
        dw 1346*7/ND5
        db 1
        db NC5
        dw 1346*15/NC5
        db 1
        db NG4
        dw 1346*15/NG4
        db 1
        db NC5
        dw 1346*7/NC5
        db 1
        db NE5
        dw 1346*7/NE5
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NC6
        dw 1346*7/NC6
        db 1
        db NB5
        dw 1346*11/NB5
        db 1
        db NA5
        dw 1346*3/NA5
        db 1
        db 0
        dw 0
        db 8
        db NG5
        dw 1346*7/NG5
        db 1
        db NF5
        dw 1346*7/NF5
        db 1
        db NA5
        dw 1346*7/NA5
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NE5
        dw 1346*7/NE5
        db 1
        db ND5
        dw 1346*23/ND5
        db 1
        db 0
        dw 0
        db 8
        db NE5
        dw 1346*3/NE5
        db 1
        db NF5
        dw 1346*3/NF5
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NA5
        dw 1346*7/NA5
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NE5
        dw 1346*7/NE5
        db 1
        db NC5
        dw 1346*15/NC5
        db 1
        db ND5
        dw 1346*3/ND5
        db 1
        db NE5
        dw 1346*3/NE5
        db 1
        db NF5
        dw 1346*7/NF5
        db 1
        db NF5
        dw 1346*7/NF5
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NF5
        dw 1346*7/NF5
        db 1
        db ND5
        dw 1346*7/ND5
        db 1
        db NB4
        dw 1346*15/NB4
        db 1
        db NE5
        dw 1346*3/NE5
        db 1
        db NF5
        dw 1346*3/NF5
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NC6
        dw 1346*7/NC6
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NA5
        dw 1346*7/NA5
        db 1
        db NF5
        dw 1346*7/NF5
        db 1
        db ND5
        dw 1346*15/ND5
        db 1
        db NB4
        dw 1346*7/NB4
        db 1
        db ND5
        dw 1346*7/ND5
        db 1
        db NG5
        dw 1346*7/NG5
        db 1
        db NF5
        dw 1346*7/NF5
        db 1
        db NE5
        dw 1346*7/NE5
        db 1
        db ND5
        dw 1346*7/ND5
        db 1
        db NC5
        dw 1346*15/NC5
        db 1
        db NG4
        dw 1346*3/NG4
        db 1
        db 0
        dw 0
        db 4
        db NG4
        dw 1346*3/NG4
        db 1
        db 0
        dw 0
        db 4
        db NC5
        dw 1346*7/NC5
        db 1
        db NG4
        dw 1346*7/NG4
        db 1
        db NC5
        dw 1346*15/NC5
        db 1
        db 0
        dw 0
        db 64
        db $FF

mdie:   db NE5
        dw 1346*8/NE5
        db ND5
        dw 1346*8/ND5
        db NC5
        dw 1346*8/NC5
        db NG4
        dw 1346*20/NG4
        db $FF
mover:  db NC5
        dw 1346*12/NC5
        db NG4
        dw 1346*12/NG4
        db NE4
        dw 1346*12/NE4
        db NC4
        dw 1346*30/NC4
        db $FF
mvict:  db NC5
        dw 1346*5/NC5
        db NE5
        dw 1346*5/NE5
        db NG5
        dw 1346*5/NG5
        db NC6
        dw 1346*10/NC6
        db NA5
        dw 1346*5/NA5
        db NC6
        dw 1346*5/NC6
        db NE6
        dw 1346*10/NE6
        db 0
        dw 5
        db NE6
        dw 1346*5/NE6
        db NG6
        dw 1346*25/NG6
        db $FF

; Textos
t1up:   db "1UP",0
trec:   db "REC",0
tnivel: db "NIVEL",0
tvidas: db "VIDAS",0
tfase:  db "FASE ",0
tbonus: db "BONUS",0
tpause: db "PAUSA",0
tready: db "PREPARADO!",0
tname1: db "LA FUNDICION",0
tname2: db "EL ANDAMIO",0
tname3: db "LA CADENA",0
tname4: db "EL NUCLEO",0
tlogo:  db "GOLIAT",0
tvict:  db "VICTORIA",0
tvict2: db "HAS VENCIDO A GOLIAT",0
tvict3: db "ANA ESTA A SALVO",0
tvict4: db "PREPARATE: NIVEL ",0
tover:  db "FIN PARTIDA",0

; Variables
rseed:  dw 0
score:  dw 0
itaken: dw 0
lives:  db 0
round:  db 0
phase:  db 0
extraf: db 0
pflag:  db 0
bonus:  db 0
bonust: db 0
tick:   db 0
lastf:  db 0
lagc:   db 0
keys:   db 0
kprev:  db 0
kedge:  db 0
pattr:  db 0
pcol:   db 0
amode:  db 0
smir:   db 0
xw:     db 0
xh:     db 0
xflip:  db 0
xsrc:   dw 0
sfxp:   dw 0
gattr:  db 0
srows:  db 0
bcur:   db 0
bpat:   db 0
dcol:   db 0
lvlp:   dw 0
convp:  dw 0
sc0:    db 0
sc1:    db 0
sy0:    db 0
sdy:    db 0
sfl:    db 0
sdir:   db 0
lbrk:   db 0
lyt:    db 0
lyb:    db 0
flbest: db 0
flbestd: db 0
lofs:   db 0
nx:     db 0
nyv:    db 0
startx: db 0
starty: db 0
mx:     db 0
my:     db 0
anax:   db 0
anay:   db 0
goalx:  db 0
goaly:  db 0
px:     db 0
py:     db 0
pst:    db 0
pdir:   db 0
pjt:    db 0
pjdx:   db 0
pdy:    db 0
pyst:   db 0
pvy:    db 0
panim:  db 0
wrt:    db 0
jid:    db 0
plift:  dw 0
pladt:  db 0
pladb:  db 0
pbx:    db 0,0,0,0
wbx:    db 0,0,0,0
obox:   db 0,0,0,0
mfrm:   dw 0
mst:    db 0
mtim:   db 0
heldp:  dw 0
firstcog: db 0
diagn:  db 0            ; engranajes en diagonal que quedan seguro
fuses:  db 0
spawnt: db 0
p4x:    db 0
p4alt:  db 0
spkint: db 0
belttm: db 0
beltdir: db 0,0,0
beltph: db 0,0,0
cogint: db 0
boltint: db 0
crateint: db 0
descp:  db 0
spkslow: db 0
boltspd: db 0
maxspk: db 0

; ---------------------------------------------------------------------
;  Graficos (16 x 16, 2 bytes por fila; GOLIAT 32 x 32, 4 bytes por fila)
;  Todos los personajes miran a la derecha; el motor los da la vuelta.
; ---------------------------------------------------------------------
; TOMI, el remachador
P_STAND:
        db %00000011,%11000000   ; ......XXXX......
        db %00001111,%11100000   ; ....XXXXXXX.....
        db %00011111,%11111100   ; ...XXXXXXXXXXX..
        db %00001111,%10100000   ; ....XXXXX.X.....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000011,%11000000   ; ......XXXX......
        db %00001101,%10110000   ; ....XX.XX.XX....
        db %00011101,%10111000   ; ...XXX.XX.XXX...
        db %00110111,%11101100   ; ..XX.XXXXXX.XX..
        db %00110111,%11101100   ; ..XX.XXXXXX.XX..
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000111,%01110000   ; .....XXX.XXX....
        db %00000110,%00110000   ; .....XX...XX....
        db %00000110,%00110000   ; .....XX...XX....
        db %00001110,%00111100   ; ....XXX...XXXX..
P_WALK1:
        db %00000011,%11000000   ; ......XXXX......
        db %00001111,%11100000   ; ....XXXXXXX.....
        db %00011111,%11111100   ; ...XXXXXXXXXXX..
        db %00001111,%10100000   ; ....XXXXX.X.....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000011,%11000000   ; ......XXXX......
        db %00000111,%11000000   ; .....XXXXX......
        db %00001111,%11100000   ; ....XXXXXXX.....
        db %00011111,%11110000   ; ...XXXXXXXXX....
        db %00110111,%11101000   ; ..XX.XXXXXX.X...
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00001110,%01110000   ; ....XXX..XXX....
        db %00011100,%00111000   ; ...XXX....XXX...
        db %00111000,%00011000   ; ..XXX......XX...
        db %00111000,%00011100   ; ..XXX......XXX..
P_WALK2:
        db %00000011,%11000000   ; ......XXXX......
        db %00001111,%11100000   ; ....XXXXXXX.....
        db %00011111,%11111100   ; ...XXXXXXXXXXX..
        db %00001111,%10100000   ; ....XXXXX.X.....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000011,%11000000   ; ......XXXX......
        db %00000111,%11000000   ; .....XXXXX......
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000111,%11110000   ; .....XXXXXXX....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000011,%11000000   ; ......XXXX......
        db %00000011,%10000000   ; ......XXX.......
        db %00000011,%10000000   ; ......XXX.......
        db %00000011,%11100000   ; ......XXXXX.....
P_JUMP:
        db %00000011,%11000000   ; ......XXXX......
        db %00001111,%11100000   ; ....XXXXXXX.....
        db %00011111,%11111100   ; ...XXXXXXXXXXX..
        db %00001111,%10100000   ; ....XXXXX.X.....
        db %01101111,%11110110   ; .XX.XXXXXXXX.XX.
        db %01100111,%11100110   ; .XX..XXXXXX..XX.
        db %00110011,%11001100   ; ..XX..XXXX..XX..
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00011100,%00111000   ; ...XXX....XXX...
        db %00111000,%00011100   ; ..XXX......XXX..
        db %01110000,%00001100   ; .XXX........XX..
        db %01100000,%00001110   ; .XX.........XXX.
P_CL1:
        db %01100011,%11000000   ; .XX...XXXX......
        db %01100111,%11100000   ; .XX..XXXXXX.....
        db %00101111,%11110000   ; ..X.XXXXXXXX....
        db %00101111,%11110000   ; ..X.XXXXXXXX....
        db %00111111,%11110000   ; ..XXXXXXXXXX....
        db %00011111,%11110110   ; ...XXXXXXXXX.XX.
        db %00001111,%11111110   ; ....XXXXXXXXXXX.
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000110,%01100000   ; .....XX..XX.....
        db %00000110,%01100000   ; .....XX..XX.....
        db %00000110,%01110000   ; .....XX..XXX....
        db %00001110,%01110000   ; ....XXX..XXX....
        db %00001110,%00000000   ; ....XXX.........
P_DIE:
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00111111,%11111100   ; ..XXXXXXXXXXXX..
        db %00001011,%11010000   ; ....X.XXXX.X....
        db %00001101,%10110000   ; ....XX.XX.XX....
        db %00001011,%11010000   ; ....X.XXXX.X....
        db %00000110,%01100000   ; .....XX..XX.....
        db %00000011,%11000000   ; ......XXXX......
        db %00110111,%11101100   ; ..XX.XXXXXX.XX..
        db %00111111,%11111100   ; ..XXXXXXXXXXXX..
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000110,%01100000   ; .....XX..XX.....
        db %00000110,%01100000   ; .....XX..XX.....
        db %00000110,%01100000   ; .....XX..XX.....
        db %00001110,%01110000   ; ....XXX..XXX....
P_DEAD:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %01100000,%00000000   ; .XX.............
        db %11110010,%00010000   ; XXXX..X....X....
        db %11111111,%11111011   ; XXXXXXXXXXXXX.XX
        db %11011111,%11111111   ; XX.XXXXXXXXXXXXX
        db %11110111,%11111011   ; XXXX.XXXXXXXX.XX
        db %01100001,%00001000   ; .XX....X....X...
        db %00000000,%00000000   ; ................
; La llave gigante: en alto y de frente
W_UP:
        db %00000110,%01100000   ; .....XX..XX.....
        db %00000110,%01100000   ; .....XX..XX.....
        db %00000110,%01100000   ; .....XX..XX.....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000011,%11000000   ; ......XXXX......
        db %00000001,%10000000   ; .......XX.......
        db %00000001,%10000000   ; .......XX.......
        db %00000001,%10000000   ; .......XX.......
        db %00000001,%10000000   ; .......XX.......
        db %00000001,%10000000   ; .......XX.......
        db %00000001,%10000000   ; .......XX.......
        db %00000001,%10000000   ; .......XX.......
        db %00000011,%11000000   ; ......XXXX......
        db %00000011,%11000000   ; ......XXXX......
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
W_FWD:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00111000   ; ..........XXX...
        db %00000000,%00011110   ; ...........XXXX.
        db %11111111,%11111000   ; XXXXXXXXXXXXX...
        db %11111111,%11111000   ; XXXXXXXXXXXXX...
        db %00000000,%00011110   ; ...........XXXX.
        db %00000000,%00111000   ; ..........XXX...
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
; Objetos que se recogen
I_WREN:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00100100   ; ..........X..X..
        db %00000000,%00110110   ; ..........XX.XX.
        db %00000000,%00011110   ; ...........XXXX.
        db %00000000,%00111100   ; ..........XXXX..
        db %00000000,%01110000   ; .........XXX....
        db %00000000,%11100000   ; ........XXX.....
        db %00000001,%11000000   ; .......XXX......
        db %00000011,%10000000   ; ......XXX.......
        db %00000111,%00000000   ; .....XXX........
        db %00001110,%00000000   ; ....XXX.........
        db %00011100,%00000000   ; ...XXX..........
        db %00111000,%00000000   ; ..XXX...........
        db %00110000,%00000000   ; ..XX............
        db %00000000,%00000000   ; ................
I_TOOL:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000011,%11000000   ; ......XXXX......
        db %00000100,%00100000   ; .....X....X.....
        db %01111111,%11111110   ; .XXXXXXXXXXXXXX.
        db %01000000,%00000010   ; .X............X.
        db %01111111,%11111110   ; .XXXXXXXXXXXXXX.
        db %01000001,%10000010   ; .X.....XX.....X.
        db %01000010,%01000010   ; .X....X..X....X.
        db %01000001,%10000010   ; .X.....XX.....X.
        db %01000000,%00000010   ; .X............X.
        db %01111111,%11111110   ; .XXXXXXXXXXXXXX.
I_HELM:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00011101,%10111000   ; ...XXX.XX.XXX...
        db %00111101,%10111100   ; ..XXXX.XX.XXXX..
        db %00111101,%10111100   ; ..XXXX.XX.XXXX..
        db %01111111,%11111110   ; .XXXXXXXXXXXXXX.
        db %11111111,%11111111   ; XXXXXXXXXXXXXXXX
        db %11111111,%11111111   ; XXXXXXXXXXXXXXXX
        db %00000000,%00000000   ; ................
I_OIL:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000010   ; ..............X.
        db %00000000,%00000100   ; .............X..
        db %00001100,%00001000   ; ....XX......X...
        db %00011110,%00010000   ; ...XXXX....X....
        db %00111111,%00100000   ; ..XXXXXX..X.....
        db %01111111,%11000000   ; .XXXXXXXXX......
        db %01111111,%11000000   ; .XXXXXXXXX......
        db %01100000,%01000000   ; .XX......X......
        db %01111111,%11000000   ; .XXXXXXXXX......
        db %01111111,%11000000   ; .XXXXXXXXX......
        db %01111111,%11000000   ; .XXXXXXXXX......
        db %00000000,%00000000   ; ................
I_FUSE:
        db %00000000,%00000000   ; ................
        db %00000011,%11000000   ; ......XXXX......
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000101,%10100000   ; .....X.XX.X.....
        db %00000101,%10100000   ; .....X.XX.X.....
        db %00000101,%10100000   ; .....X.XX.X.....
        db %00000101,%10100000   ; .....X.XX.X.....
        db %00000101,%10100000   ; .....X.XX.X.....
        db %00000101,%10100000   ; .....X.XX.X.....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000011,%11000000   ; ......XXXX......
        db %00000001,%10000000   ; .......XX.......
        db %00000001,%10000000   ; .......XX.......
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00010000,%00001000   ; ...X........X...
        db %00011111,%11111000   ; ...XXXXXXXXXX...
; ANA, la ingeniera (y el corazon del rescate)
ANA1:
        db %00000011,%11000000   ; ......XXXX......
        db %00000111,%11101100   ; .....XXXXXX.XX..
        db %00000101,%10111000   ; .....X.XX.XXX...
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000011,%11000000   ; ......XXXX......
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00110111,%11101100   ; ..XX.XXXXXX.XX..
        db %00100111,%11100100   ; ..X..XXXXXX..X..
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00000010,%01000000   ; ......X..X......
        db %00000010,%01000000   ; ......X..X......
        db %00000110,%01100000   ; .....XX..XX.....
ANA2:
        db %00000011,%11000000   ; ......XXXX......
        db %00000111,%11101100   ; .....XXXXXX.XX..
        db %00000101,%10111000   ; .....X.XX.XXX...
        db %00000111,%11100110   ; .....XXXXXX..XX.
        db %00000011,%11001100   ; ......XXXX..XX..
        db %00001111,%11111000   ; ....XXXXXXXXX...
        db %00011111,%11110000   ; ...XXXXXXXXX....
        db %00110111,%11100000   ; ..XX.XXXXXX.....
        db %00100111,%11100000   ; ..X..XXXXXX.....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00000010,%01000000   ; ......X..X......
        db %00000010,%01000000   ; ......X..X......
        db %00000110,%01100000   ; .....XX..XX.....
HEART:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00011110,%01111000   ; ...XXXX..XXXX...
        db %00111111,%11111100   ; ..XXXXXXXXXXXX..
        db %00111011,%11111100   ; ..XXX.XXXXXXXX..
        db %00110111,%11111100   ; ..XX.XXXXXXXXX..
        db %00111111,%11111100   ; ..XXXXXXXXXXXX..
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00000011,%11000000   ; ......XXXX......
        db %00000001,%10000000   ; .......XX.......
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
; Peligros
COG1:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000011,%11000000   ; ......XXXX......
        db %00011011,%11011000   ; ...XX.XXXX.XX...
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00001110,%01110000   ; ....XXX..XXX....
        db %01111100,%00111110   ; .XXXXX....XXXXX.
        db %01111001,%10011110   ; .XXXX..XX..XXXX.
        db %01111001,%10011110   ; .XXXX..XX..XXXX.
        db %01111100,%00111110   ; .XXXXX....XXXXX.
        db %00001110,%01110000   ; ....XXX..XXX....
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00011011,%11011000   ; ...XX.XXXX.XX...
        db %00000011,%11000000   ; ......XXXX......
COG2:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000100,%00100000   ; .....X....X.....
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00101111,%11110100   ; ..X.XXXXXXXX.X..
        db %01111110,%01111110   ; .XXXXXX..XXXXXX.
        db %00111100,%00111100   ; ..XXXX....XXXX..
        db %00111001,%10011100   ; ..XXX..XX..XXX..
        db %00111001,%10011100   ; ..XXX..XX..XXX..
        db %00111100,%00111100   ; ..XXXX....XXXX..
        db %01111110,%01111110   ; .XXXXXX..XXXXXX.
        db %00101111,%11110100   ; ..X.XXXXXXXX.X..
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00000100,%00100000   ; .....X....X.....
SPK1:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000001,%00000000   ; .......X........
        db %00001001,%10010000   ; ....X..XX..X....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00101111,%11110100   ; ..X.XXXXXXXX.X..
        db %00011101,%10111000   ; ...XXX.XX.XXX...
        db %00111101,%10111100   ; ..XXXX.XX.XXXX..
        db %01111111,%11111110   ; .XXXXXXXXXXXXXX.
        db %00111111,%11111100   ; ..XXXXXXXXXXXX..
        db %00011100,%00111000   ; ...XXX....XXX...
        db %00111111,%11111100   ; ..XXXXXXXXXXXX..
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00000111,%11100000   ; .....XXXXXX.....
SPK2:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00001000,%00010000   ; ....X......X....
        db %01000110,%01100010   ; .X...XX..XX...X.
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00011101,%10111000   ; ...XXX.XX.XXX...
        db %00111101,%10111100   ; ..XXXX.XX.XXXX..
        db %00111111,%11111100   ; ..XXXXXXXXXXXX..
        db %01111111,%11111110   ; .XXXXXXXXXXXXXX.
        db %00111011,%11011100   ; ..XXX.XXXX.XXX..
        db %00011100,%00111000   ; ...XXX....XXX...
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00000111,%11100000   ; .....XXXXXX.....
BOLT:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00011111,%11111000   ; ...XXXXXXXXXX...
        db %00011011,%11011000   ; ...XX.XXXX.XX...
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00000011,%11000000   ; ......XXXX......
        db %00000010,%11000000   ; ......X.XX......
        db %00000011,%01000000   ; ......XX.X......
        db %00000010,%11000000   ; ......X.XX......
        db %00000011,%01000000   ; ......XX.X......
        db %00000010,%11000000   ; ......X.XX......
        db %00000001,%10000000   ; .......XX.......
        db %00000000,%00000000   ; ................
CRATE:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %01111111,%11111110   ; .XXXXXXXXXXXXXX.
        db %01100000,%00000110   ; .XX..........XX.
        db %01010000,%00001010   ; .X.X........X.X.
        db %01001000,%00010010   ; .X..X......X..X.
        db %01000100,%00100010   ; .X...X....X...X.
        db %01000010,%01000010   ; .X....X..X....X.
        db %01000001,%10000010   ; .X.....XX.....X.
        db %01000010,%01000010   ; .X....X..X....X.
        db %01000100,%00100010   ; .X...X....X...X.
        db %01011000,%00011010   ; .X.XX......XX.X.
        db %01100000,%00000110   ; .XX..........XX.
        db %01111111,%11111110   ; .XXXXXXXXXXXXXX.
STM0:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000001,%00000000   ; .......X........
        db %00000100,%10100000   ; .....X..X.X.....
        db %00000010,%10000000   ; ......X.X.......
        db %00001001,%00100000   ; ....X..X..X.....
        db %00000011,%11000000   ; ......XXXX......
STM1:
        db %00010010,%01001000   ; ...X..X..X..X...
        db %01001100,%11010010   ; .X..XX..XX.X..X.
        db %00110011,%00110100   ; ..XX..XX..XX.X..
        db %01011100,%11100100   ; .X.XXX..XXX..X..
        db %00100111,%10011000   ; ..X..XXXX..XX...
        db %00011011,%01100000   ; ...XX.XX.XX.....
        db %00001111,%11101000   ; ....XXXXXXX.X...
        db %00010111,%11010000   ; ...X.XXXXX.X....
        db %00001101,%01100000   ; ....XX.X.XX.....
        db %00000111,%11000000   ; .....XXXXX......
        db %00000011,%10000000   ; ......XXX.......
        db %00000101,%01000000   ; .....X.X.X......
        db %00000011,%10000000   ; ......XXX.......
        db %00000011,%10000000   ; ......XXX.......
        db %00000111,%11000000   ; .....XXXXX......
        db %00000011,%11000000   ; ......XXXX......
STM2:
        db %00100100,%10010000   ; ..X..X..X..X....
        db %10011001,%10100100   ; X..XX..XX.X..X..
        db %01100110,%01101010   ; .XX..XX..XX.X.X.
        db %00111001,%11001100   ; ..XXX..XXX..XX..
        db %01001111,%00110010   ; .X..XXXX..XX..X.
        db %00001101,%10110000   ; ....XX.XX.XX....
        db %00010111,%11110000   ; ...X.XXXXXXX....
        db %00001111,%11010000   ; ....XXXXXX.X....
        db %00000110,%11000000   ; .....XX.XX......
        db %00000111,%11000000   ; .....XXXXX......
        db %00000011,%10000000   ; ......XXX.......
        db %00000010,%10000000   ; ......X.X.......
        db %00000111,%11000000   ; .....XXXXX......
        db %00000011,%10000000   ; ......XXX.......
        db %00000111,%11000000   ; .....XXXXX......
        db %00000011,%11000000   ; ......XXXX......
FLM1:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000010,%00000000   ; ......X.........
        db %00000110,%00010000   ; .....XX....X....
        db %00001110,%00110000   ; ....XXX...XX....
        db %00011110,%01110100   ; ...XXXX..XXX.X..
        db %00111111,%01111100   ; ..XXXXXX.XXXXX..
        db %00111011,%11101100   ; ..XXX.XXXXX.XX..
        db %01110011,%11001110   ; .XXX..XXXX..XXX.
        db %01100001,%10000110   ; .XX....XX....XX.
        db %01110011,%11001110   ; .XXX..XXXX..XXX.
        db %00111111,%11111100   ; ..XXXXXXXXXXXX..
FLM2:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%01000000   ; .........X......
        db %00001000,%01100000   ; ....X....XX.....
        db %00001100,%01110000   ; ....XX...XXX....
        db %00101110,%01111000   ; ..X.XXX..XXXX...
        db %00111110,%11111100   ; ..XXXXX.XXXXXX..
        db %00110111,%11011100   ; ..XX.XXXXX.XXX..
        db %01110011,%11001110   ; .XXX..XXXX..XXX.
        db %01100001,%10000110   ; .XX....XX....XX.
        db %01110011,%11001110   ; .XXX..XXXX..XXX.
        db %00111111,%11111100   ; ..XXXXXXXXXXXX..
POOF:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00010001,%00010000   ; ...X...X...X....
        db %01000100,%01000100   ; .X...X...X...X..
        db %00011010,%10110000   ; ...XX.X.X.XX....
        db %00100111,%11001000   ; ..X..XXXXX..X...
        db %01011100,%01110100   ; .X.XXX...XXX.X..
        db %00011001,%00110000   ; ...XX..X..XX....
        db %01011100,%01110100   ; .X.XXX...XXX.X..
        db %00100111,%11001000   ; ..X..XXXXX..X...
        db %00011010,%10110000   ; ...XX.X.X.XX....
        db %01000100,%01000100   ; .X...X...X...X..
        db %00010001,%00010000   ; ...X...X...X....
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
; Puntos que se ven al saltar o romper algo (5 filas de 16 pixeles)
ptsgfx: dw P300,P500,P800
P100:
        db %00010011,%10111000   ; ...X..XXX.XXX...
        db %00110010,%10101000   ; ..XX..X.X.X.X...
        db %00010010,%10101000   ; ...X..X.X.X.X...
        db %00010010,%10101000   ; ...X..X.X.X.X...
        db %00111011,%10111000   ; ..XXX.XXX.XXX...
P300:
        db %00111011,%10111000   ; ..XXX.XXX.XXX...
        db %00001010,%10101000   ; ....X.X.X.X.X...
        db %00011010,%10101000   ; ...XX.X.X.X.X...
        db %00001010,%10101000   ; ....X.X.X.X.X...
        db %00111011,%10111000   ; ..XXX.XXX.XXX...
P500:
        db %00111011,%10111000   ; ..XXX.XXX.XXX...
        db %00100010,%10101000   ; ..X...X.X.X.X...
        db %00111010,%10101000   ; ..XXX.X.X.X.X...
        db %00001010,%10101000   ; ....X.X.X.X.X...
        db %00111011,%10111000   ; ..XXX.XXX.XXX...
P800:
        db %00111011,%10111000   ; ..XXX.XXX.XXX...
        db %00101010,%10101000   ; ..X.X.X.X.X.X...
        db %00111010,%10101000   ; ..XXX.X.X.X.X...
        db %00101010,%10101000   ; ..X.X.X.X.X.X...
        db %00111011,%10111000   ; ..XXX.XXX.XXX...
; Plataforma del ascensor (solo las 4 primeras filas)
LIFT:
        db %11111111,%11111111   ; XXXXXXXXXXXXXXXX
        db %10101010,%10101011   ; X.X.X.X.X.X.X.XX
        db %11111111,%11111111   ; XXXXXXXXXXXXXXXX
        db %01100000,%00000110   ; .XX..........XX.
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
; Decorados del fondo: el horno y la toma de vapor
FURN:
        db %11111111,%11111111   ; XXXXXXXXXXXXXXXX
        db %10000000,%00000001   ; X..............X
        db %11111111,%11111111   ; XXXXXXXXXXXXXXXX
        db %01000000,%00000010   ; .X............X.
        db %01011111,%11111010   ; .X.XXXXXXXXXX.X.
        db %01010000,%00001010   ; .X.X........X.X.
        db %01010101,%10101010   ; .X.X.X.XX.X.X.X.
        db %01010101,%10101010   ; .X.X.X.XX.X.X.X.
        db %01010000,%00001010   ; .X.X........X.X.
        db %01011111,%11111010   ; .X.XXXXXXXXXX.X.
        db %01000000,%00000010   ; .X............X.
        db %01111111,%11111110   ; .XXXXXXXXXXXXXX.
        db %01001111,%11110010   ; .X..XXXXXXXX..X.
        db %01000000,%00000010   ; .X............X.
        db %11111111,%11111111   ; XXXXXXXXXXXXXXXX
        db %11111111,%11111111   ; XXXXXXXXXXXXXXXX
PIPE:
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00000000,%00000000   ; ................
        db %00001111,%11110000   ; ....XXXXXXXX....
        db %00000100,%00100000   ; .....X....X.....
        db %00000111,%11100000   ; .....XXXXXX.....
        db %00001111,%11110000   ; ....XXXXXXXX....
; GOLIAT, el coloso de hierro (32 x 32)
G_IDLE:
        db %00000000,%00000011,%11000000,%00000000   ; ..............XXXX..............
        db %00000000,%00000001,%10000000,%00000000   ; ...............XX...............
        db %00000000,%00111111,%11111100,%00000000   ; ..........XXXXXXXXXXXX..........
        db %00000000,%01111111,%11111110,%00000000   ; .........XXXXXXXXXXXXXX.........
        db %00000000,%01100000,%00000110,%00000000   ; .........XX..........XX.........
        db %00000000,%01101110,%01110110,%00000000   ; .........XX.XXX..XXX.XX.........
        db %00000000,%01101010,%01010110,%00000000   ; .........XX.X.X..X.X.XX.........
        db %00000000,%01101110,%01110110,%00000000   ; .........XX.XXX..XXX.XX.........
        db %00000000,%01100000,%00000110,%00000000   ; .........XX..........XX.........
        db %00000000,%01101111,%11110110,%00000000   ; .........XX.XXXXXXXX.XX.........
        db %00000000,%01101010,%10100110,%00000000   ; .........XX.X.X.X.X..XX.........
        db %00000000,%01111111,%11111110,%00000000   ; .........XXXXXXXXXXXXXX.........
        db %00000000,%00011111,%11111000,%00000000   ; ...........XXXXXXXXXX...........
        db %00011111,%11111111,%11111111,%11111000   ; ...XXXXXXXXXXXXXXXXXXXXXXXXXX...
        db %00111111,%11111111,%11111111,%11111100   ; ..XXXXXXXXXXXXXXXXXXXXXXXXXXXX..
        db %00111011,%11111111,%11111111,%11011100   ; ..XXX.XXXXXXXXXXXXXXXXXXXX.XXX..
        db %00111011,%01111111,%11111110,%11011100   ; ..XXX.XX.XXXXXXXXXXXXXX.XX.XXX..
        db %00111011,%01000000,%00000010,%11011100   ; ..XXX.XX.X............X.XX.XXX..
        db %00111011,%01011100,%00111010,%11011100   ; ..XXX.XX.X.XXX....XXX.X.XX.XXX..
        db %00111011,%01000000,%00000010,%11011100   ; ..XXX.XX.X............X.XX.XXX..
        db %00111011,%01111111,%11111110,%11011100   ; ..XXX.XX.XXXXXXXXXXXXXX.XX.XXX..
        db %00111011,%11111111,%11111111,%11011100   ; ..XXX.XXXXXXXXXXXXXXXXXXXX.XXX..
        db %00111001,%11111111,%11111111,%10011100   ; ..XXX..XXXXXXXXXXXXXXXXXX..XXX..
        db %01111100,%11111111,%11111111,%00111110   ; .XXXXX..XXXXXXXXXXXXXXXX..XXXXX.
        db %01010100,%11111100,%00111111,%00101010   ; .X.X.X..XXXXXX....XXXXXX..X.X.X.
        db %00000000,%11111100,%00111111,%00000000   ; ........XXXXXX....XXXXXX........
        db %00000000,%11001100,%00110011,%00000000   ; ........XX..XX....XX..XX........
        db %00000000,%11111100,%00111111,%00000000   ; ........XXXXXX....XXXXXX........
        db %00000000,%11001100,%00110011,%00000000   ; ........XX..XX....XX..XX........
        db %00000001,%11111100,%00111111,%10000000   ; .......XXXXXXX....XXXXXXX.......
        db %00000011,%11111100,%00111111,%11000000   ; ......XXXXXXXX....XXXXXXXX......
        db %00000011,%11111100,%00111111,%11000000   ; ......XXXXXXXX....XXXXXXXX......
G_UP:
        db %00110000,%00000011,%11000000,%00001100   ; ..XX..........XXXX..........XX..
        db %01111000,%00000001,%10000000,%00011110   ; .XXXX..........XX..........XXXX.
        db %01011000,%00111111,%11111100,%00011010   ; .X.XX.....XXXXXXXXXXXX.....XX.X.
        db %00111000,%01111111,%11111110,%00011100   ; ..XXX....XXXXXXXXXXXXXX....XXX..
        db %00111000,%01100000,%00000110,%00011100   ; ..XXX....XX..........XX....XXX..
        db %00111000,%01101110,%01110110,%00011100   ; ..XXX....XX.XXX..XXX.XX....XXX..
        db %00111000,%01101110,%01110110,%00011100   ; ..XXX....XX.XXX..XXX.XX....XXX..
        db %00111000,%01101010,%01010110,%00011100   ; ..XXX....XX.X.X..X.X.XX....XXX..
        db %00111000,%01100000,%00000110,%00011100   ; ..XXX....XX..........XX....XXX..
        db %00111000,%01101111,%11110110,%00011100   ; ..XXX....XX.XXXXXXXX.XX....XXX..
        db %00111000,%01101000,%00010110,%00011100   ; ..XXX....XX.X......X.XX....XXX..
        db %00111000,%01111111,%11111110,%00011100   ; ..XXX....XXXXXXXXXXXXXX....XXX..
        db %00111000,%00011111,%11111000,%00011100   ; ..XXX......XXXXXXXXXX......XXX..
        db %00111111,%11111111,%11111111,%11111100   ; ..XXXXXXXXXXXXXXXXXXXXXXXXXXXX..
        db %00111111,%11111111,%11111111,%11111100   ; ..XXXXXXXXXXXXXXXXXXXXXXXXXXXX..
        db %00000011,%11111111,%11111111,%11000000   ; ......XXXXXXXXXXXXXXXXXXXX......
        db %00000011,%01111111,%11111110,%11000000   ; ......XX.XXXXXXXXXXXXXX.XX......
        db %00000011,%01000000,%00000010,%11000000   ; ......XX.X............X.XX......
        db %00000011,%01011100,%00111010,%11000000   ; ......XX.X.XXX....XXX.X.XX......
        db %00000011,%01000000,%00000010,%11000000   ; ......XX.X............X.XX......
        db %00000011,%01111111,%11111110,%11000000   ; ......XX.XXXXXXXXXXXXXX.XX......
        db %00000011,%11111111,%11111111,%11000000   ; ......XXXXXXXXXXXXXXXXXXXX......
        db %00000001,%11111111,%11111111,%10000000   ; .......XXXXXXXXXXXXXXXXXX.......
        db %00000000,%11111111,%11111111,%00000000   ; ........XXXXXXXXXXXXXXXX........
        db %00000000,%11111100,%00111111,%00000000   ; ........XXXXXX....XXXXXX........
        db %00000000,%11111100,%00111111,%00000000   ; ........XXXXXX....XXXXXX........
        db %00000000,%11001100,%00110011,%00000000   ; ........XX..XX....XX..XX........
        db %00000000,%11111100,%00111111,%00000000   ; ........XXXXXX....XXXXXX........
        db %00000000,%11001100,%00110011,%00000000   ; ........XX..XX....XX..XX........
        db %00000001,%11111100,%00111111,%10000000   ; .......XXXXXXX....XXXXXXX.......
        db %00000011,%11111100,%00111111,%11000000   ; ......XXXXXXXX....XXXXXXXX......
        db %00000011,%11111100,%00111111,%11000000   ; ......XXXXXXXX....XXXXXXXX......
G_THR:
        db %00000000,%00000011,%11000000,%00001100   ; ..............XXXX..........XX..
        db %00000000,%00000001,%10000000,%00011110   ; ...............XX..........XXXX.
        db %00000000,%00111111,%11111100,%00011010   ; ..........XXXXXXXXXXXX.....XX.X.
        db %00000000,%01111111,%11111110,%00011100   ; .........XXXXXXXXXXXXXX....XXX..
        db %00000000,%01100000,%00000110,%00011100   ; .........XX..........XX....XXX..
        db %00000000,%01101110,%01110110,%00011100   ; .........XX.XXX..XXX.XX....XXX..
        db %00000000,%01101110,%01110110,%00011100   ; .........XX.XXX..XXX.XX....XXX..
        db %00000000,%01101010,%01010110,%00011100   ; .........XX.X.X..X.X.XX....XXX..
        db %00000000,%01100000,%00000110,%00011100   ; .........XX..........XX....XXX..
        db %00000000,%01101111,%11110110,%00011100   ; .........XX.XXXXXXXX.XX....XXX..
        db %00000000,%01101000,%00010110,%00011100   ; .........XX.X......X.XX....XXX..
        db %00000000,%01111111,%11111110,%00011100   ; .........XXXXXXXXXXXXXX....XXX..
        db %00000000,%00011111,%11111000,%00011100   ; ...........XXXXXXXXXX......XXX..
        db %00011111,%11111111,%11111111,%11111100   ; ...XXXXXXXXXXXXXXXXXXXXXXXXXXX..
        db %00111111,%11111111,%11111111,%11111100   ; ..XXXXXXXXXXXXXXXXXXXXXXXXXXXX..
        db %00111011,%11111111,%11111111,%11000000   ; ..XXX.XXXXXXXXXXXXXXXXXXXX......
        db %00111011,%01111111,%11111110,%11000000   ; ..XXX.XX.XXXXXXXXXXXXXX.XX......
        db %00111011,%01000000,%00000010,%11000000   ; ..XXX.XX.X............X.XX......
        db %00111011,%01011100,%00111010,%11000000   ; ..XXX.XX.X.XXX....XXX.X.XX......
        db %00111011,%01000000,%00000010,%11000000   ; ..XXX.XX.X............X.XX......
        db %00111011,%01111111,%11111110,%11000000   ; ..XXX.XX.XXXXXXXXXXXXXX.XX......
        db %00111011,%11111111,%11111111,%11000000   ; ..XXX.XXXXXXXXXXXXXXXXXXXX......
        db %00111001,%11111111,%11111111,%10000000   ; ..XXX..XXXXXXXXXXXXXXXXXX.......
        db %01111100,%11111111,%11111111,%00000000   ; .XXXXX..XXXXXXXXXXXXXXXX........
        db %01010100,%11111100,%00111111,%00000000   ; .X.X.X..XXXXXX....XXXXXX........
        db %00000000,%11111100,%00111111,%00000000   ; ........XXXXXX....XXXXXX........
        db %00000000,%11001100,%00110011,%00000000   ; ........XX..XX....XX..XX........
        db %00000000,%11111100,%00111111,%00000000   ; ........XXXXXX....XXXXXX........
        db %00000000,%11001100,%00110011,%00000000   ; ........XX..XX....XX..XX........
        db %00000001,%11111100,%00111111,%10000000   ; .......XXXXXXX....XXXXXXX.......
        db %00000011,%11111100,%00111111,%11000000   ; ......XXXXXXXX....XXXXXXXX......
        db %00000011,%11111100,%00111111,%11000000   ; ......XXXXXXXX....XXXXXXXX......

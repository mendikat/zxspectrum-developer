; =====================================================================
;  METAMORPHOSIS - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde METAMORPHOSIS.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara la tabla de lineas, los sprites desplazados y el GDU A
;    49155  juega una partida completa; devuelve BC=1 si hay record
;    49158  dibuja las figuras de la presentacion (lista elegida en 49167)
;    49161  record: 6 cifras en BCD (3 bytes, el mas alto primero)
;    49164  puntos de la ultima partida, igual
;    49167  0 figuras de las instrucciones, 1 las de la portada
;
;  El campo tiene una rejilla de 8 x 5 puntos. Arriba, la nave madre va
;  y viene y deja caer semillas en los puntos libres de la fila de
;  arriba (solo en esa); es indestructible.
;  Cada semilla, al cabo de un rato, se abre y sale una polilla: blanca
;  con alas moradas (cae de un disparo) o, desde la ronda 2, roja con
;  verde (el primer disparo la vuelve blanca). Las polillas posadas
;  aletean, sueltan muchas bombas y de vez en cuando saltan a un punto
;  vecino de su fila o de la de abajo: nunca suben. A ratos una se
;  lanza en picado contra tu nave soltando bombas.
;  Abajo hay unos numeros (1-4 en la ronda 1, 1-5 en la 2 y 1-6 desde
;  la 3). La polilla que baja de la ultima fila, o que se cuela por
;  abajo en un picado, vuela por encima de tu nave hasta el primer
;  numero libre y lo convierte en un huevo. Con todos los huevos puestos
;  se limpia la pantalla (polillas, semillas, rejilla y nave madre), los
;  huevos despegan y de cada uno sale un pajaro mutante. Los pajaros
;  vuelan en fila, deprisa y soltando bombas, siguiendo a la cabeza, que
;  baja persiguiendo tu nave; tres veces salen por abajo y vuelven a entrar
;  por arriba, y luego se van. Cuando no queda ninguno, o si te matan
;  mientras estan, se pasa a la siguiente pantalla (sin bonus).
;  La pantalla tambien acaba cuando la nave madre ha sembrado todas sus
;  semillas y no queda nada en la rejilla: entonces hay 1000 puntos de
;  bonus por cada numero defendido (que no es un huevo), contados uno a
;  uno en el centro de la pantalla.
;
;  Puntos: semilla 60; polilla roja tocada 13; polilla blanca 32, o de
;  50 a 90 en picado (mas cuanto antes la derribes); pajaro 80; disparo
;  que da en la nave madre 10 (no cae, pero se pone blanca); bonus
;  1000 por numero defendido. Vida extra a 6000.
;
;  Sprites de 16x16 con XOR, guardados desplazados 0-7 pixeles. Una
;  polilla posada ocupa justo 2 x 2 celdas: alas de un color arriba y
;  cuerpo de otro abajo. Los colores del campo se rehacen cada
;  fotograma.
; =====================================================================

LTLO    EQU $F600       ; byte bajo de la direccion de cada linea (y = 0-191)
SHIFTED EQU $E000       ; sprites desplazados: NSPR x 8 x 48 bytes (hasta $F4FF)
UDG     EQU 65368
NSPR    EQU 14
NENT    EQU 24          ; semillas y polillas a la vez
NBOMB   EQU 8
SHIPY   EQU 168
MOMY    EQU 8

; Sprites
SP_WA   EQU 0           ; polilla blanca, dos alas
SP_SA   EQU 2           ; polilla roja
SP_SEED EQU 4
SP_EA   EQU 5           ; explosion
SP_EB   EQU 6
SP_SHIP EQU 7
SP_ML   EQU 8           ; nave madre, mitad izquierda y derecha
SP_MR   EQU 9
SP_BA   EQU 10          ; pajaro mutante (sale de los huevos), dos aleteos
SP_BB   EQU 11
SP_MLB  EQU 12          ; nave madre, segundo dibujo (SP_ML + 4)
SP_MRB  EQU 13

; Entidad (16 bytes, IX)
E_ST    EQU 0           ; 0 libre, 1 semilla cayendo, 2 semilla, 3 posada,
                        ; 4 saltando, 5 en picado, 6 volviendo, 7 explota,
                        ; 8 bajando hacia los numeros (E_SP = 255),
                        ; 9 huevo que despega, 10 pajaro mutante
                        ; (los dos con E_SP = 255 y E_TX = puesto)
E_TY    EQU 1           ; 0 blanca, 1 roja
E_X     EQU 2
E_Y     EQU 3
E_SP    EQU 4           ; su punto
E_T     EQU 5           ; cuenta atras
E_PH    EQU 6           ; desfase del aleteo
E_DR    EQU 7           ; 1 si esta dibujada
E_DX    EQU 8           ; donde y que se dibujo
E_DY    EQU 9
E_DS    EQU 10
E_TX    EQU 11          ; punto al que salta
E_VY    EQU 12
E_N     EQU 13          ; pasos / fotogramas de picado
E_VX    EQU 14
E_B     EQU 15          ; bombas soltadas en el picado

WINGW   EQU $43         ; blanca: alas moradas, cuerpo blanco
BODYW   EQU $47
WINGS   EQU $42         ; roja: alas rojas, cuerpo verde
BODYS   EQU $44
FIELDAT EQU $47

        ORG 49152
        jp setup
        jp game
        jp titleart
hiscore: db 0,0,0
score:  db 0,0,0
tsel:   db 1

; ---------------------------------------------------------------------
;  Preparacion
; ---------------------------------------------------------------------
setup:  ld a,r
        ld l,a
        ld a,(23672)
        ld h,a
        or l
        jr nz,su1
        inc l
su1:    ld (rseed),hl
        ld c,0                  ; tabla de lineas de pantalla
        ld hl,LTLO
su2:    ld a,c
        and $38
        rlca
        rlca
        ld (hl),a
        inc h
        ld a,c
        and 7
        ld b,a
        ld a,c
        rrca
        rrca
        rrca
        and $18
        or b
        or $40
        ld (hl),a
        dec h
        inc l
        inc c
        ld a,c
        cp 192
        jr nz,su2
        call preshift
        ld hl,glife             ; GDU A: nave pequena
        ld de,UDG
        ld bc,8
        ldir
        ret

; Cada sprite de 16x16 se guarda desplazado 0-7 pixeles (3 bytes por fila)
preshift: ld hl,sprites
        ld de,SHIFTED
        ld b,NSPR
ps1:    push bc
        ld c,0
ps2:    push hl
        ld b,16
ps3:    push bc
        ld a,(hl)
        inc hl
        push hl
        ld l,(hl)
        ld h,a
        xor a
        ld b,c
        inc b
        jr ps5
ps4:    srl h
        rr l
        rra
ps5:    djnz ps4
        ex de,hl
        ld (hl),d
        inc hl
        ld (hl),e
        inc hl
        ld (hl),a
        inc hl
        ex de,hl
        pop hl
        inc hl
        pop bc
        djnz ps3
        pop hl
        inc c
        ld a,c
        cp 8
        jr nz,ps2
        ld bc,32
        add hl,bc
        pop bc
        djnz ps1
        ret

; ---------------------------------------------------------------------
;  Utilidades
; ---------------------------------------------------------------------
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

; B = fila, C = columna -> HL en la pantalla o en los atributos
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

; HL = 3 bytes BCD: 6 cifras en B, C
pbcd:   ld e,3
pb1:    ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,'0'
        call printat
        ld a,(hl)
        and 15
        add a,'0'
        call printat
        inc hl
        dec e
        jr nz,pb1
        ret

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
        ret

; ---------------------------------------------------------------------
;  Dibujo
; ---------------------------------------------------------------------
; HL = sprite A desplazado (E and 7) pixeles
sprptr: ld h,a
        ld l,0                  ; A * 256
        srl a
        ld b,a
        ld a,0
        rra
        ld c,a                  ; + A * 128
        add hl,bc
        ld a,e
        and 7
        add a,a
        add a,a
        add a,a
        add a,a
        ld c,a
        ld b,0                  ; + desplazamiento * 48
        add hl,bc
        add hl,bc
        add hl,bc
        ld bc,SHIFTED
        add hl,bc
        ret

; Sprite A en x = E (0-232), y = D, con XOR; no pasa de la linea 191
drawx:  push de
        call sprptr
        ex de,hl
        pop hl                  ; H = y, L = x
        ld a,l
        rrca
        rrca
        rrca
        and 31
        ld c,a
        ld a,h
        ld b,16
dx1:    cp 192
        ret nc
        push af
        ld l,a
        ld h,LTLO/256
        ld a,(hl)
        inc h
        ld h,(hl)
        add a,c
        ld l,a
        ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        inc l
        ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        inc l
        ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        pop af
        inc a
        djnz dx1
        ret

; Pixel x = E, y = D con XOR
xpix:   ld l,d
        ld h,LTLO/256
        ld a,(hl)
        inc h
        ld h,(hl)
        ld b,a
        ld a,e
        rrca
        rrca
        rrca
        and 31
        add a,b
        ld l,a
        ld a,e
        and 7
        ld b,a
        ld a,$80
        jr z,xp2
xp1:    rrca
        djnz xp1
xp2:    xor (hl)
        ld (hl),a
        ret

; Raya vertical de B pixeles en x = E, y = D, con XOR
xline:  push bc
        call xpix
        pop bc
        inc d
        djnz xline
        ret

; Bomba: zigzag de 4 pixeles en x = E (par), y = D
xbomb:  call xpix
        inc d
        inc e
        call xpix
        inc d
        dec e
        call xpix
        inc d
        inc e
        jp xpix

; La nave madre en x = A, con el dibujo momfr (borra con el mismo)
drawmom: ld e,a
        ld d,MOMY
        ld a,(momfr)
        add a,a
        add a,a
        add a,SP_ML             ; SP_ML/SP_MR o SP_MLB/SP_MRB
        ld c,a
        push bc
        push de
        call drawx
        pop de
        pop bc
        ld a,e
        add a,16
        ld e,a
        ld a,c
        inc a
        jp drawx

; ---------------------------------------------------------------------
;  Teclado: bit 0 izquierda (O 5), 1 derecha (P 8), 4 disparo
;  (ESPACIO M 0), 6 BREAK (CAPS+ESPACIO), 7 pausa (ENTER)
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
rk2:    ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,rk5
        set 0,c
rk5:    ld a,$EF
        in a,($FE)
        rra
        jr c,rk6
        set 4,c
rk6:    rra
        rra
        jr c,rk9
        set 1,c
rk9:    ld a,$7F
        in a,($FE)
        ld b,a
        rra
        jr c,rk10
        set 4,c
rk10:   bit 2,b
        jr nz,rk11
        set 4,c
rk11:   ld a,$FE
        in a,($FE)
        rra
        jr c,rk12
        bit 0,b
        jr nz,rk12
        set 6,c
rk12:   ld a,$BF
        in a,($FE)
        rra
        jr c,rk13
        set 7,c
rk13:   ld a,c
        ld (keys),a
        ret

; ---------------------------------------------------------------------
;  Sonido: lo pedido en el fotograma (sndq)
;  1 disparo, 2 tocada, 3 derribada, 4 semilla, 5 eclosion, 6 picado
; ---------------------------------------------------------------------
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
waitn:  halt
        djnz waitn
        ret

sounds: ld a,(sndq)
        or a
        ret z
        ld b,a
        xor a
        ld (sndq),a
        ld a,b
        cp 1
        jr nz,so2
        ld bc,$0610             ; disparo: dos notas que suben
        call tone
        ld bc,$080C
        jp tone
so2:    cp 2
        jr nz,so3
        ld bc,$0C28
        jp tone
so3:    cp 3
        jr nz,so4
        ld b,40
        jp noise
so4:    cp 4
        jr nz,so5
        ld bc,$0640
        jp tone
so5:    cp 5
        jr nz,so6
        ld bc,$0A30
        call tone
        ld bc,$0A20
        jp tone
so6:    ld bc,$1018
        call tone
        ld bc,$101C
        jp tone

; ---------------------------------------------------------------------
;  Puntos: A (0-99) en binario se suma a los puntos en BCD
; ---------------------------------------------------------------------
addpts: ld c,0
ap1:    cp 10
        jr c,ap2
        sub 10
        inc c
        jr ap1
ap2:    ld b,a
        ld a,c
        rlca
        rlca
        rlca
        rlca
        or b
        ld hl,score+2
        add a,(hl)
        daa
        ld (hl),a
        dec hl
        ld a,(hl)
        adc a,0
        daa
        ld (hl),a
        dec hl
        ld a,(hl)
        adc a,0
        daa
        ld (hl),a
        ld a,1
        ld (sdirty),a
xlchk:  ld a,(xlife)            ; vida extra a los 6000
        or a
        ret nz
        ld a,(score)            ; centenas y decenas de millar: 10000 o mas
        or a
        jr nz,xl1
        ld a,(score+1)          ; millares y centenas: 6000 o mas
        cp $60
        ret c
xl1:    ld a,1
        ld (xlife),a
        ld hl,lives
        inc (hl)
        call drawlives
        ld bc,$2010
        jp tone

; ---------------------------------------------------------------------
;  Marcador
; ---------------------------------------------------------------------
drawscore: ld hl,score
        ld bc,7
        jp pbcd
drawhi: ld hl,hiscore
        ld bc,26
        jp pbcd
drawlives: ld bc,23*256
        ld e,10
dl0:    ld a,' '
        call printat
        dec e
        jr nz,dl0
        ld a,(lives)
        dec a
        ret z
        cp 9
        jr c,dl1
        ld a,8
dl1:    ld e,a
        ld bc,23*256
dl2:    ld hl,glife
        ld a,$45
        push de
        call putglyph
        pop de
        inc c
        dec e
        jr nz,dl2
        ret
drawround: ld bc,23*256+23
        ld hl,txtround
        call prints
        ld a,(round)
        jp print2
drawhud: ld bc,0
        ld hl,txtpts
        call prints
        ld bc,19
        ld hl,txtrec
        call prints
        call drawscore
        call drawhi
        call drawlives
        jp drawround

; Mensaje de 13 letras en la fila de abajo, entre las vidas y la ronda
message: push hl                 ; los numeros dejan otros colores
        ld bc,23*256+10
        ld e,13
        ld a,$45
        call fillattr
        pop hl
        ld bc,23*256+10
        jp prints

; Borra el mensaje y vuelve a poner los numeros
msgclr: ld hl,txtblank
        call message
        ; sigue en draweggs

; Los numeros de abajo (fila 23, columnas 11, 13... 21), en amarillo:
; los neggs primeros. Los eggs primeros ya son huevos. Mientras los
; huevos despegan (phase 1) no hay nada.
draweggs: ld a,(neggs)
        or a
        ret z
        ld d,0
dg1:    push de
        ld a,d
        add a,a
        add a,11
        ld c,a
        ld b,23
        ld hl,gnone
        ld a,(phase)
        or a
        jr nz,dg2
        ld hl,gegg
        ld a,(eggs)
        ld e,a
        ld a,d
        cp e                    ; acarreo: ya es un huevo
        jr c,dg2
        add a,'1'               ; el numero
        call printat
        dec c
        ld e,1
        ld a,$46
        call fillattr
        jr dg3
dg2:    ld a,$46
        call putglyph
dg3:    pop de
        inc d
        ld a,d
        ld hl,neggs
        cp (hl)
        jr c,dg1
        ret

; X del sprite de la polilla que va al primer numero libre -> B
esctx:  ld a,(eggs)
        add a,a
        add a,a
        add a,a
        add a,a
        add a,84                ; columna 11 + 2 por numero, centrada
        ld b,a
        ret

; ---------------------------------------------------------------------
;  Los puntos de la rejilla
; ---------------------------------------------------------------------
; A = punto (0-39) -> E = x, D = y de su sprite
spotxy: ld b,a
        and 7
        rrca
        rrca
        rrca
        add a,8
        ld e,a
        ld a,b
        rrca
        rrca
        rrca
        and 31
        ld d,a
        add a,a
        add a,d
        add a,a
        add a,a
        add a,a
        add a,24
        ld d,a
        ret

; El punto de la rejilla A se ve si nadie lo ocupa
dotspot: call spotxy
        ld a,e
        add a,7
        ld e,a
        ld a,d
        add a,7
        ld d,a
        jp xpix

; Ocupa (C = entidad+1) o libera (C = 0) el punto A; el punto
; dibujado se apaga o se enciende cuando cambia
setocc: ld (tsp),a
        ld hl,occ
        call tabidx
        ld b,a
        ld (hl),c
        ld a,b
        or a
        ld a,c
        jr nz,so7
        or a
        ret z
        jr so8
so7:    or a
        ret nz
so8:    ld a,(tsp)
        jp dotspot

; ---------------------------------------------------------------------
;  Colores del campo: se rehacen cada fotograma
; ---------------------------------------------------------------------
; Caja de celdas: filas B a D, columnas C a E, atributo A (filas 1-21)
fillbox: ld (fbat),a
        ld a,d
        cp 22
        jr c,fb0
        ld d,21
fb0:    ld a,b
        or a
        jr nz,fb1
        inc b
fb1:    ld a,d
        cp b
        ret c
        push bc
        push de
        ld a,e
        sub c
        inc a
        ld e,a
        ld a,(fbat)
        call fillattr
        pop de
        pop bc
        inc b
        jr fb1

; Colores de una figura de 16x16 en x = E, y = D: A arriba, C abajo
boxattr: ld (baup),a
        ld a,c
        ld (badn),a
        ld a,e
        inc a
        rrca
        rrca
        rrca
        and 31
        ld c,a                  ; primera columna
        ld a,e
        add a,14
        rrca
        rrca
        rrca
        and 31
        ld e,a                  ; ultima
        ld a,d
        ld (bay),a
        rrca
        rrca
        rrca
        and 31
        ld b,a
        ld a,(bay)
        add a,7
        rrca
        rrca
        rrca
        and 31
        ld d,a
        push bc
        push de
        ld a,(baup)
        call fillbox
        pop de
        pop bc
        ld a,(bay)
        add a,8
        rrca
        rrca
        rrca
        and 31
        ld b,a
        ld a,(bay)
        add a,15
        rrca
        rrca
        rrca
        and 31
        ld d,a
        ld a,(badn)
        jp fillbox

colors: ld hl,$5820             ; filas 1-21 en blanco
        ld de,$5821
        ld bc,21*32-1
        ld (hl),FIELDAT
        ldir
        ld a,(gframe)           ; la nave madre: luces que cambian
        and 8
        ld a,$42
        jr z,co1
        ld a,$46
co1:    ld (tmp),a
        ld b,$45                ; cupula cian
        ld c,$04                ; la otra mitad, con el otro color
        ld a,(momhit)           ; tocada: toda blanca un momento
        or a
        jr z,co1a
        dec a
        ld (momhit),a
        ld a,$47
        ld (tmp),a
        ld b,a
        ld c,0
co1a:   ld a,b
        ld (momtop),a
        ld a,c
        ld (momxor),a
        ld a,(momx)
        ld e,a
        ld d,MOMY
        ld a,(tmp)              ; luces rojas y amarillas
        ld c,a
        ld a,(momtop)
        call boxattr
        ld a,(momx)
        add a,16
        ld e,a
        ld d,MOMY
        ld a,(momxor)
        ld c,a
        ld a,(tmp)
        xor c
        ld c,a
        ld a,(momtop)
        call boxattr
        ld a,(shipon)           ; tu nave
        or a
        jr z,co2
        ld a,(px)
        ld e,a
        ld d,SHIPY
        ld a,$45
        ld c,$45
        call boxattr
co2:    ld hl,bombs             ; las bombas, en amarillo (antes que las
        ld b,NBOMB              ; polillas, que mandan en su caja)
cob1:   ld a,(hl)
        inc hl
        or a
        jr z,cob2
        push hl
        push bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,d
        call bombat             ; su celda de arriba
        ld a,d
        add a,3
        call bombat             ; y la de abajo
        pop bc
        pop hl
cob2:   inc hl
        inc hl
        djnz cob1
        ld ix,ents
        ld b,NENT
co3:    push bc
        ld a,(ix+E_ST)
        or a
        jr z,co7
        cp 3
        jr c,co5
        cp 7
        jr z,co6
        cp 10                   ; pajaro: verde y amarillo
        jr nz,co3a
        ld a,$44
        ld c,$46
        jr co4
co3a:   cp 9                    ; huevo que sube: amarillo
        jr z,co6
        ld a,(ix+E_TY)          ; polilla
        or a
        ld a,WINGW
        ld c,BODYW
        jr z,co4
        ld a,WINGS
        ld c,BODYS
co4:    ld e,(ix+E_X)
        ld d,(ix+E_Y)
        call boxattr
        jr co7
co5:    ld a,$45                ; semilla
        ld c,a
        jr co4
co6:    ld a,$46                ; explosion
        ld c,a
        jr co4
co7:    ld de,16
        add ix,de
        pop bc
        djnz co3
        ret

; Celda de la bomba (x = E, y = A) en amarillo; de la fila 22 abajo no
bombat: cp 176
        ret nc
        and $F8
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl               ; fila * 32
        ld a,e
        rrca
        rrca
        rrca
        and 31
        or l
        ld l,a
        ld a,h
        or $58
        ld h,a
        ld (hl),$46
        ret

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   xor a
        ld (score),a
        ld (score+1),a
        ld (score+2),a
        ld (xlife),a
        ld a,3
        ld (lives),a
        ld a,1
        ld (round),a
        call clsall
        call drawhud
rstart: call roundinit
        ld hl,txtready
        call message
        ld b,75
        call waitn
        call msgclr
mloop:  halt
        ld hl,gframe
        inc (hl)
        call readkeys
        ld a,(keys)
        bit 6,a
        jp nz,quit
        bit 7,a
        call nz,dopause
        call moveship
        call moveshot
        call movemom
        call birdpath
        call ents_upd
        call movebombs
        call colors
        call sounds
        ld a,(sdirty)
        or a
        jr z,ml1
        xor a
        ld (sdirty),a
        call drawscore
ml1:    ld a,(dead)
        or a
        jp nz,death
        ld a,(full)             ; todos los huevos puestos?
        or a
        jp nz,takeoff
        ld a,(quota)            ; fin de ronda?
        or a
        jr nz,ml3
        ld ix,ents
        ld b,NENT
        ld de,16
ml2:    ld a,(ix+E_ST)
        or a
        jr nz,ml3
        add ix,de
        djnz ml2
        jp rclear
ml3:    ld a,(keys)
        ld (okeys),a
        jr mloop

dopause: ld hl,txtpause
        call message
dpa1:   ld a,$BF
        in a,($FE)
        rra
        jr nc,dpa1
dpa2:   halt
        ld a,$BF
        in a,($FE)
        rra
        jr c,dpa2
dpa3:   ld a,$BF
        in a,($FE)
        rra
        jr nc,dpa3
        jp msgclr

; Borra la pantalla (fila 0 y filas 22-23 son del marcador)
clsall: ld hl,$4000
        ld de,$4001
        ld bc,6143
        ld (hl),0
        ldir
        ld hl,$5800
        ld de,$5801
        ld bc,767
        ld (hl),FIELDAT
        ldir
        ld bc,0
        ld e,7
        ld a,$45
        call fillattr
        ld bc,7
        ld e,6
        ld a,$46
        call fillattr
        ld bc,19
        ld e,7
        ld a,$45
        call fillattr
        ld bc,26
        ld e,6
        ld a,$46
        call fillattr
        ld bc,22*256
        ld e,64
        ld a,$45
        call fillattr
        ld b,180                ; el suelo: linea de puntos
        ld c,0
        ld l,b
        ld h,LTLO/256
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ld b,32
cs1:    ld (hl),$AA
        inc l
        djnz cs1
        ret

; Prepara la ronda: borra el campo, la rejilla, la nave madre y la tuya
roundinit: ld b,8               ; borra las lineas 8-179
ri1:    ld l,b
        ld h,LTLO/256
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ld c,32
ri2:    ld (hl),0
        inc l
        dec c
        jr nz,ri2
        inc b
        ld a,b
        cp 180
        jr nz,ri1
        ld hl,ents
        ld de,ents+1
        ld bc,NENT*16-1
        ld (hl),0
        ldir
        ld hl,occ
        ld de,occ+1
        ld bc,39
        ld (hl),0
        ldir
        ld hl,bombs
        ld de,bombs+1
        ld bc,NBOMB*3-1
        ld (hl),0
        ldir
        xor a                   ; la rejilla
ri3:    push af
        call dotspot
        pop af
        inc a
        cp 40
        jr nz,ri3
        xor a
        ld (shot),a
        ld (dead),a
        ld a,(round)            ; semillas: 17 + 3 por ronda, hasta 40
        ld b,a
        add a,a
        add a,b
        add a,14
        cp 41
        jr c,ri4
        ld a,40
ri4:    ld (quota),a
        ld a,(round)            ; abren en 150 - 12 por ronda, hasta 60
        ld b,a
        ld a,162
ri5:    sub 12
        cp 60
        jr c,ri6
        djnz ri5
        jr ri7
ri6:    ld a,60
ri7:    ld (hatcht),a
        ld a,(round)            ; picados cada 150 - 12 por ronda, hasta 50
        ld b,a
        ld a,162
ri8:    sub 12
        cp 50
        jr c,ri9
        djnz ri8
        jr ri10
ri9:    ld a,50
ri10:   ld (divegap),a
        ld (divet),a
        ld a,(round)            ; rojas: ninguna en la ronda 1, 1 de cada 4
        dec a                   ; en la 2 y mas despues
        jr z,ri12
        add a,a
        add a,a
        add a,a
        add a,a
        add a,48
        jr nc,ri11
        ld a,200
ri11:   cp 200
        jr c,ri12
        ld a,200
ri12:   ld (strongp),a
        ld a,(round)            ; picados a la vez
        srl a
        inc a
        cp 4
        jr c,ri13
        ld a,4
ri13:   ld (maxdive),a
        ld a,40
        ld (plantt),a
        xor a
        ld (momx),a
        inc a
        ld (momdir),a
        ld a,(momx)
        call drawmom
        ld a,112
        ld (px),a
        ld a,1
        ld (shipon),a
        call drawship
        call drawround
        xor a                   ; huevos: 4 en la ronda 1, 5 en la 2, luego 6
        ld (eggs),a
        ld (full),a
        ld a,(round)
        add a,3
        cp 7
        jr c,ri14
        ld a,6
ri14:   ld (neggs),a
        xor a
        ld (phase),a
        ld (birdgo),a
        call draweggs
        jp colors

drawship: ld a,(px)
        ld e,a
        ld d,SHIPY
        ld a,SP_SHIP
        jp drawx

; Tu nave: izquierda y derecha, 2 pixeles por fotograma
moveship: ld a,(keys)
        ld b,a
        ld a,(px)
        bit 0,b
        jr z,mv1
        sub 2
        jr nc,mv1
        xor a
mv1:    bit 1,b
        jr z,mv2
        add a,2
        cp 233
        jr c,mv2
        ld a,232
mv2:    ld hl,px
        cp (hl)
        jr z,mv3
        push af
        call drawship
        pop af
        ld (px),a
        call drawship
mv3:    ld a,(shot)             ; disparo: uno a la vez
        or a
        ret nz
        ld a,(keys)
        bit 4,a
        ret z
        ld a,(px)
        add a,7
        ld (shotx),a
        ld a,SHIPY-8
        ld (shoty),a
        ld a,1
        ld (shot),a
        ld (sndq),a
        jp drawshot
drawshot: ld a,(shotx)
        ld e,a
        ld a,(shoty)
        ld d,a
        ld b,6
        jp xline

moveshot: ld a,(shot)
        or a
        ret z
        call drawshot
        ld a,(shoty)
        sub 6
        jr c,mst1
        cp 20                   ; a la altura del casco de la nave madre?
        jr nc,mst2
        ld b,a
        ld a,(phase)            ; (no esta mientras despegan los huevos)
        or a
        jr nz,mst0
        ld a,(momx)
        ld c,a
        ld a,(shotx)
        sub c
        cp 32
        jr nc,mst0
        xor a                   ; le da: es indestructible, pero 10 puntos
        ld (shot),a
        ld a,8                  ; y se pone blanca un momento
        ld (momhit),a
        ld a,2
        ld (sndq),a
        ld a,10
        jp addpts
mst0:   ld a,b
        cp 16
        jr c,mst1
mst2:   ld (shoty),a
        jp drawshot
mst1:   xor a
        ld (shot),a
        ret

; La nave madre: va y viene y siembra en los puntos libres
movemom: ld a,(phase)            ; despegando: no hay nave madre
        or a
        ret nz
        ld a,(momx)
        call drawmom
        ld a,(round)
        cp 4
        ld b,1
        jr c,mm0
        inc b
mm0:    ld a,(momdir)
        or a
        ld a,(momx)
        jr z,mm2
        add a,b                 ; a la derecha
        cp 216
        jr c,mm3
        ld a,216
        push af
        xor a
        ld (momdir),a
        pop af
        jr mm3
mm2:    sub b                   ; a la izquierda
        jr nc,mm2a
        xor a
mm2a:   or a
        jr nz,mm3
        push af
        ld a,1
        ld (momdir),a
        pop af
mm3:    ld (momx),a
        ld a,(gframe)           ; luces y llamas: cambian cada 4 fotogramas
        rrca
        rrca
        and 1
        ld (momfr),a
        ld a,(momx)
        call drawmom
        ld a,(plantt)
        or a
        jr z,mm4
        dec a
        ld (plantt),a
        ret
mm4:    ld a,(quota)
        or a
        ret z
        ld a,(momx)             ; encima de una columna? (la ultima,
        cp 214                  ; al llegar a la derecha del todo)
        ld b,7
        jr nc,mm4a
        and 31
        cp 2
        ret nc
        ld a,(momx)
        rrca
        rrca
        rrca
        rrca
        rrca
        and 7
        ld b,a
mm4a:   ld a,b                  ; solo siembra en la fila de arriba
        ld (tsp2),a
        ld hl,occ
        call tabidx
        or a
        ret nz                  ; ese punto esta ocupado
        call freeent            ; IX = entidad libre
        ret nc
        ld a,(tsp2)
        ld (ix+E_SP),a
        call spotxy
        ld (ix+E_X),e
        ld (ix+E_Y),MOMY+8
        ld (ix+E_VY),d          ; donde se para
        ld (ix+E_ST),1
        ld (ix+E_DR),0
        ld a,(entno)
        ld c,a
        ld a,(tsp2)
        call setocc
        ld hl,quota
        dec (hl)
        call rnd
        and 31
        add a,8
        ld (plantt),a
        ld a,4
        ld (sndq),a
        ret

; IX = una entidad libre (CY) y entno = su numero + 1
freeent: ld ix,ents
        ld b,NENT
        ld c,1
fe1:    ld a,(ix+E_ST)
        or a
        jr z,fe2
        ld de,16
        add ix,de
        inc c
        djnz fe1
        or a
        ret
fe2:    ld a,c
        ld (entno),a
        scf
        ret

; ---------------------------------------------------------------------
;  Semillas y polillas
; ---------------------------------------------------------------------
ents_upd: ld a,(divet)          ; toca un picado?
        or a
        jr z,eu0
        dec a
        ld (divet),a
eu0:    ld ix,ents              ; cuenta las que van en picado
        ld b,NENT
        ld c,0
        ld de,16
eu0a:   ld a,(ix+E_ST)
        cp 5
        jr nz,eu0b
        inc c
eu0b:   add ix,de
        djnz eu0a
        ld a,c
        ld (ndive),a
        ld ix,ents
        ld b,NENT
        ld c,1
eu1:    push bc
        ld a,c
        ld (entno),a
        ld a,(ix+E_ST)
        or a
        jr z,eu2
        call entupd
        call entdraw
eu2:    ld de,16
        add ix,de
        pop bc
        inc c
        djnz eu1
        ret

entupd: ld a,(ix+E_ST)
        cp 7
        jp z,st_expl
        call shotchk            ; el disparo le ha dado?
        ret c
        ld a,(ix+E_ST)
        cp 1
        jr z,st_fall
        cp 2
        jr z,st_seed
        cp 3
        jp z,st_sit
        cp 4
        jp z,st_hop
        cp 5
        jp z,st_dive
        cp 8
        jp z,st_esc
        cp 9
        jp z,st_rise
        cp 10
        jp z,st_bird
        jp st_ret

st_fall: ld a,(ix+E_Y)          ; semilla cayendo
        add a,2
        cp (ix+E_VY)
        jr c,sf1
        ld a,(ix+E_VY)
        ld (ix+E_ST),2
        push af
        call rnd
        and 31
        ld hl,hatcht
        add a,(hl)
        ld (ix+E_T),a
        pop af
sf1:    ld (ix+E_Y),a
        ret

st_seed: dec (ix+E_T)           ; semilla: espera y se abre
        ret nz
        ld (ix+E_ST),3
        call rnd
        ld hl,strongp
        cp (hl)
        ld a,1
        jr c,ss1
        xor a
ss1:    ld (ix+E_TY),a
        call rnd
        ld (ix+E_PH),a
        and 127
        add a,40
        ld (ix+E_T),a
        ld a,5
        ld (sndq),a
        ret

st_sit: call bombsit            ; posada: bombas, picado y saltos
        ld a,(divet)
        or a
        jr nz,si1
        call trydive
        ret c
si1:    dec (ix+E_T)
        ret nz
        call rnd                ; salta a un punto vecino libre
        and 7
        ld hl,hopdx
        call tabidx
        ld (tdx),a
        ld a,l
        add a,8
        ld l,a
        jr nc,si1a
        inc h
si1a:   ld a,(hl)
        ld (tdy),a
        ld a,(ix+E_SP)
        and 7
        ld hl,tdx
        add a,(hl)
        cp 8
        jr nc,si3               ; fuera de la rejilla
        ld c,a
        ld a,(ix+E_SP)
        rrca
        rrca
        rrca
        and 7
        ld hl,tdy
        add a,(hl)
        cp 5
        jr z,sesc               ; baja de la ultima fila: va a por un numero
        jr nc,si3
        add a,a
        add a,a
        add a,a
        add a,c
        ld (tsp2),a
        ld hl,occ
        call tabidx
        or a
        jr nz,si3
        ld a,(entno)            ; reserva el nuevo y deja el viejo
        ld c,a
        ld a,(tsp2)
        call setocc
        ld c,0
        ld a,(ix+E_SP)
        call setocc
        ld a,(tsp2)
        ld (ix+E_SP),a
        ld a,(tdx)              ; 8 pasos de 4 y 3 pixeles
        add a,a
        add a,a
        ld (ix+E_VX),a
        ld a,(tdy)
        ld b,a
        add a,a
        add a,b
        ld (ix+E_VY),a
        ld (ix+E_N),8
        ld (ix+E_ST),4
si3:    call rnd
        and 127
        add a,50
        ld (ix+E_T),a
        ret
sesc:   ld c,0                  ; deja su punto y baja hacia el suelo
        ld a,(ix+E_SP)
        call setocc
        ld (ix+E_SP),255        ; ya no tiene punto
        ld (ix+E_ST),8
        ret

; Bajando hacia los numeros: va al primer numero libre (por encima de
; tu nave, que muere si la toca) y, si llega, lo convierte en un huevo
st_esc: call esctx
        ld a,(ix+E_X)           ; de 2 en 2 hacia su x; a 1 o 2 se pone
        sub b                   ; justo encima (si no, con una x impar
        jr z,se2                ; se pasaria de un lado a otro sin parar)
        jr c,se1
        cp 3
        jr c,se0
        ld a,(ix+E_X)
        sub 2
        jr se1a
se1:    cp -2
        jr nc,se0
        ld a,(ix+E_X)
        add a,2
        jr se1a
se0:    ld a,b
se1a:   ld (ix+E_X),a
se2:    ld a,(ix+E_Y)
        cp 164
        jr nc,se3
        inc a
        ld (ix+E_Y),a
        jr se4
se3:    ld a,(ix+E_X)           ; abajo del todo y en su numero?
        cp b
        jr z,se5
se4:    ld a,(shipon)           ; choca con tu nave?
        or a
        ret z
        ld a,(ix+E_Y)
        cp SHIPY-14
        ret c
        ld a,(px)
        sub (ix+E_X)
        jr nc,se4a
        neg
se4a:   cp 12
        ret nc
        ld a,1
        ld (dead),a
        jp explode
se5:    ld (ix+E_ST),0
        ld hl,eggs
        inc (hl)
        call draweggs
        ld a,5
        ld (sndq),a
        ld a,(eggs)
        ld hl,neggs
        cp (hl)
        ret c
        ld a,1                  ; todos los huevos: despegan
        ld (full),a
        ret

; Huevo que despega: sube con los demas y arriba se abre: sale un
; pajaro mutante. El primero que se abre pone en marcha la fila.
st_rise: ld a,(ix+E_Y)
        sub 2
        ld (ix+E_Y),a
        cp 40
        ret nc
        ld (ix+E_ST),10
        ld (ix+E_B),0
        ld a,6
        ld (sndq),a
        ld a,(birdgo)
        or a
        ret nz
        inc a
        ld (birdgo),a
        jp pathinit

; Pajaro mutante (E_TX = su puesto en la fila): va por el mismo camino
; que el primero, 8 fotogramas por detras del de delante. Cada vez que
; sale por abajo vuelve a entrar por arriba; a la tercera se va.
st_bird: ld a,(pathh)
        ld b,a
        ld a,(ix+E_TX)
        add a,a
        add a,a
        add a,a
        neg
        add a,b
        and 63
        ld e,a
        ld d,0
        ld hl,pathy
        add hl,de
        ld a,(hl)
        cp (ix+E_Y)
        jr nc,sb1
        inc (ix+E_B)            ; ha dado la vuelta
        ld a,(ix+E_B)
        cp 3
        jr c,sb0
        ld (ix+E_ST),0          ; se va
        ret
sb0:    ld a,(hl)
sb1:    ld (ix+E_Y),a
        ld hl,pathx
        add hl,de
        ld a,(hl)
        ld (ix+E_X),a
        ld a,(ix+E_Y)           ; dispara de vez en cuando
        cp 130
        jr nc,sb2
        call rnd
        and 15
        call z,dropbomb
sb2:    jp se4                  ; choca con tu nave?

; La cabeza de la fila: baja deprisa persiguiendo tu nave y, al
; salir por abajo, vuelve a entrar por arriba. Guarda su camino.
birdpath: ld a,(birdgo)
        or a
        ret z
        ld a,(by)
        add a,3                 ; 3 pixeles por fotograma hacia abajo
        cp 172
        jr c,bp1
        ld a,8
bp1:    ld (by),a
        ld a,(px)
        ld b,a
        ld a,(bx)
        sub b                   ; A = bx - px
        jr z,bp4
        jr c,bp2
        cp 3                    ; a la derecha de tu nave: 2 hacia ti
        jr c,bp3
        ld a,(bx)
        sub 2
        jr bp5
bp2:    cp -2                   ; a la izquierda
        jr nc,bp3
        ld a,(bx)
        add a,2
        jr bp5
bp3:    ld a,b                  ; ya esta encima
        jr bp5
bp4:    ld a,(bx)
bp5:    ld (bx),a
        ld a,(pathh)
        inc a
        and 63
        ld (pathh),a
        ld e,a
        ld d,0
        ld hl,pathx
        add hl,de
        ld a,(bx)
        ld (hl),a
        ld hl,pathy
        add hl,de
        ld a,(by)
        ld (hl),a
        ret

; El camino empieza en la fila de huevos: el pajaro k (8k fotogramas
; por detras) sale justo de su huevo y va hacia el sitio del de delante
pathinit: ld b,0
pi1:    ld a,b
        neg
        and 63
        ld e,a
        ld d,0
        ld hl,pathx
        add hl,de
        ld a,b
        add a,a
        add a,84
        ld (hl),a
        ld hl,pathy
        add hl,de
        ld (hl),38
        inc b
        ld a,b
        cp 64
        jr nz,pi1
        xor a
        ld (pathh),a
        ld a,84
        ld (bx),a
        ld a,38
        ld (by),a
        ret

st_hop: ld a,(ix+E_X)
        add a,(ix+E_VX)
        ld (ix+E_X),a
        ld a,(ix+E_Y)
        add a,(ix+E_VY)
        ld (ix+E_Y),a
        dec (ix+E_N)
        ret nz
        ld (ix+E_ST),3
        ret

; Empieza un picado si no hay demasiados a la vez
trydive: ld a,(ndive)
        ld hl,maxdive
        cp (hl)
        jr c,td0
        or a                    ; ya hay bastantes: sigue posada
        ret
td0:    call rnd
        and 3
        jr z,td1
        or a                    ; no siempre la primera que mira
        ret
td1:    ld hl,ndive
        inc (hl)
        ld a,(divegap)
        ld (divet),a
        ld (ix+E_ST),5
        ld (ix+E_N),0
        ld (ix+E_B),0
        ld (ix+E_VY),1
        ld a,6
        ld (sndq),a
        scf
        ret

st_dive: inc (ix+E_N)           ; picado: acelera y busca tu nave
        ld a,(ix+E_N)
        and 15
        jr nz,sd1
        ld a,(ix+E_VY)
        cp 3
        jr nc,sd1
        inc (ix+E_VY)
sd1:    ld a,(px)
        ld b,a
        ld a,(ix+E_X)
        cp b
        jr z,sd3
        jr c,sd2
        dec a
        jr sd3
sd2:    inc a
        cp 233
        jr c,sd3
        ld a,232
sd3:    ld (ix+E_X),a
        ld a,(ix+E_Y)
        add a,(ix+E_VY)
        ld (ix+E_Y),a
        cp 164
        jr nc,sd5               ; se va por abajo
        call bombdive
        ld a,(shipon)           ; choca con tu nave?
        or a
        ret z
        ld a,(ix+E_Y)
        cp SHIPY-14
        ret c
        ld a,(px)
        sub (ix+E_X)
        jr nc,sd4
        neg
sd4:    cp 12
        ret nc
        ld a,1
        ld (dead),a
        jp explode
sd5:    ld a,(ix+E_SP)          ; se cuela por abajo: deja su punto y
        cp 40                   ; va a por un numero (sin punto, se va)
        jr c,sd6
        ld (ix+E_ST),0
        ret
sd6:    ld c,0
        call setocc
        ld (ix+E_SP),255
        ld (ix+E_ST),8
        ld (ix+E_Y),164
        ret

st_ret: ld a,(ix+E_SP)          ; bajando a su punto
        call spotxy
        ld a,(ix+E_Y)
        add a,2
        cp d
        jr c,sr1
        ld (ix+E_ST),3
        ld a,d
sr1:    ld (ix+E_Y),a
        ret

st_expl: dec (ix+E_T)
        ret nz
        ld (ix+E_ST),0
        ld c,0
        ld a,(ix+E_SP)
        cp 40                   ; 255: bajaba sin punto
        ret nc
        jp setocc

explode: ld (ix+E_ST),7
        ld (ix+E_T),16
        ld a,3
        ld (sndq),a
        ret

; El disparo le ha dado? (CY si si)
shotchk: ld a,(shot)
        or a
        ret z
        ld a,(ix+E_ST)
        cp 3
        ld c,3                  ; semilla: caja de 3 a 12
        ld b,10
        jr c,sc1
        ld c,1                  ; polilla: caja de 1 a 14
        ld b,14
sc1:    ld a,(shotx)
        sub (ix+E_X)
        sub c
        cp b
        ret nc
        ld a,(ix+E_Y)           ; y: el disparo (6 de alto) toca la caja
        add a,c
        ld d,a
        ld a,(shoty)
        add a,5
        sub d
        jr c,sc0
        ld e,a
        ld a,b
        add a,5
        ld d,a
        ld a,e
        cp d
        jr c,sc2
sc0:    or a
        ret
sc2:    call drawshot           ; tocada
        xor a
        ld (shot),a
        ld a,(ix+E_ST)
        cp 3
        jr nc,sc3
        ld a,60                 ; semilla
        call addpts
        call explode
        scf
        ret
sc3:    ld a,(ix+E_ST)          ; pajaro mutante: 80
        cp 10
        ld a,80
        jr z,sc5
        ld a,(ix+E_TY)
        or a
        jr z,sc4
        ld (ix+E_TY),0          ; roja: se vuelve blanca
        ld a,13
        call addpts
        ld a,2
        ld (sndq),a
        scf
        ret
sc4:    ld a,(ix+E_ST)
        cp 5
        ld a,32
        jr nz,sc5
        ld a,(ix+E_Y)           ; en picado: 90 arriba ... 50 abajo
        srl a
        srl a
        ld b,a
        ld a,(ix+E_Y)
        rrca
        rrca
        rrca
        rrca
        rrca
        and 7
        neg
        add a,b                 ; y/4 - y/32
        neg
        add a,90
sc5:    call addpts
        call explode
        scf
        ret

; Bombas: posada, a menudo si estas cerca por debajo y alguna vez
; aunque estes lejos
bombsit: ld a,(px)
        sub (ix+E_X)
        jr nc,bs1
        neg
bs1:    cp 40
        jr c,bs1a
        call rnd                ; lejos: 1 de cada 256
        or a
        ret nz
        jr dropbomb
bs1a:   ld a,(round)            ; rondas 1 y 2: la mitad de bombas
        cp 3
        ld b,15
        jr nc,bs2
        ld b,31
bs2:    call rnd
        and b
        ret nz
        jr dropbomb
bombdive: ld a,(ix+E_B)          ; en picado: hasta 4 bombas
        cp 4
        ret nc
        ld a,(ix+E_Y)
        cp 140
        ret nc
        call rnd
        and 7
        ret nz
        inc (ix+E_B)
dropbomb: ld hl,bombs
        ld b,NBOMB
db1:    ld a,(hl)
        or a
        jr z,db2
        inc hl
        inc hl
        inc hl
        djnz db1
        ret
db2:    ld (hl),1
        inc hl
        ld a,(ix+E_X)
        add a,7
        and $FE
        ld (hl),a
        inc hl
        ld a,(ix+E_Y)
        add a,16
        ld (hl),a
        ld e,(ix+E_X)
        ld a,e
        add a,7
        and $FE
        ld e,a
        ld d,(hl)
        jp xbomb

movebombs: ld hl,bombs
        ld b,NBOMB
mb1:    push bc
        push hl
        ld a,(hl)
        or a
        jr z,mb4
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        push hl
        push de
        call xbomb              ; borra
        pop de
        pop hl
        ld a,d
        add a,3
        ld (hl),a
        cp 176
        jr nc,mb3
        ld d,a
        push de
        call xbomb
        pop de
        ld a,(shipon)           ; da a tu nave?
        or a
        jr z,mb4
        ld a,d
        cp SHIPY-3
        jr c,mb4
        ld a,(px)
        add a,1
        ld b,a
        ld a,e
        sub b
        cp 14
        jr nc,mb4
        ld a,1
        ld (dead),a
        jr mb4
mb3:    pop hl
        push hl
        ld (hl),0
mb4:    pop hl
        inc hl
        inc hl
        inc hl
        pop bc
        djnz mb1
        ret

; Dibuja la entidad si ha cambiado (sprite, x o y)
entdraw: call entspr
        ld b,a
        ld a,(ix+E_DR)
        or a
        jr z,ed2
        ld a,b
        cp (ix+E_DS)
        jr nz,ed1
        ld a,(ix+E_X)
        cp (ix+E_DX)
        jr nz,ed1
        ld a,(ix+E_Y)
        cp (ix+E_DY)
        ret z
ed1:    push bc
        ld a,(ix+E_DS)
        ld e,(ix+E_DX)
        ld d,(ix+E_DY)
        call drawx
        pop bc
        ld (ix+E_DR),0
ed2:    ld a,b
        cp 255
        ret z
        ld (ix+E_DS),a
        ld e,(ix+E_X)
        ld (ix+E_DX),e
        ld d,(ix+E_Y)
        ld (ix+E_DY),d
        call drawx
        ld (ix+E_DR),1
        ret

; A = sprite que toca (255 ninguno)
entspr: ld a,(ix+E_ST)
        or a
        jr nz,es1
        dec a
        ret
es1:    cp 3
        jr nc,es3
        cp 2                    ; semilla: parpadea antes de abrirse
        jr nz,es2
        ld a,(ix+E_T)
        cp 40
        jr nc,es2
        ld a,(gframe)
        and 4
        ld a,255
        ret nz
es2:    ld a,SP_SEED
        ret
es3:    cp 10                   ; pajaro: aleteo rapido
        jr nz,es3a
        ld a,(gframe)
        rrca
        rrca
        and 1
        add a,SP_BA
        ret
es3a:   cp 9                    ; huevo que sube
        jr z,es2
        cp 7
        jr nz,es4
        ld a,(ix+E_T)
        and 4
        ld a,SP_EA
        ret z
        inc a
        ret
es4:    ld b,a
        ld a,(gframe)
        add a,(ix+E_PH)
        ld c,a
        ld a,b
        cp 3
        ld a,c
        jr nz,es5
        rrca                    ; posada: aleteo lento
es5:    rrca
        rrca
        rrca
        and 1
        ld c,a
        ld a,(ix+E_TY)
        add a,a
        add a,c
        ret

; ---------------------------------------------------------------------
;  Muerte, fin de ronda y fin de partida
; ---------------------------------------------------------------------
death:  call drawship           ; tu nave estalla
        xor a
        ld (shipon),a
        ld b,24
de1:    push bc
        ld a,b
        and 4
        ld a,SP_EA
        jr z,de2
        inc a
de2:    ld (tmp),a
        ld a,(px)
        ld e,a
        ld d,SHIPY
        ld a,(tmp)
        call drawx
        ld b,6
        call noise
        halt
        ld a,(px)
        ld e,a
        ld d,SHIPY
        ld a,(tmp)
        call drawx
        pop bc
        djnz de1
        ld a,(shot)             ; quita el disparo y las bombas
        or a
        call nz,drawshot
        xor a
        ld (shot),a
        ld hl,bombs
        ld b,NBOMB
de3:    ld a,(hl)
        or a
        jr z,de4
        ld (hl),0
        push hl
        push bc
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        call xbomb
        pop bc
        pop hl
de4:    inc hl
        inc hl
        inc hl
        djnz de3
        ld ix,ents              ; las que estaban en picado vuelven
        ld b,NENT
de5:    ld a,(ix+E_ST)
        cp 5
        jr nz,de6
        ld a,(ix+E_SP)          ; sin punto: desaparece
        cp 40
        jr c,de5a
        ld (ix+E_ST),0
        push bc
        call entdraw
        pop bc
        jr de6
de5a:   ld (ix+E_ST),6
        push bc
        ld a,(ix+E_SP)
        call spotxy
        pop bc
        ld (ix+E_X),e
        ld (ix+E_Y),MOMY+8
de6:    ld de,16
        add ix,de
        djnz de5
        ld hl,lives
        dec (hl)
        call drawlives
        ld a,(lives)
        or a
        jp z,gover
        ld b,50
        call waitn
        ld a,(phase)            ; con los pajaros: a la siguiente pantalla
        or a
        jp nz,nextrnd
        xor a
        ld (dead),a
        ld a,112
        ld (px),a
        ld a,1
        ld (shipon),a
        call drawship
        jp mloop

; Fin de pantalla: si no habia huevos despegando, bonus por cada numero
; defendido; luego la siguiente pantalla (tambien tras los pajaros, o si
; te matan mientras estan)
rclear: ld a,(phase)
        or a
        call z,bonus
nextrnd: ld a,(round)
        cp 99
        jr nc,rc1
        inc a
        ld (round),a
rc1:    jp rstart

; Bonus: 1000 por cada numero que no es un huevo. Se cuentan uno a uno:
; el huevo suena grave; el numero defendido cambia de color con una nota
; cada vez mas aguda, suma 1000 y se queda parpadeando
bonus:  ld bc,8*256+7
        ld e,17
        ld a,$46
        ld hl,txtsup
        call fprint
        ld bc,$1820
        call tone
        ld bc,$1818
        call tone
        ld bc,$2010
        call tone
        ld b,25
        call waitn
        ld bc,11*256+7
        ld e,18
        ld a,$45
        ld hl,txtdef
        call fprint
        ld bc,14*256+10
        ld e,11
        ld a,$47
        ld hl,txtbon
        call fprint
        ld b,25
        call waitn
        xor a
        ld (bcnt),a
        ld (bk),a
bn1:    ld a,(bk)
        ld hl,eggs
        cp (hl)
        jr nc,bn3
        ld bc,$0860             ; un huevo: golpe grave
        call tone
        ld b,12
        call waitn
        jr bn5
bn3:    ld b,16                 ; defendido: colores y nota
bn4:    push bc
        ld a,b
        and 7
        jr nz,bn4a
        ld a,7
bn4a:   or $40
        ld (tmp),a
        call bkcell
        ld a,(tmp)
        ld e,1
        call fillattr
        ld a,(bk)
        add a,a
        add a,a
        ld c,a
        ld a,$28
        sub c
        ld c,a
        ld b,6
        call tone
        halt
        pop bc
        djnz bn4
        call bkcell
        ld e,1
        ld a,$C6                ; se queda parpadeando
        call fillattr
        call addk
        ld hl,bcnt
        inc (hl)
        ld bc,14*256+17         ; el bonus, de 1000 en 1000
        ld a,(bcnt)
        add a,'0'
        call printat
        ld hl,txt000
        call prints
        call drawscore
        ld b,8
        call waitn
bn5:    ld hl,bk
        inc (hl)
        ld a,(hl)
        ld hl,neggs
        cp (hl)
        jr c,bn1
        ld b,100
        jp waitn

; Celda del numero bk -> B, C
bkcell: ld a,(bk)
        add a,a
        add a,11
        ld c,a
        ld b,23
        ret

; Texto HL en B, C con el atributo A en sus E celdas
fprint: push hl
        push bc
        call fillattr
        pop bc
        pop hl
        jp prints

; Suma 1000 a los puntos
addk:   ld hl,score+1
        ld a,(hl)
        add a,$10
        daa
        ld (hl),a
        dec hl
        ld a,(hl)
        adc a,0
        daa
        ld (hl),a
        jp xlchk

; Todos los huevos puestos: desaparecen las polillas, las semillas, la
; rejilla y la nave madre; los huevos suben desde los numeros y de cada
; uno sale una polilla que se lanza en picado contra tu nave. Cuando no
; queda ninguna, la ronda empieza de nuevo (rclear con phase = 1).
takeoff: xor a
        ld (birdgo),a
        ld (full),a
        ld (quota),a            ; la nave madre ya no siembra
        ld a,(shot)             ; quita el disparo
        or a
        call nz,drawshot
        xor a
        ld (shot),a
        call clrbombs
        ld ix,ents              ; quita polillas y semillas
        ld b,NENT
to1:    push bc
        ld a,(ix+E_ST)
        or a
        jr z,to2
        ld (ix+E_ST),0
        call entdraw
to2:    ld de,16
        add ix,de
        pop bc
        djnz to1
        ld a,(momx)             ; y la nave madre
        call drawmom
        ld b,24                 ; y los puntos de la rejilla (lineas 24-135)
to3:    ld l,b
        ld h,LTLO/256
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ld c,32
to4:    ld (hl),0
        inc l
        dec c
        jr nz,to4
        inc b
        ld a,b
        cp 136
        jr nz,to3
        ld hl,occ
        ld de,occ+1
        ld bc,39
        ld (hl),0
        ldir
        ld b,6                  ; los huevos parpadean
to5:    push bc
        ld a,$C6
        call eggattr
        ld bc,$1020
        call tone
        ld b,6
        call waitn
        ld a,$46
        call eggattr
        ld b,6
        call waitn
        pop bc
        djnz to5
        ld a,1                  ; despegan: los numeros se quedan vacios
        ld (phase),a
        call draweggs
        ld a,(neggs)            ; un huevo por numero, subiendo
        ld d,0
to6:    push af
        push de
        call freeent
        pop de
        push de
        jr nc,to7
        ld (ix+E_ST),9
        ld (ix+E_TY),0
        ld (ix+E_DR),0
        ld (ix+E_SP),255
        ld a,d
        add a,a
        add a,a
        add a,a
        add a,a
        add a,84
        ld (ix+E_X),a
        ld (ix+E_Y),160
        ld (ix+E_TX),d          ; su puesto en la fila
        call rnd
        ld (ix+E_PH),a
to7:    pop de
        pop af
        inc d
        dec a
        jr nz,to6
        jp mloop

; Color A en las celdas de los numeros
eggattr: ld b,23
        ld c,11
        ld hl,neggs
        ld e,(hl)
ea1:    push de
        push af
        ld e,1
        call fillattr
        pop af
        pop de
        inc c
        inc c
        dec e
        jr nz,ea1
        ret

; Quita las bombas que haya
clrbombs: ld hl,bombs
        ld b,NBOMB
cb1:    ld a,(hl)
        or a
        jr z,cb2
        ld (hl),0
        push hl
        push bc
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        call xbomb
        pop bc
        pop hl
cb2:    inc hl
        inc hl
        inc hl
        djnz cb1
        ret

gover:  ld hl,txtgover
        call message
        jr endgame
quit:   ld a,$7F                ; espera a que se suelte ESPACIO
        in a,($FE)
        rra
        jr nc,quit
endgame: ld hl,score            ; record?
        ld de,hiscore
        ld b,3
eg1:    ld a,(de)
        cp (hl)
        jr c,eg2
        jr nz,eg3
        inc hl
        inc de
        djnz eg1
        jr eg3
eg2:    ld hl,score
        ld de,hiscore
        ld bc,3
        ldir
        call drawhi
        ld b,50
        call waitn
        ld bc,1
        ret
eg3:    ld b,50
        call waitn
        ld bc,0
        ret

; ---------------------------------------------------------------------
;  Figuras de la presentacion: sprite, x, y, color arriba y abajo
; ---------------------------------------------------------------------
titleart: ld a,(tsel)
        or a
        ld hl,figins
        jr z,ta1
        ld hl,figtit
ta1:    ld a,(hl)
        cp 255
        ret z
        ld (tmp),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        ld (baup),a
        inc hl
        ld c,(hl)
        inc hl
        push hl
        push de
        push bc
        ld a,(tmp)
        call drawx
        pop bc
        pop de
        ld a,(baup)
        call boxattr
        pop hl
        jr ta1

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
; Saltos: a un lado o hacia abajo, nunca hacia arriba
hopdx:  db -1,1,-1,0,1,-1,0,1
hopdy:  db 0,0,1,1,1,1,1,1
glife:  db $00,$18,$18,$3C,$5A,$FF,$DB,$00
gegg:   db $3C,$7E,$DB,$FF,$FF,$DB,$7E,$3C
gnone:  db 0,0,0,0,0,0,0,0

figtit: db SP_ML,112,104,$45,$42, SP_MR,128,104,$45,$42
        db SP_WA,40,104,WINGW,BODYW, SP_SA,200,104,WINGS,BODYS
        db SP_SEED,80,104,$45,$45, SP_SEED,160,104,$45,$45
        db 255
figins: db SP_SEED,8,32,$45,$45
        db SP_WA,8,56,WINGW,BODYW
        db SP_SA,8,80,WINGS,BODYS
        db SP_ML,0,104,$45,$42, SP_MR,16,104,$45,$42
        db 255

txtpts:   db "PUNTOS",0
txtrec:   db "RECORD",0
txtround: db "RONDA ",0
txtblank: db "             ",0
txtready: db "  PREPARADO! ",0
txtpause: db "    PAUSA    ",0
txtsup:   db "PANTALLA SUPERADA",0
txtdef:   db "PUESTOS DEFENDIDOS",0
txtbon:   db "BONUS     0",0
txt000:   db "000",0
txtgover: db "     FIN     ",0

; Sprites de 16x16 (2 bytes por fila; generados de un dibujo en texto)
sprites:
spr_wa:
        db $00,$00,$60,$06,$F0,$0F,$FA,$5F,$FD,$BF,$7E,$7E,$3E,$7C,$1D,$B8
        db $03,$C0,$07,$E0,$0B,$D0,$07,$E0,$0B,$D0,$07,$E0,$13,$C8,$01,$80
spr_wb:
        db $00,$00,$00,$00,$00,$00,$02,$40,$61,$86,$F3,$CF,$FF,$FF,$7E,$7E
        db $07,$E0,$0B,$D0,$07,$E0,$0B,$D0,$07,$E0,$07,$E0,$09,$90,$01,$80
spr_sa:
        db $80,$01,$C0,$03,$62,$46,$71,$8E,$7D,$BE,$3F,$FC,$1F,$F8,$0E,$70
        db $17,$E8,$27,$E4,$4F,$F2,$0D,$B0,$17,$E8,$26,$64,$42,$42,$00,$00
spr_sb:
        db $00,$00,$00,$00,$82,$41,$C1,$83,$71,$8E,$7E,$7E,$3F,$FC,$0E,$70
        db $17,$E8,$17,$E8,$2F,$F4,$4D,$B2,$17,$E8,$26,$64,$22,$44,$00,$00
spr_seed:
        db $00,$00,$00,$00,$00,$00,$00,$00,$01,$00,$03,$80,$06,$C0,$0C,$60
        db $06,$C0,$03,$80,$01,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
spr_ea:
        db $00,$00,$00,$00,$08,$20,$44,$44,$22,$88,$11,$10,$04,$40,$30,$18
        db $04,$40,$11,$10,$22,$88,$44,$44,$08,$20,$00,$00,$00,$00,$00,$00
spr_eb:
        db $00,$00,$41,$04,$21,$08,$00,$00,$08,$20,$41,$04,$00,$80,$E1,$0E
        db $00,$80,$41,$04,$08,$20,$00,$00,$21,$08,$41,$04,$00,$00,$00,$00
spr_ship:
        db $01,$80,$01,$80,$03,$C0,$02,$40,$13,$C8,$17,$E8,$36,$6C,$7F,$FE
        db $DF,$FB,$8C,$31,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
; Nave madre: cupula con ventana y antena, banda de luces, casco y cuatro
; toberas; dos dibujos (luces y llamas cambian) de 32 x 16 en dos mitades
spr_ml:
        db $00,$01,$00,$01,$00,$07,$00,$1F,$00,$73,$00,$F3,$07,$FF,$3F,$FF
        db $E7,$39,$FF,$FF,$7F,$FF,$1F,$FF,$06,$18,$04,$10,$00,$00,$00,$00
spr_mr:
        db $80,$00,$80,$00,$E0,$00,$F8,$00,$CE,$00,$CF,$00,$FF,$E0,$FF,$FC
        db $9C,$E7,$FF,$FF,$FF,$FE,$FF,$F8,$18,$60,$08,$20,$00,$00,$00,$00
; Pajaro mutante: alas arriba / alas abajo
spr_ba:
        db $C0,$03,$60,$06,$31,$8C,$1B,$D8,$0F,$F0,$06,$60,$0F,$F0,$1F,$F8
        db $07,$E0,$03,$C0,$05,$A0,$09,$90,$10,$08,$00,$00,$00,$00,$00,$00
spr_bb:
        db $00,$00,$01,$80,$03,$C0,$06,$60,$0F,$F0,$1F,$F8,$3F,$FC,$67,$E6
        db $C3,$C3,$85,$A1,$09,$90,$10,$08,$00,$00,$00,$00,$00,$00,$00,$00
spr_mlb:
        db $00,$01,$00,$01,$00,$07,$00,$1F,$00,$73,$00,$F3,$07,$FF,$3F,$FF
        db $CE,$73,$FF,$FF,$7F,$FF,$1F,$FF,$06,$18,$06,$18,$04,$10,$00,$00
spr_mrb:
        db $80,$00,$80,$00,$E0,$00,$F8,$00,$CE,$00,$CF,$00,$FF,$E0,$FF,$FC
        db $CE,$73,$FF,$FF,$FF,$FE,$FF,$F8,$18,$60,$18,$60,$08,$20,$00,$00

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:  dw 1
keys:   db 0
okeys:  db 0
gframe: db 0
tmp:    db 0
tsp:    db 0
tsp2:   db 0
tdx:    db 0
tdy:    db 0
entno:  db 0
fbat:   db 0
baup:   db 0
badn:   db 0
bay:    db 0
sndq:   db 0
sdirty: db 0
xlife:  db 0
eggs:   db 0           ; huevos puestos en la ronda
neggs:  db 0           ; huevos que hacen falta para que despeguen
full:   db 0           ; 1 si ya estan todos
bk:     db 0           ; numero que cuenta el bonus
bcnt:   db 0           ; numeros defendidos contados
phase:  db 0           ; 1 mientras los huevos despegan y atacan
birdgo: db 0           ; 1 cuando la fila de pajaros esta en marcha
pathh:  db 0           ; ultimo puesto escrito del camino
bx:     db 0           ; la cabeza de la fila
by:     db 0
pathx:  ds 64          ; camino de la cabeza: x e y de los ultimos 64
pathy:  ds 64          ; fotogramas
lives:  db 0
round:  db 0
quota:  db 0
hatcht: db 0
divegap: db 0
divet:  db 0
ndive:  db 0
maxdive: db 0
strongp: db 0
plantt: db 0
momx:   db 0
momdir: db 0
momfr:  db 0           ; dibujo de la nave madre (0 o 1)
momhit: db 0           ; fotogramas que sigue blanca tras un disparo
momtop: db 0           ; colores de la nave madre en este fotograma
momxor: db 0
px:     db 0
shipon: db 0
dead:   db 0
shot:   db 0
shotx:  db 0
shoty:  db 0
bombs:  ds NBOMB*3
occ:    ds 40
ents:   ds NENT*16
codeend:

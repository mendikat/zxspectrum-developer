; =====================================================================
;  ASTEROIDES - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde ASTEROIDES.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara la tabla de lineas y las rocas desplazadas
;    49155  juega una partida completa; devuelve en BC los puntos / 10
;    49158  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;    49160  dibuja las rocas y los platillos de la tabla de puntos
;    49163  dibuja el motivo de la portada (figuras del juego)
;
;  Pantalla: fila 0 marcador (puntos, vidas, record); el resto (184
;  lineas) es el espacio, que da la vuelta por los cuatro lados.
;  Todo lo que se mueve se dibuja con XOR: dibujar otra vez en el mismo
;  sitio lo borra, y lo que se cruza no se estropea.
;  El juego avanza a 25 pasos por segundo (cada 2 fotogramas).
;  Posiciones y velocidades en coma fija 8.8 (byte alto = pixel).
; =====================================================================

LTLO    EQU $F000       ; linea de pantalla de cada y del espacio (0-255, da la vuelta en 184)
PFY     EQU 184         ; alto del espacio
PRE     EQU $E000       ; rocas desplazadas 0-7 pixeles
PTAB    EQU $F600       ; direccion de cada roca desplazada: (tamano*3+forma)*8+desplazamiento
ROCKS   EQU $F200       ; rocas: NROCK x 16 bytes
NROCK   EQU 26
LURK    EQU 375         ; 15 segundos con una o dos rocas: el jugador se entretiene
LURKSAU EQU 125         ; y entonces el platillo (pequeno) sale cada 5 segundos como mucho
PBUL    EQU $F3A0       ; puntos (12 bytes): 4 balas del jugador,
SBUL    EQU $F3D0       ; 2 de los platillos
PART    EQU $F3E8       ; y 24 restos de explosion
NPART   EQU 24
SHIPBUF EQU $F700       ; nave desplazada (16 x 3)
SAUBUF  EQU $F740       ; platillo desplazado (8 x 3)
TROCK   EQU $F780       ; roca para la presentacion

; Roca (IX): +0 activa, +1 tamano (0 grande, 1 mediana, 2 pequena), +2 forma,
; +3/4 x, +5/6 y, +7/8 vx, +9/10 vy, +11 dibujada, +12 x y +13 y donde se dibujo
; Punto (IX): +0 vida (0 libre), +1/2 x, +3/4 y, +5/6 vx, +7/8 vy, +9 dibujado, +10 x +11 y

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
        db 26,0,3,6,$47
        db $00,$70,$00,$00,$48,$00,$00,$86,$00,$01,$01,$80,$01,$00,$80,$02
        db $00,$80
        db 32,0,3,4,$47
        db $02,$00,$80,$01,$87,$80,$00,$68,$00,$00,$10,$00
        db 34,29,2,6,$47
        db $03,$C0,$02,$30,$04,$10,$08,$10,$06,$E0,$01,$00
        db 76,28,2,4,$47
        db $00,$70,$00,$90,$03,$08,$0C,$04
        db 80,2,1,6,$47
        db $3C,$23,$41,$81,$6E,$10
        db 80,28,2,6,$47
        db $08,$04,$08,$02,$08,$02,$0F,$0C,$00,$B0,$00,$40
        db 105,0,6,7,$47
        db $00,$00,$3F,$00,$00,$00,$00,$00,$3F,$00,$00,$00,$00,$0F,$C0,$C0
        db $00,$00,$00,$0F,$C0,$C0,$00,$00,$00,$0C,$00,$30,$00,$00,$00,$0C
        db $00,$30,$00,$00,$00,$30,$00,$0C,$00,$00
        db 106,11,1,5,$46
        db $18,$24,$7E,$81,$7E
        db 110,16,1,2,$45
        db $C0,$C0
        db 106,22,4,6,$44
        db $00,$0F,$F0,$00,$00,$0F,$F0,$00,$00,$30,$0C,$00,$00,$30,$0C,$00
        db $03,$FF,$FF,$C0,$03,$FF,$FF,$C0
        db 112,0,6,8,$47
        db $00,$30,$00,$0C,$00,$00,$00,$30,$00,$03,$00,$00,$00,$30,$00,$03
        db $00,$00,$00,$C0,$00,$00,$F0,$00,$00,$C0,$00,$00,$F0,$00,$00,$C0
        db $00,$00,$0F,$F0,$00,$C0,$00,$00,$0F,$F0,$00,$C0,$00,$00,$00,$0F
        db 112,19,1,6,$47
        db $3C,$23,$41,$81,$6E,$10
        db 112,22,4,8,$44
        db $3C,$00,$00,$3C,$3C,$00,$00,$3C,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $3C,$00,$00,$3C,$3C,$00,$00,$3C,$03,$FF,$FF,$C0,$03,$FF,$FF,$C0
        db 120,0,6,8,$47
        db $00,$C0,$00,$00,$00,$0F,$03,$00,$00,$00,$00,$03,$03,$00,$00,$00
        db $00,$03,$03,$00,$00,$00,$00,$0C,$03,$00,$00,$00,$00,$0C,$03,$00
        db $00,$00,$00,$0C,$03,$00,$00,$00,$00,$0C,$0C,$00,$00,$00,$00,$30
        db 121,16,1,2,$45
        db $C0,$C0
        db 124,30,1,4,$47
        db $3C,$23,$41,$81
        db 128,0,6,8,$47
        db $0C,$00,$00,$00,$00,$30,$0C,$00,$00,$00,$00,$30,$0C,$00,$00,$00
        db $00,$30,$03,$00,$00,$00,$00,$C0,$03,$00,$00,$00,$00,$C0,$00,$C0
        db $00,$00,$03,$00,$00,$C0,$00,$00,$03,$00,$00,$30,$0F,$FF,$03,$00
        db 133,15,3,3,$45
        db $00,$C0,$00,$00,$C0,$00,$00,$C0,$00
        db 134,25,2,2,$47
        db $1C,$00,$12,$00
        db 128,30,1,2,$47
        db $6E,$10
        db 136,0,6,3,$47
        db $00,$30,$0F,$FF,$03,$00,$00,$0F,$F0,$00,$FC,$00,$00,$0F,$F0,$00
        db $FC,$00
        db 140,9,2,4,$47
        db $1C,$00,$12,$00,$21,$80,$40,$60
        db 136,15,3,8,$45
        db $00,$C0,$00,$03,$30,$00,$03,$30,$00,$03,$30,$00,$03,$30,$00,$0C
        db $0C,$00,$0C,$0C,$00,$0C,$0C,$00
        db 136,25,2,8,$47
        db $21,$80,$40,$60,$40,$20,$80,$20,$80,$20,$61,$E0,$1A,$00,$04,$00
        db 144,9,2,6,$47
        db $40,$20,$80,$20,$80,$20,$61,$E0,$1A,$00,$04,$00
        db 144,15,3,7,$45
        db $0C,$0C,$00,$30,$03,$00,$30,$03,$00,$33,$F3,$00,$33,$F3,$00,$F0
        db $03,$C0,$F0,$03,$C0
        db 144,20,1,6,$47
        db $3C,$23,$41,$81,$6E,$10
        db 255
; ---- TITLEART END

; ---------------------------------------------------------------------
;  Preparacion
; ---------------------------------------------------------------------
setup:  ld a,r
        ld l,a
        ld h,$5C
        ld (rseed),hl
        call mklines
        ld ix,PTAB
        ld de,PRE
        ld hl,rockl0
        ld b,3
su1:    push bc
        ld b,24
        ld c,3
        call preshift
        pop bc
        djnz su1
        ld hl,rockm0
        ld b,3
su2:    push bc
        ld b,12
        ld c,2
        call preshift
        pop bc
        djnz su2
        ld hl,rocks0
        ld b,3
su3:    push bc
        ld b,8
        ld c,1
        call preshift
        pop bc
        djnz su3
        ret

; Linea de pantalla para cada y del espacio: 8 + (y mod 184)
mklines: ld hl,LTLO
        ld c,8
ml1:    ld a,c
        and 7
        ld e,a
        ld a,c
        and $C0
        rrca
        rrca
        rrca
        or e
        or $40
        inc h
        ld (hl),a
        dec h
        ld a,c
        and $38
        rlca
        rlca
        ld (hl),a
        inc c
        ld a,c
        cp 192
        jr nz,ml2
        ld c,8
ml2:    inc l
        jr nz,ml1
        ret

; HL = origen (B filas x C bytes), DE = destino, IX = entrada de PTAB.
; Guarda las 8 versiones desplazadas (B filas x C+1 bytes).
preshift: xor a
        ld (pk),a
pk1:    ld (ix+0),e
        ld (ix+1),d
        inc ix
        inc ix
        push hl
        push bc
pk2:    push bc
        xor a
        ld (tmp),a
        ld (tmp+1),a
        ld (tmp+2),a
        ld (tmp+3),a
        push de
        ld de,tmp
        ld b,0
        ldir
        pop de
        ld a,(pk)
        or a
        jr z,pk4
        ld b,a
        push hl
pk3:    ld hl,tmp
        srl (hl)
        inc hl
        rr (hl)
        inc hl
        rr (hl)
        inc hl
        rr (hl)
        djnz pk3
        pop hl
pk4:    pop bc
        push bc
        push hl
        ld hl,tmp
        ld b,0
        inc c
        ldir
        pop hl
        pop bc
        djnz pk2
        pop bc
        ld a,(pk)
        inc a
        ld (pk),a
        cp 8
        jr z,pk5
        pop hl
        jr pk1
pk5:    pop af
        ret

; Numero pseudoaleatorio (xorshift de 16 bits) en A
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

; Aleatorio 0-2
rnd3:   call rnd
        and 3
        cp 3
        jr z,rnd3
        ret

; Aleatorio 0-183
rndy:   call rnd
        and 127
        ld b,a
        call rnd
        and 63
        add a,b
        cp PFY
        ret c
        sub PFY
        ret

; A = (HL + A)
tabidx: add a,l
        ld l,a
        jr nc,ti1
        inc h
ti1:    ld a,(hl)
        ret

; A = |A| (con signo)
absa:   or a
        ret p
        neg
        ret

; B, C = dos x -> A = distancia (el espacio da la vuelta en 256)
dxabs:  ld a,b
        sub c
        ret p
        neg
        ret

; B, C = dos y -> A = distancia (da la vuelta en 184)
dyabs:  ld a,b
        sub c
        jr nc,dy1
        neg
dy1:    cp 92
        ret c
        ld c,a
        ld a,PFY
        sub c
        ret

; HL = y (8.8) + DE (con signo), dando la vuelta en 184
addwrapy: add hl,de
        ld a,h
        cp PFY
        ret c
        bit 7,d
        jr nz,aw1
        sub PFY
        ld h,a
        ret
aw1:    add a,PFY
        ld h,a
        ret

; A = y tras sumarle un desplazamiento pequeno: la devuelve a 0-183
wrapy8: cp PFY
        ret c
        cp 220
        jr nc,wy1
        sub PFY
        ret
wy1:    add a,PFY
        ret

; HL = DE * (kk)
mul16k: ld hl,0
        ld a,(kk)
        ld b,a
mk1:    add hl,de
        djnz mk1
        ret

; ---------------------------------------------------------------------
;  Dibujo con XOR
; ---------------------------------------------------------------------
; DE = datos, B = filas, C = bytes por fila, H = y (0-183), L = columna (0-31)
xspr:   ld a,h
        ld (xrow),a
        ld a,l
        ld (xcol),a
        add a,c
        cp 33
        jr nc,xw1
xs1:    ld a,(xrow)
        ld l,a
        inc a
        ld (xrow),a
        ld h,LTLO/256
        ld a,(xcol)
        or (hl)
        inc h
        ld h,(hl)
        ld l,a
        push bc
xs2:    ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        inc l
        dec c
        jr nz,xs2
        pop bc
        djnz xs1
        ret
; Igual, pero el sprite pasa por el borde derecho y sale por el izquierdo
xw1:    ld a,(xrow)
        ld l,a
        inc a
        ld (xrow),a
        ld h,LTLO/256
        ld a,(hl)
        ld (xbase),a
        inc h
        ld h,(hl)
        ld a,(xcol)
        ld (xk),a
        push bc
xw2:    ld a,(xk)
        and 31
        ld l,a
        inc a
        ld (xk),a
        ld a,(xbase)
        or l
        ld l,a
        ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        dec c
        jr nz,xw2
        pop bc
        djnz xw1
        ret

; HL = origen (2 bytes por fila), DE = destino (3 bytes por fila), B = filas, C = desplazamiento
shift16: push bc
        ld b,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        ld h,b
        ld l,a
        xor a
        ld b,c
        inc b
        dec b
        jr z,sh2
sh1:    srl h
        rr l
        rra
        djnz sh1
sh2:    ld b,a
        ld a,h
        ld (de),a
        inc de
        ld a,l
        ld (de),a
        inc de
        ld a,b
        ld (de),a
        inc de
        pop hl
        pop bc
        djnz shift16
        ret

; E = x, D = y: invierte un pixel
plot:   ld l,d
        ld h,LTLO/256
        ld a,e
        rrca
        rrca
        rrca
        and 31
        or (hl)
        inc h
        ld h,(hl)
        ld l,a
        ld a,e
        and 7
        ld b,a
        ld a,$80
        jr z,pl2
pl1:    rrca
        djnz pl1
pl2:    xor (hl)
        ld (hl),a
        ret

; ---------------------------------------------------------------------
;  Marcador (fila 0)
; ---------------------------------------------------------------------
; A = caracter, C = columna (avanza C)
printc0: push de
        push hl
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,$3C00
        add hl,de
        ex de,hl
        pop hl
        call printg
        pop de
        ret
; DE = 8 bytes del dibujo, C = columna (avanza C)
printg: push bc
        push hl
        ld h,$40
        ld l,c
        ld b,8
pg1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pg1
        pop hl
        pop bc
        inc c
        ret

; HL = valor: 5 cifras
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
        jp printc0
pdig:   ld a,'0'
pd1:    or a
        sbc hl,de
        jr c,pd2
        inc a
        jr pd1
pd2:    add hl,de
        jp printc0

; Los puntos se guardan divididos entre 10
drawscore: ld hl,(score)
        ld c,1
        call pnum5
        ld a,'0'
        jp printc0
drawhi: ld hl,(hiscore)
        ld c,13
        call pnum5
        ld a,'0'
        jp printc0

drawlives: ld c,8
        ld b,5
        ld a,(lives)
        ld e,a
dl1:    ld a,e
        or a
        jr z,dl2
        dec e
        push de
        ld de,shipicon
        call printg
        pop de
        jr dl3
dl2:    ld a,' '
        call printc0
dl3:    djnz dl1
        ret

; A = puntos / 10. Vida extra cada 10000 puntos
addscore: ld e,a
        ld d,0
        ld hl,(score)
        add hl,de
        ld (score),hl
        ld de,(nextlife)
        or a
        sbc hl,de
        jr c,ad1
        ld hl,(nextlife)
        ld de,1000
        add hl,de
        ld (nextlife),hl
        ld a,(lives)
        cp 9
        jr nc,ad1
        inc a
        ld (lives),a
        call drawlives
        ld a,5
        call sfxstart
ad1:    call drawscore
        ld hl,(score)
        ld de,(hiscore)
        or a
        sbc hl,de
        ret c
        ret z
        ld hl,(score)
        ld (hiscore),hl
        jp drawhi

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   ld hl,0
        ld (score),hl
        ld hl,1000
        ld (nextlife),hl
        ld hl,0
        ld (lurkt),hl
        ld a,3
        ld (lives),a
        xor a
        ld (wave),a
        ld (shipst),a
        ld (sdrawn),a
        ld (saust),a
        ld (saudrawn),a
        ld (sfxt),a
        ld (deadt),a
        ld (wdelay),a
        ld (gover),a
        ld (keys),a
        ld (thr),a
        ld hl,ROCKS
        ld de,ROCKS+1
        ld bc,NROCK*16+30*12-1
        ld (hl),0
        ldir
        ld hl,$4000
        ld de,$4001
        ld bc,6143
        ld (hl),0
        ldir
        ld hl,$5800
        ld de,$5801
        ld bc,767
        ld (hl),$47
        ldir
        call drawscore
        call drawhi
        call drawlives
        call saureset
        call wavestart
        ld a,(23672)
        ld (lastf),a
gl:     call waittick
        ld hl,tick
        inc (hl)
        ld a,(keys)
        ld (pkeys),a
        call readkeys
        ld (keys),a
        bit 5,a
        jr nz,gend
        call shipupd
        call rocksupd
        call bulupd
        call saucerupd
        call partupd
        call collide
        call sound
        call heartbeat
        call countrocks         ; oleada destruida: otra al cabo de 2 segundos
        call lurkupd
        or a
        jr nz,gl2
        ld a,(wdelay)
        or a
        jr nz,gl1
        ld a,50
        ld (wdelay),a
        jr gl2
gl1:    dec a
        ld (wdelay),a
        call z,wavestart
gl2:    ld a,(lives)
        or a
        jr nz,gl
        ld a,(deadt)
        or a
        jr nz,gl
        ld hl,gover
        inc (hl)
        ld a,(hl)
        cp 60
        jr c,gl
gend:   xor a
        out ($FE),a
        ld bc,(score)
        ret

; Espera a que pasen 2 fotogramas desde el paso anterior
waittick: ld hl,23672
wt1:    ld a,(lastf)
        ld b,a
        ld a,(hl)
        sub b
        cp 2
        jr nc,wt2
        halt
        jr wt1
wt2:    ld a,(hl)
        ld (lastf),a
        ret

; Teclado: bit 0 gira a la izquierda, 1 a la derecha, 2 dispara, 3 acelera,
; 4 hiperespacio, 5 BREAK (CAPS+ESPACIO)
; O P giran, Q acelera, ESPACIO M disparan, H o SYMBOL SHIFT hiperespacio; Cursor: 5 8 giran, 7 acelera, 0 dispara, 6 hiperespacio
readkeys: ld c,0
        ld a,$DF
        in a,($FE)
        bit 1,a
        jr nz,k1
        set 0,c
k1:     bit 0,a
        jr nz,k2
        set 1,c
k2:     ld a,$FB
        in a,($FE)
        bit 0,a
        jr nz,k3
        set 3,c
k3:     ld a,$BF
        in a,($FE)
        bit 4,a
        jr nz,k4
        set 4,c
k4:     ld a,$EF
        in a,($FE)
        bit 0,a
        jr nz,k5
        set 2,c
k5:     bit 2,a
        jr nz,k6
        set 1,c
k6:     bit 3,a
        jr nz,k7
        set 3,c
k7:     bit 4,a
        jr nz,k8
        set 4,c
k8:     ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,k9
        set 0,c
k9:     ld a,$7F
        in a,($FE)
        ld b,a
        bit 2,a
        jr nz,k10
        set 2,c
k10:    bit 1,b         ; SYMBOL SHIFT (Mayus. derecha en el emulador): hiperespacio
        jr nz,k10b
        set 4,c
k10b:   bit 0,b
        jr nz,k11
        set 2,c
        ld a,$FE
        in a,($FE)
        bit 0,a
        jr nz,k11
        set 5,c
k11:    ld a,c
        ret

; ---------------------------------------------------------------------
;  Oleadas: 4, 6, 8, 10 y luego 11 rocas grandes que salen de los bordes
; ---------------------------------------------------------------------
wavestart: ld a,(wave)
        ld e,a
        cp 4
        jr nc,wv1
        inc a
        ld (wave),a
wv1:    ld d,0
        ld hl,wavetab
        add hl,de
        ld b,(hl)
        ld ix,ROCKS
wv2:    push bc
        ld (ix+0),1
        ld (ix+1),0
        ld (ix+11),0
        call rnd3
        ld (ix+2),a
        call rnd
        ld (ix+3),a
        ld (ix+5),a
        rra
        jr c,wv3
        call rnd
        ld (ix+4),a
        ld (ix+6),0
        jr wv4
wv3:    ld (ix+4),0
        call rndy
        ld (ix+6),a
wv4:    call rockvel
        ld de,16
        add ix,de
        pop bc
        djnz wv2
        ld a,22
        ld (hbint),a
        ld (hbt),a
        ld a,50
        ld (hbdec),a
        ret

countrocks: ld ix,ROCKS
        ld b,NROCK
        ld c,0
cr1:    ld a,(ix+0)
        or a
        jr z,cr2
        inc c
cr2:    ld de,16
        add ix,de
        djnz cr1
        ld a,c
        ret

; A = rocas que quedan (se conserva). Cuenta el tiempo que se pasa con solo
; una o dos: a los 15 segundos (LURK pasos) el jugador se esta entreteniendo
; y desde entonces sale el platillo pequeno, cada 5 segundos como mucho
lurkupd: ld hl,0
        or a
        jr z,lu1
        cp 3
        jr nc,lu1
        ld hl,(lurkt)
        inc hl
        ld de,LURK
        ex de,hl
        or a
        sbc hl,de               ; acarreo si ya pasa de LURK: no sigue contando
        ex de,hl
        jr nc,lu1
        dec hl
lu1:    ld (lurkt),hl
        ret

; Sin acarreo si el jugador se esta entreteniendo (LURK pasos con una o dos rocas)
lurking: push hl
        push de
        ld hl,(lurkt)
        ld de,LURK
        or a
        sbc hl,de
        pop de
        pop hl
        ret

; ---------------------------------------------------------------------
;  Rocas
; ---------------------------------------------------------------------
; Velocidad al azar segun el tamano (las pequenas van mas deprisa)
rockvel: call rnd
        and 31
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,acctab
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        push bc
        push de
        ld a,(ix+1)
        ld hl,spdmin
        call tabidx
        ld c,a
        call rnd
        and 3
        add a,c
        ld (kk),a
        pop de
        call mul16k
        ld (ix+7),l
        ld (ix+8),h
        pop de
        call mul16k
        ld (ix+9),l
        ld (ix+10),h
        ret

; Posicion de dibujo de la roca IX -> E = x, D = y
rockpos: ld a,(ix+1)
        ld hl,szhalf
        call tabidx
        ld c,a
        ld a,(ix+4)
        sub c
        ld e,a
        ld a,(ix+6)
        sub c
        jr nc,rp1
        add a,PFY
rp1:    ld d,a
        ret

; Dibuja (o borra) la roca IX en (ix+12, ix+13)
rockdraw: ld a,(ix+1)
        ld c,a
        add a,a
        add a,c
        add a,(ix+2)
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,(ix+12)
        and 7
        add a,c
        ld l,a
        ld h,0
        add hl,hl
        ld de,PTAB
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        push de
        ld a,(ix+1)
        ld hl,szrows
        call tabidx
        ld b,a
        ld a,(ix+1)
        ld hl,szw
        call tabidx
        ld c,a
        ld a,(ix+12)
        rrca
        rrca
        rrca
        and 31
        ld l,a
        ld h,(ix+13)
        pop de
        jp xspr

rocksupd: ld ix,ROCKS
        ld b,NROCK
ru1:    push bc
        ld a,(ix+0)
        or a
        call nz,rockmove
        pop bc
        ld de,16
        add ix,de
        djnz ru1
        ret

; Mueve la roca IX y la vuelve a dibujar solo si ha cambiado de pixel
rockmove: ld l,(ix+3)
        ld h,(ix+4)
        ld e,(ix+7)
        ld d,(ix+8)
        add hl,de
        ld (ix+3),l
        ld (ix+4),h
        ld l,(ix+5)
        ld h,(ix+6)
        ld e,(ix+9)
        ld d,(ix+10)
        call addwrapy
        ld (ix+5),l
        ld (ix+6),h
        call rockpos
        ld a,(ix+11)
        or a
        jr z,rm1
        ld a,e
        cp (ix+12)
        jr nz,rm0
        ld a,d
        cp (ix+13)
        ret z
rm0:    push de
        call rockdraw
        pop de
rm1:    ld (ix+12),e
        ld (ix+13),d
        ld (ix+11),1
        jp rockdraw

; E = x, D = y, (hrtab) = radios por tamano -> acarreo e IX = roca tocada
hitrock: ld ix,ROCKS
        ld b,NROCK
hr1:    ld a,(ix+0)
        or a
        jr z,hr2
        push bc
        ld a,(ix+1)
        ld hl,(hrtab)
        call tabidx
        ld (hrr),a
        ld b,e
        ld c,(ix+4)
        call dxabs
        ld hl,hrr
        cp (hl)
        jr nc,hr3
        ld b,d
        ld c,(ix+6)
        call dyabs
        ld hl,hrr
        cp (hl)
        jr nc,hr3
        pop bc
        scf
        ret
hr3:    pop bc
hr2:    push de
        ld de,16
        add ix,de
        pop de
        djnz hr1
        or a
        ret

; Roca IX alcanzada. A = 1 si da puntos al jugador.
; Una grande se parte en dos medianas, una mediana en dos pequenas.
rockhit: ld (rhs),a
        ld a,(ix+11)
        or a
        jr z,rh1
        call rockdraw
        ld (ix+11),0
rh1:    ld e,(ix+4)
        ld d,(ix+6)
        ld b,6
        call spawnpts
        ld a,(ix+1)
        add a,2
        call sfxstart
        ld a,(rhs)
        or a
        jr z,rh2
        ld a,(ix+1)
        ld hl,szpts
        call tabidx
        call addscore
rh2:    ld a,(ix+1)
        cp 2
        jr nz,rh3
        ld (ix+0),0
        ret
rh3:    inc a
        ld (ix+1),a
        call rnd3
        ld (ix+2),a
        call rockvel
        push ix
        pop hl
        ld ix,ROCKS
        ld b,NROCK
rh4:    ld a,(ix+0)
        or a
        jr z,rh5
        ld de,16
        add ix,de
        djnz rh4
        ret
rh5:    inc hl
        ld a,(hl)
        ld (ix+1),a
        inc hl
        inc hl
        ld a,(hl)
        ld (ix+3),a
        inc hl
        ld a,(hl)
        ld (ix+4),a
        inc hl
        ld a,(hl)
        ld (ix+5),a
        inc hl
        ld a,(hl)
        ld (ix+6),a
        ld (ix+0),1
        ld (ix+11),0
        call rnd3
        ld (ix+2),a
        jp rockvel

; ---------------------------------------------------------------------
;  Nave
; ---------------------------------------------------------------------
shipupd: ld a,(shipst)
        cp 1
        jp nz,shipwait
        ld a,(keys)
        ld c,a
        bit 0,c
        jr z,su4
        ld hl,sdir
        dec (hl)
su4:    bit 1,c
        jr z,su5
        ld hl,sdir
        inc (hl)
su5:    ld a,(sdir)
        and 31
        ld (sdir),a
        xor a
        ld (thr),a
        bit 3,c
        jr z,su6
        ld a,1                  ; empuje en la direccion de la nave
        ld (thr),a
        ld a,(sdir)
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,acctab
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld hl,(svx)
        add hl,de
        ld (svx),hl
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(svy)
        add hl,de
        ld (svy),hl
su6:    ld hl,(svx)
        call friction
        ld (svx),hl
        ld hl,(svy)
        call friction
        ld (svy),hl
        ld hl,(sx)
        ld de,(svx)
        add hl,de
        ld (sx),hl
        ld hl,(sy)
        ld de,(svy)
        call addwrapy
        ld (sy),hl
        ld a,(pkeys)            ; teclas recien pulsadas
        cpl
        ld c,a
        ld a,(keys)
        and c
        push af
        bit 2,a
        call nz,shipfire
        pop af
        bit 4,a
        jp nz,hyper
        jp shipredraw

; HL = velocidad: la frena un poco (1/64) y la limita a 5 pixeles por paso
friction: ld a,h
        or l
        ret z
        push hl
        ld d,h
        ld e,l
        ld b,6
fr1:    sra d
        rr e
        djnz fr1
        bit 7,h
        jr nz,fr2
        inc de
fr2:    pop hl
        or a
        sbc hl,de
        bit 7,h
        jr nz,fr3
        push hl
        ld de,-1281
        add hl,de
        bit 7,h
        pop hl
        ret nz
        ld hl,1280
        ret
fr3:    push hl
        ld de,1280
        add hl,de
        bit 7,h
        pop hl
        ret z
        ld hl,-1280
        ret

; Dibuja la nave si ha cambiado (posicion, direccion o llama)
shipredraw: ld a,(thr)
        or a
        jr z,sr1
        ld a,(tick)
        and 1
        jr z,sr1
        ld a,32
sr1:    ld hl,sdir
        add a,(hl)
        ld c,a
        ld a,(sx+1)
        sub 8
        ld e,a
        ld a,(sy+1)
        sub 8
        jr nc,sr2
        add a,PFY
sr2:    ld d,a
        ld a,(sdrawn)
        or a
        jr z,sr4
        ld a,e
        ld hl,sdx
        cp (hl)
        jr nz,sr3
        ld a,d
        ld hl,sdy
        cp (hl)
        jr nz,sr3
        ld a,c
        ld hl,sfr
        cp (hl)
        ret z
sr3:    push bc
        push de
        call shipxor
        pop de
        pop bc
sr4:    ld a,e
        ld (sdx),a
        ld a,d
        ld (sdy),a
        ld a,c
        ld (sfr),a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,shipspr
        add hl,de
        ld de,SHIPBUF
        ld a,(sdx)
        and 7
        ld c,a
        ld b,16
        call shift16
        ld a,1
        ld (sdrawn),a
shipxor: ld de,SHIPBUF
        ld b,16
        ld c,3
        ld a,(sdx)
        rrca
        rrca
        rrca
        and 31
        ld l,a
        ld a,(sdy)
        ld h,a
        jp xspr
shiperase: ld a,(sdrawn)
        or a
        ret z
        xor a
        ld (sdrawn),a
        jr shipxor

shipfire: ld ix,PBUL
        ld b,4
sf1:    ld a,(ix+0)
        or a
        jr z,sf2
        ld de,12
        add ix,de
        djnz sf1
        ret
sf2:    ld a,(sdir)
        add a,a
        ld l,a
        ld h,0
        ld de,nosetab
        add hl,de
        ld a,(sx+1)
        add a,(hl)
        ld (ix+2),a
        ld (ix+1),128
        inc hl
        ld a,(sy+1)
        add a,(hl)
        call wrapy8
        ld (ix+4),a
        ld (ix+3),128
        ld a,(sdir)
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,bultab
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld hl,(svx)
        add hl,de
        ld (ix+5),l
        ld (ix+6),h
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(svy)
        add hl,de
        ld (ix+7),l
        ld (ix+8),h
        ld (ix+0),19
        ld (ix+9),0
        ld a,1
        jp sfxstart

hyper:  call shiperase
        ld a,2
        ld (shipst),a
        ld a,16
        ld (hypt),a
        ret

; Nave en el hiperespacio o esperando a reaparecer
shipwait: cp 2
        jr nz,sw3
        ld hl,hypt
        dec (hl)
        ret nz
        call rnd                ; reaparece en un sitio al azar...
        ld (sx+1),a
        call rndy
        ld (sy+1),a
        ld hl,0
        ld (svx),hl
        ld (svy),hl
        ld a,1
        ld (shipst),a
        call rnd                ; ...y a veces explota al volver
        and 7
        jp z,shipdie
        jp shipredraw
sw3:    ld a,(deadt)
        or a
        jr z,sw4
        dec a
        ld (deadt),a
        ret
sw4:    ld a,(lives)
        or a
        ret z
        ld ix,ROCKS             ; vuelve al centro cuando este despejado
        ld b,NROCK
sw5:    ld a,(ix+0)
        or a
        jr z,sw6
        push bc
        ld b,128
        ld c,(ix+4)
        call dxabs
        cp 40
        jr nc,sw5b
        ld b,92
        ld c,(ix+6)
        call dyabs
        cp 40
        jr nc,sw5b
        pop bc
        ret
sw5b:   pop bc
sw6:    ld de,16
        add ix,de
        djnz sw5
        ld hl,128*256
        ld (sx),hl
        ld hl,92*256
        ld (sy),hl
        ld hl,0
        ld (svx),hl
        ld (svy),hl
        xor a
        ld (sdir),a
        ld (sdrawn),a
        inc a
        ld (shipst),a
        jp shipredraw

shipdie: call shiperase
        xor a
        ld (shipst),a
        ld (thr),a
        ld a,60
        ld (deadt),a
        ld a,(sx+1)
        ld e,a
        ld a,(sy+1)
        ld d,a
        ld b,16
        call spawnpts
        ld a,6
        call sfxstart
        ld hl,lives
        dec (hl)
        jp drawlives

; E = x, D = y -> acarreo si toca la nave
hitship: ld a,(shipst)
        cp 1
        jr nz,hs0
        ld b,e
        ld a,(sx+1)
        ld c,a
        call dxabs
        cp 5
        jr nc,hs0
        ld b,d
        ld a,(sy+1)
        ld c,a
        call dyabs
        cp 5
        ret
hs0:    or a
        ret

; Nave contra rocas
collide: ld a,(shipst)
        cp 1
        ret nz
        ld a,(sx+1)
        ld e,a
        ld a,(sy+1)
        ld d,a
        ld hl,radship
        ld (hrtab),hl
        call hitrock
        ret nc
        ld a,1
        call rockhit
        jp shipdie

; ---------------------------------------------------------------------
;  Balas y restos de explosion
; ---------------------------------------------------------------------
; Mueve el punto IX. Devuelve Z si se ha acabado su vida
ptmove: ld a,(ix+9)
        or a
        jr z,pm1
        ld e,(ix+10)
        ld d,(ix+11)
        call plot
        ld (ix+9),0
pm1:    dec (ix+0)
        ret z
        ld l,(ix+1)
        ld h,(ix+2)
        ld e,(ix+5)
        ld d,(ix+6)
        add hl,de
        ld (ix+1),l
        ld (ix+2),h
        ld l,(ix+3)
        ld h,(ix+4)
        ld e,(ix+7)
        ld d,(ix+8)
        call addwrapy
        ld (ix+3),l
        ld (ix+4),h
        ld e,(ix+2)
        ld d,h
        ld (ix+10),e
        ld (ix+11),d
        ld (ix+9),1
        call plot
        or 1
        ret

ptkill: ld a,(ix+9)
        or a
        jr z,ptk1
        ld e,(ix+10)
        ld d,(ix+11)
        call plot
        ld (ix+9),0
ptk1:   ld (ix+0),0
        ret

bulupd: ld hl,radbul
        ld (hrtab),hl
        ld ix,PBUL
        ld b,4
bu1:    push bc
        ld a,(ix+0)
        or a
        jr z,bu2
        call ptmove
        jr z,bu2
        ld e,(ix+2)
        ld d,(ix+4)
        push ix
        call hitrock
        jr nc,bu3
        ld a,1
        call rockhit
        pop ix
        call ptkill
        jr bu2
bu3:    pop ix
        call hitsaucer
        jr nc,bu2
        call ptkill
        ld a,1
        call saucerdie
bu2:    pop bc
        ld de,12
        add ix,de
        djnz bu1
        ld b,2                  ; balas de los platillos
bu4:    push bc
        ld a,(ix+0)
        or a
        jr z,bu6
        call ptmove
        jr z,bu6
        ld e,(ix+2)
        ld d,(ix+4)
        ld hl,radbul
        ld (hrtab),hl
        push ix
        call hitrock
        jr nc,bu5
        xor a
        call rockhit
        pop ix
        call ptkill
        jr bu6
bu5:    pop ix
        call hitship
        jr nc,bu6
        call ptkill
        call shipdie
bu6:    pop bc
        ld de,12
        add ix,de
        djnz bu4
        ret

; E = x, D = y, B = cuantos: lanza restos de explosion
spawnpts: push ix
        ld ix,PART
        ld c,NPART
sp1:    ld a,(ix+0)
        or a
        jr nz,sp2
        call rnd
        and 7
        add a,6
        ld (ix+0),a
        ld (ix+1),128
        ld (ix+2),e
        ld (ix+3),128
        ld (ix+4),d
        call rndv
        ld (ix+5),l
        ld (ix+6),h
        call rndv
        ld (ix+7),l
        ld (ix+8),h
        ld (ix+9),0
        dec b
        jr z,sp3
sp2:    push de
        ld de,12
        add ix,de
        pop de
        dec c
        jr nz,sp1
sp3:    pop ix
        ret
rndv:   call rnd
        ld l,a
        rla
        sbc a,a
        ld h,a
        push de
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        pop de
        ret

partupd: ld ix,PART
        ld b,NPART
pu1:    push bc
        ld a,(ix+0)
        or a
        call nz,ptmove
        pop bc
        ld de,12
        add ix,de
        djnz pu1
        ret

; ---------------------------------------------------------------------
;  Platillos: el grande dispara al azar, el pequeno apunta a la nave
; ---------------------------------------------------------------------
saucerupd: ld a,(saust)
        or a
        jp nz,sa2
        ld hl,(saut)
        call lurking            ; si se entretiene, el platillo sale antes:
        jr c,lk0                ; espera como mucho LURKSAU pasos
        ld de,LURKSAU
        or a
        sbc hl,de
        jr c,lk1
        ld hl,LURKSAU
        jr lk0
lk1:    add hl,de
lk0:    dec hl
        ld (saut),hl
        ld a,h
        or l
        ret nz
        ld a,1
        ld (saust),a
        xor a
        ld (saudrawn),a
        ld c,1                  ; pequeno: 1 de cada 4 hasta 10000 puntos,
        ld hl,(score)           ; 3 de cada 4 hasta 40000, luego siempre
        ld de,1000
        or a
        sbc hl,de
        jr c,sa0
        ld c,3
        ld hl,(score)
        ld de,4000
        or a
        sbc hl,de
        jr c,sa0
        ld c,4
sa0:    call lurking            ; si se entretiene, siempre el pequeno
        jr c,sa0a
        ld c,4
sa0a:   call rnd
        and 3
        cp c
        ld a,0
        jr nc,sa0b
        inc a
sa0b:   ld (sautype),a
        call rndy
        ld (sauy+1),a
        xor a
        ld (sauy),a
        ld (saux),a
        ld hl,0
        ld (sauvy),hl
        ld a,(sautype)
        or a
        ld hl,512
        ld b,128
        jr z,sa1
        ld hl,640
        ld b,102
sa1:    ld a,b
        ld (saudist),a
        call rnd
        rra
        jr c,sa1b
        xor a
        ld (saux+1),a
        ld (sauvx),hl
        jr sa1c
sa1b:   ld a,255
        ld (saux+1),a
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ld (sauvx),hl
sa1c:   ld a,10
        ld (saufire),a
        ld (sauvt),a
        jp saudraw
sa2:    call sauerase
        ld hl,saudist
        dec (hl)
        jp z,sauleave
        ld hl,sauvt             ; cambia de rumbo vertical de vez en cuando
        dec (hl)
        jr nz,sa3
        ld (hl),24
        call rnd
        and 3
        add a,a
        ld l,a
        ld h,0
        ld de,sauvys
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (sauvy),de
sa3:    ld hl,(saux)
        ld de,(sauvx)
        add hl,de
        ld (saux),hl
        ld hl,(sauy)
        ld de,(sauvy)
        call addwrapy
        ld (sauy),hl
        ld a,(saux+1)           ; choca con una roca
        ld e,a
        ld a,(sauy+1)
        ld d,a
        ld hl,radsau
        ld a,(sautype)
        or a
        jr z,sa4
        ld hl,radsaus
sa4:    ld (hrtab),hl
        call hitrock
        jr nc,sa5
        xor a
        call rockhit
        xor a
        jp saucerdie
sa5:    ld a,(shipst)           ; choca con la nave
        cp 1
        jr nz,sa6
        ld a,(saux+1)
        ld b,a
        ld a,(sx+1)
        ld c,a
        call dxabs
        cp 11
        jr nc,sa6
        ld a,(sauy+1)
        ld b,a
        ld a,(sy+1)
        ld c,a
        call dyabs
        cp 8
        jr nc,sa6
        call shipdie
        ld a,1
        jp saucerdie
sa6:    call saufireupd
saudraw: ld a,(sautype)
        or a
        ld hl,saubig
        ld bc,$0804
        jr z,sd1
        ld hl,sausml
        ld bc,$0403
sd1:    ld a,(saux+1)
        sub b
        ld (saudx),a
        ld a,(sauy+1)
        sub c
        jr nc,sd2
        add a,PFY
sd2:    ld (saudy),a
        ld de,SAUBUF
        ld a,(saudx)
        and 7
        ld c,a
        ld b,8
        call shift16
        ld a,1
        ld (saudrawn),a
sauxor: ld de,SAUBUF
        ld b,8
        ld c,3
        ld a,(saudx)
        rrca
        rrca
        rrca
        and 31
        ld l,a
        ld a,(saudy)
        ld h,a
        jp xspr
sauerase: ld a,(saudrawn)
        or a
        ret z
        xor a
        ld (saudrawn),a
        jr sauxor
sauleave: xor a
        ld (saust),a
saureset: call rnd              ; el siguiente, dentro de 10-20 segundos
        ld l,a
        ld h,0
        ld de,250
        add hl,de
        ld (saut),hl
        ret

; A = 1 si da puntos al jugador
saucerdie: push af
        call sauerase
        xor a
        ld (saust),a
        ld a,(saux+1)
        ld e,a
        ld a,(sauy+1)
        ld d,a
        ld b,10
        call spawnpts
        ld a,2
        call sfxstart
        pop af
        or a
        jr z,saureset
        ld a,(sautype)
        or a
        ld a,20
        jr z,sdi1
        ld a,100
sdi1:   call addscore
        jr saureset

; E = x, D = y -> acarreo si toca el platillo
hitsaucer: ld a,(saust)
        or a
        ret z
        ld b,e
        ld a,(saux+1)
        ld c,a
        call dxabs
        ld c,a
        ld a,(sautype)
        or a
        ld a,8
        jr z,hz1
        ld a,5
hz1:    cp c
        jr c,hz0
        jr z,hz0
        ld b,d
        ld a,(sauy+1)
        ld c,a
        call dyabs
        ld c,a
        ld a,(sautype)
        or a
        ld a,5
        jr z,hz2
        ld a,4
hz2:    cp c
        jr c,hz0
        jr z,hz0
        scf
        ret
hz0:    or a
        ret

saufireupd: ld hl,saufire
        dec (hl)
        ret nz
        ld a,(sautype)
        or a
        ld (hl),22
        jr z,sfu1
        ld (hl),16
sfu1:   ld ix,SBUL
        ld a,(ix+0)
        or a
        jr z,sfu2
        ld ix,SBUL+12
        ld a,(ix+0)
        or a
        ret nz
sfu2:   ld a,(saux+1)
        ld (ix+2),a
        ld (ix+1),128
        ld a,(sauy+1)
        ld (ix+4),a
        ld (ix+3),128
        ld (ix+0),21
        ld (ix+9),0
        ld a,(sautype)
        or a
        jp z,sfbig
        ld a,(shipst)
        cp 1
        jp nz,sfbig
        ld a,(saux+1)           ; apunta: distancia a la nave (camino mas corto)
        ld c,a
        ld a,(sx+1)
        sub c
        ld (adx),a
        ld a,(sauy+1)
        ld c,a
        ld a,(sy+1)
        sub c
        jr c,sdy1
        cp 93
        jr c,sdy2
        sub PFY
        jr sdy2
sdy1:   cp 164
        jr nc,sdy2
        add a,PFY
sdy2:   ld (ady),a
        call majaxis            ; tiempo de vuelo: eje mayor / 8 + 1 pasos
        rrca
        rrca
        rrca
        and 31
        inc a
        ld (kk),a
        ld de,(svx)             ; adelanta el blanco lo que avance la nave
        ld hl,adx               ; en ese tiempo (como mucho 32 pixeles),
        call aimlead            ; con un error de -2 a +1 pixeles
        ld de,(svy)
        ld hl,ady
        call aimlead
        call majaxis
        or a
        jp z,sfbig
        ld c,a
        ld a,(adx)              ; velocidad: 7 px por paso en el eje mayor,
        call aimv               ; el otro en proporcion (mas rapida que la nave)
        ld (ix+5),l
        ld (ix+6),h
        ld a,(ady)
        call aimv
        ld (ix+7),l
        ld (ix+8),h
        ret

; A = max(|adx|, |ady|)
majaxis: ld a,(adx)
        call absa
        ld b,a
        ld a,(ady)
        call absa
        cp b
        ret nc
        ld a,b
        ret

; DE = velocidad de la nave (8.8), (kk) = pasos, HL = adx o ady: le suma
; el desplazamiento de la nave en ese tiempo, limitado a +-32, y un error
aimlead: push hl
        call mul16k
        ld a,h
        bit 7,a
        jr nz,al1
        cp 33
        jr c,al2
        ld a,32
        jr al2
al1:    cp 224
        jr nc,al2
        ld a,224
al2:    ld b,a
        call rnd
        and 3
        sub 2
        add a,b
        pop hl
        add a,(hl)
        ld (hl),a
        ret

; A = componente con signo, C = eje mayor -> HL = A / C * 7 px (8.8)
aimv:   ld e,a
        call absa
        ld h,a
        ld l,0
        push bc
        push de
        call div8
        pop de
        pop bc
        push hl                 ; x 7 = x 8 - x 1
        add hl,hl
        add hl,hl
        add hl,hl
        pop de
        or a
        sbc hl,de
        bit 7,e
        ret z
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ret

; HL = HL / C (C de 1 a 255)
div8:   xor a
        ld b,16
dv1:    add hl,hl
        rla
        jr c,dv2
        cp c
        jr c,dv3
dv2:    sub c
        inc l
dv3:    djnz dv1
        ret
sfbig:  call rnd                ; al azar
        and 31
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,acctab
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld a,25
        ld (kk),a
        call mul16k
        ld (ix+5),l
        ld (ix+6),h
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        call mul16k
        ld (ix+7),l
        ld (ix+8),h
        ret

; ---------------------------------------------------------------------
;  Sonido (beeper)
;  1 disparo, 2-4 explosion grande/mediana/pequena, 5 vida extra, 6 nave destruida
; ---------------------------------------------------------------------
sfxstart: ld (sfxty),a
        ld e,a
        ld d,0
        ld hl,sfxlen-1
        add hl,de
        ld a,(hl)
        ld (sfxt),a
        ret

sound:  ld a,(sfxt)
        or a
        jr z,so2
        dec a
        ld (sfxt),a
        ld c,a
        ld a,(sfxty)
        cp 1
        jr z,sofire
        cp 5
        jr z,solife
        ld hl,noiselen-2
        ld e,a
        ld d,0
        add hl,de
        ld b,(hl)
        jr noise
sofire: ld a,c
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,36
        sub c
        ld c,a
        ld b,30
        jr tone
solife: ld a,c
        and 1
        ld c,40
        jr z,sl1
        ld c,30
sl1:    ld b,60
        jr tone
so2:    ld a,(saust)            ; sirena del platillo
        or a
        jr z,so3
        ld a,(tick)
        and 3
        add a,a
        add a,a
        ld c,a
        ld a,(sautype)
        or a
        ld a,50
        jr z,so2b
        ld a,26
so2b:   add a,c
        ld c,a
        ld b,12
        jr tone
so3:    ld a,(thr)              ; motor
        or a
        ret z
        ld b,40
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
; B = ciclos, C = medio periodo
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
; Tono grave
tonel:  ld a,$10
        out ($FE),a
        ld d,c
tl1:    ex (sp),hl
        ex (sp),hl
        dec d
        jr nz,tl1
        xor a
        out ($FE),a
        ld d,c
tl2:    ex (sp),hl
        ex (sp),hl
        dec d
        jr nz,tl2
        djnz tonel
        ret

; Latido de fondo: dos notas que se aceleran durante la oleada
heartbeat: ld a,(wdelay)
        or a
        ret nz
        ld hl,hbdec
        dec (hl)
        jr nz,hb1
        ld (hl),50
        ld a,(hbint)
        cp 8
        jr c,hb1
        dec a
        ld (hbint),a
hb1:    ld hl,hbt
        dec (hl)
        ret nz
        ld a,(hbint)
        ld (hl),a
        ld a,(hbn)
        xor 1
        ld (hbn),a
        ld c,100
        jr z,hb2
        ld c,115
hb2:    ld b,2
        jr tonel

; ---------------------------------------------------------------------
;  Dibujos de la tabla de puntos de la presentacion
; ---------------------------------------------------------------------
titlegfx: ld ix,TROCK
        ld (ix+2),0
        ld (ix+1),0
        ld (ix+12),72-12
        ld (ix+13),60-12
        call rockdraw
        ld (ix+2),1
        ld (ix+1),1
        ld (ix+12),72-6
        ld (ix+13),84-6
        call rockdraw
        ld (ix+2),2
        ld (ix+1),2
        ld (ix+12),72-4
        ld (ix+13),100-4
        call rockdraw
        ld hl,saubig
        ld a,72-8
        ld (saudx),a
        ld a,116-4
        ld (saudy),a
        call tsau
        ld hl,sausml
        ld a,72-4
        ld (saudx),a
        ld a,132-3
        ld (saudy),a
tsau:   ld de,SAUBUF
        ld a,(saudx)
        and 7
        ld c,a
        ld b,8
        call shift16
        jp sauxor

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
szrows: db 24,12,8              ; filas de cada tamano de roca
szw:    db 4,3,2                ; bytes por fila (desplazada)
szhalf: db 12,6,4               ; del centro a la esquina
radbul: db 11,6,4               ; radios de choque contra una bala
radship: db 14,9,7              ; contra la nave
radsau: db 18,13,11             ; contra el platillo grande
radsaus: db 14,9,7              ; contra el pequeno
szpts:  db 2,5,10               ; puntos / 10: 20, 50, 100
spdmin: db 3,5,8                ; velocidad minima (x 0.2 pixeles por paso)
wavetab: db 4,6,8,10,11
sfxlen: db 3,6,4,3,10,10
noiselen: db 150,110,80,0,200
sauvys: dw -192,0,0,192

; ---- GEN BEGIN (generado: nave, rocas y tablas de direcciones)
; Aceleracion por direccion (8.8, 0.2 px por paso): x, y
acctab:
        dw 0,-51
        dw 10,-50
        dw 20,-47
        dw 28,-42
        dw 36,-36
        dw 42,-28
        dw 47,-20
        dw 50,-10
        dw 51,0
        dw 50,10
        dw 47,20
        dw 42,28
        dw 36,36
        dw 28,42
        dw 20,47
        dw 10,50
        dw 0,51
        dw -10,50
        dw -20,47
        dw -28,42
        dw -36,36
        dw -42,28
        dw -47,20
        dw -50,10
        dw -51,0
        dw -50,-10
        dw -47,-20
        dw -42,-28
        dw -36,-36
        dw -28,-42
        dw -20,-47
        dw -10,-50
; Velocidad de la bala por direccion (8.8, 7 px por paso): x, y
bultab:
        dw 0,-1792
        dw 350,-1758
        dw 686,-1656
        dw 996,-1490
        dw 1267,-1267
        dw 1490,-996
        dw 1656,-686
        dw 1758,-350
        dw 1792,0
        dw 1758,350
        dw 1656,686
        dw 1490,996
        dw 1267,1267
        dw 996,1490
        dw 686,1656
        dw 350,1758
        dw 0,1792
        dw -350,1758
        dw -686,1656
        dw -996,1490
        dw -1267,1267
        dw -1490,996
        dw -1656,686
        dw -1758,350
        dw -1792,0
        dw -1758,-350
        dw -1656,-686
        dw -1490,-996
        dw -1267,-1267
        dw -996,-1490
        dw -686,-1656
        dw -350,-1758
; Punta de la nave respecto a su centro: x, y
nosetab:
        db 0,-6
        db 1,-6
        db 2,-6
        db 3,-5
        db 4,-4
        db 5,-3
        db 6,-2
        db 6,-1
        db 6,0
        db 6,1
        db 6,2
        db 5,3
        db 4,4
        db 3,5
        db 2,6
        db 1,6
        db 0,6
        db -1,6
        db -2,6
        db -3,5
        db -4,4
        db -5,3
        db -6,2
        db -6,1
        db -6,0
        db -6,-1
        db -6,-2
        db -5,-3
        db -4,-4
        db -3,-5
        db -2,-6
        db -1,-6
; Nave: 32 direcciones de 16x16 (centro en 8,8)
shipspr:
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%10000000
        db %00000000,%10000000
        db %00000001,%01000000
        db %00000001,%01000000
        db %00000001,%01000000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000100,%00010000
        db %00000100,%10010000
        db %00000101,%01110000
        db %00001110,%00011000
        db %00001000,%00001000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%01000000
        db %00000000,%11000000
        db %00000000,%11000000
        db %00000001,%00100000
        db %00000001,%00100000
        db %00000010,%00100000
        db %00000100,%00100000
        db %00000100,%00100000
        db %00001001,%10100000
        db %00001110,%01010000
        db %00011000,%01010000
        db %00000000,%00110000
        db %00000000,%00010000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00100000
        db %00000000,%01100000
        db %00000000,%10100000
        db %00000001,%00100000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000100,%00100000
        db %00001000,%00100000
        db %00010111,%00100000
        db %00111000,%10100000
        db %00000000,%10100000
        db %00000000,%01100000
        db %00000000,%00100000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00010000
        db %00000000,%00110000
        db %00000000,%11010000
        db %00000001,%00100000
        db %00000010,%00100000
        db %00001100,%00100000
        db %00010000,%00100000
        db %00111111,%00100000
        db %00000001,%00100000
        db %00000000,%11000000
        db %00000000,%11000000
        db %00000000,%01000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00011000
        db %00000000,%01101000
        db %00000001,%10010000
        db %00000110,%00010000
        db %00011000,%00100000
        db %01110000,%00100000
        db %00001110,%01000000
        db %00000010,%01000000
        db %00000010,%10000000
        db %00000001,%10000000
        db %00000001,%00000000
        db %00000001,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00011100
        db %00000111,%11101000
        db %00111000,%00010000
        db %00001100,%00010000
        db %00000010,%00100000
        db %00000010,%01000000
        db %00000010,%10000000
        db %00000010,%10000000
        db %00000011,%00000000
        db %00000010,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00111111,%11111110
        db %00011000,%00000100
        db %00000100,%00001000
        db %00000010,%00010000
        db %00000010,%01100000
        db %00000010,%10000000
        db %00000101,%00000000
        db %00000110,%00000000
        db %00000100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00111000,%00000000
        db %00011111,%11100000
        db %00000100,%00011110
        db %00000010,%00001100
        db %00000010,%00110000
        db %00000100,%01000000
        db %00000101,%10000000
        db %00001110,%00000000
        db %00001000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00011000,%00000000
        db %00001111,%00000000
        db %00001000,%11000000
        db %00000100,%00111000
        db %00000010,%00000110
        db %00000100,%00111000
        db %00000100,%11000000
        db %00001111,%00000000
        db %00011000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00001000,%00000000
        db %00001110,%00000000
        db %00000101,%10000000
        db %00000100,%01000000
        db %00000010,%00110000
        db %00000010,%00001100
        db %00001100,%00001110
        db %00010011,%11110000
        db %00111100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000100,%00000000
        db %00000110,%00000000
        db %00000101,%00000000
        db %00000010,%10000000
        db %00000010,%01100000
        db %00000010,%00010000
        db %00001100,%00001000
        db %00010000,%00000100
        db %00111111,%11111110
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000010,%00000000
        db %00000011,%00000000
        db %00000010,%10000000
        db %00000010,%10000000
        db %00000010,%01000000
        db %00000110,%00100000
        db %00011000,%00010000
        db %00111000,%00010000
        db %00000111,%11101000
        db %00000000,%00011100
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000001,%00000000
        db %00000001,%00000000
        db %00000001,%10000000
        db %00000010,%10000000
        db %00000010,%01000000
        db %00001110,%01000000
        db %01110000,%00100000
        db %00011000,%00100000
        db %00000110,%00010000
        db %00000001,%10010000
        db %00000000,%01101000
        db %00000000,%00011000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%01000000
        db %00000000,%01000000
        db %00000000,%11000000
        db %00000000,%10100000
        db %00111111,%00100000
        db %00010000,%00100000
        db %00001100,%00100000
        db %00000010,%00100000
        db %00000001,%00100000
        db %00000000,%11010000
        db %00000000,%00110000
        db %00000000,%00010000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00100000
        db %00000000,%01100000
        db %00000000,%01100000
        db %00111000,%10100000
        db %00010111,%00100000
        db %00001000,%00100000
        db %00000100,%00100000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000001,%00100000
        db %00000000,%10100000
        db %00000000,%01100000
        db %00000000,%00100000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00010000
        db %00000000,%00110000
        db %00011000,%00110000
        db %00001110,%01100000
        db %00001001,%10100000
        db %00000100,%00100000
        db %00000100,%00100000
        db %00000010,%00100000
        db %00000001,%00100000
        db %00000001,%01000000
        db %00000000,%11000000
        db %00000000,%11000000
        db %00000000,%01000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00001000,%00001000
        db %00001100,%00111000
        db %00000111,%01010000
        db %00000100,%10010000
        db %00000100,%00010000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000001,%01000000
        db %00000001,%01000000
        db %00000001,%01000000
        db %00000000,%10000000
        db %00000000,%10000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000100,%00000000
        db %00000110,%00000000
        db %00000101,%00001100
        db %00000101,%00111000
        db %00000010,%11001000
        db %00000010,%00010000
        db %00000010,%00010000
        db %00000010,%00100000
        db %00000010,%01000000
        db %00000010,%01000000
        db %00000001,%10000000
        db %00000001,%10000000
        db %00000001,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000010,%00000000
        db %00000011,%00000000
        db %00000010,%10000000
        db %00000010,%10001110
        db %00000010,%01110100
        db %00000010,%00001000
        db %00000010,%00010000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000010,%01000000
        db %00000010,%10000000
        db %00000011,%00000000
        db %00000010,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000001,%00000000
        db %00000001,%10000000
        db %00000001,%10000000
        db %00000010,%01000000
        db %00000010,%01111110
        db %00000010,%00000100
        db %00000010,%00011000
        db %00000010,%00100000
        db %00000010,%01000000
        db %00000101,%10000000
        db %00000110,%00000000
        db %00000100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%01000000
        db %00000000,%01000000
        db %00000000,%11000000
        db %00000000,%10100000
        db %00000001,%00100000
        db %00000001,%00111000
        db %00000010,%00000111
        db %00000010,%00001100
        db %00000100,%00110000
        db %00000100,%11000000
        db %00001011,%00000000
        db %00001100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00100000
        db %00000000,%01100000
        db %00000000,%10100000
        db %00000000,%10100000
        db %00000001,%00100000
        db %00000010,%00100000
        db %00000100,%00011000
        db %00000100,%00001110
        db %00001011,%11110000
        db %00011100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00010000
        db %00000000,%00110000
        db %00000000,%01010000
        db %00000000,%10100000
        db %00000011,%00100000
        db %00000100,%00100000
        db %00001000,%00010000
        db %00010000,%00001100
        db %00111111,%11111110
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00001000
        db %00000000,%00111000
        db %00000000,%11010000
        db %00000001,%00010000
        db %00000110,%00100000
        db %00011000,%00100000
        db %00111100,%00010000
        db %00000011,%11111100
        db %00000000,%00001110
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00001100
        db %00000000,%01111000
        db %00000001,%10010000
        db %00001110,%00010000
        db %00110000,%00100000
        db %00001110,%00010000
        db %00000001,%10001000
        db %00000000,%01111000
        db %00000000,%00001100
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00011110
        db %00000111,%11100100
        db %00111000,%00011000
        db %00011000,%00100000
        db %00000110,%00100000
        db %00000001,%00010000
        db %00000000,%11010000
        db %00000000,%00111000
        db %00000000,%00001000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00111111,%11111110
        db %00010000,%00000100
        db %00001000,%00011000
        db %00000100,%00100000
        db %00000011,%00100000
        db %00000000,%10100000
        db %00000000,%01010000
        db %00000000,%00110000
        db %00000000,%00010000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00011100,%00000000
        db %00001011,%11110000
        db %00000100,%00001110
        db %00000100,%00001100
        db %00000010,%00110000
        db %00000001,%00100000
        db %00000000,%10100000
        db %00000000,%10100000
        db %00000000,%01100000
        db %00000000,%00100000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00001100,%00000000
        db %00001011,%00000000
        db %00000100,%11000000
        db %00000100,%00110000
        db %00000010,%00001100
        db %00000010,%00000111
        db %00000001,%00111000
        db %00000001,%00100000
        db %00000000,%10100000
        db %00000000,%11000000
        db %00000000,%01000000
        db %00000000,%01000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000100,%00000000
        db %00000110,%00000000
        db %00000101,%10000000
        db %00000010,%01000000
        db %00000010,%00100000
        db %00000010,%00011000
        db %00000010,%00000100
        db %00000010,%01111110
        db %00000010,%10000000
        db %00000001,%10000000
        db %00000001,%00000000
        db %00000001,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000010,%00000000
        db %00000011,%00000000
        db %00000010,%10000000
        db %00000010,%01000000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000010,%00010000
        db %00000010,%00001000
        db %00000010,%01110100
        db %00000010,%10001110
        db %00000011,%00000000
        db %00000011,%00000000
        db %00000010,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000001,%00000000
        db %00000001,%10000000
        db %00000001,%10000000
        db %00000001,%01000000
        db %00000010,%01000000
        db %00000010,%00100000
        db %00000010,%00010000
        db %00000010,%00010000
        db %00000010,%11001000
        db %00000011,%00111000
        db %00000110,%00001100
        db %00000110,%00000000
        db %00000100,%00000000
        db %00000000,%00000000
; Nave con la llama del motor
shipflm:
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%10000000
        db %00000000,%10000000
        db %00000001,%01000000
        db %00000001,%01000000
        db %00000001,%01000000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000100,%00010000
        db %00000100,%10010000
        db %00000101,%01110000
        db %00001110,%00111000
        db %00001001,%01001000
        db %00000001,%01000000
        db %00000000,%10000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%01000000
        db %00000000,%11000000
        db %00000000,%11000000
        db %00000001,%00100000
        db %00000001,%00100000
        db %00000010,%00100000
        db %00000100,%00100000
        db %00000100,%00100000
        db %00001001,%10100000
        db %00001110,%01010000
        db %00011010,%01010000
        db %00000001,%10110000
        db %00000001,%10010000
        db %00000001,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00100000
        db %00000000,%01100000
        db %00000000,%10100000
        db %00000001,%00100000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000100,%00100000
        db %00001000,%00100000
        db %00010111,%00100000
        db %00111100,%10100000
        db %00000100,%10100000
        db %00000101,%01100000
        db %00000110,%00100000
        db %00000100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00010000
        db %00000000,%00110000
        db %00000000,%11010000
        db %00000001,%00100000
        db %00000010,%00100000
        db %00001100,%00100000
        db %00010000,%00100000
        db %00111111,%00100000
        db %00000101,%00100000
        db %00001001,%11000000
        db %00001110,%11000000
        db %00001000,%01000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00011000
        db %00000000,%01101000
        db %00000001,%10010000
        db %00000110,%00010000
        db %00011000,%00100000
        db %01111000,%00100000
        db %00001110,%01000000
        db %00010010,%01000000
        db %00010111,%10000000
        db %00011001,%10000000
        db %00000001,%00000000
        db %00000001,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00011100
        db %00000111,%11101000
        db %00111000,%00010000
        db %00001100,%00010000
        db %00001010,%00100000
        db %00010010,%01000000
        db %00011110,%10000000
        db %00110010,%10000000
        db %00000011,%00000000
        db %00000010,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00111111,%11111110
        db %00011000,%00000100
        db %00001100,%00001000
        db %00010010,%00010000
        db %00100010,%01100000
        db %01111110,%10000000
        db %00000101,%00000000
        db %00000110,%00000000
        db %00000100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00111000,%00000000
        db %00011111,%11100000
        db %00001100,%00011110
        db %00110010,%00001100
        db %01100010,%00110000
        db %00011100,%01000000
        db %00000101,%10000000
        db %00001110,%00000000
        db %00001000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00011000,%00000000
        db %00001111,%00000000
        db %00001000,%11000000
        db %00110100,%00111000
        db %01000010,%00000110
        db %00110100,%00111000
        db %00001100,%11000000
        db %00001111,%00000000
        db %00011000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00001000,%00000000
        db %00001110,%00000000
        db %00000101,%10000000
        db %00001100,%01000000
        db %01110010,%00110000
        db %00110010,%00001100
        db %00001100,%00001110
        db %00010011,%11110000
        db %00111100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000100,%00000000
        db %00000110,%00000000
        db %00000101,%00000000
        db %01111110,%10000000
        db %00100010,%01100000
        db %00010010,%00010000
        db %00001100,%00001000
        db %00010000,%00000100
        db %00111111,%11111110
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000010,%00000000
        db %00000011,%00000000
        db %00111010,%10000000
        db %00010110,%10000000
        db %00010010,%01000000
        db %00001110,%00100000
        db %00011000,%00010000
        db %00111000,%00010000
        db %00000111,%11101000
        db %00000000,%00011100
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000001,%00000000
        db %00000001,%00000000
        db %00011101,%10000000
        db %00010011,%10000000
        db %00001010,%01000000
        db %00001110,%01000000
        db %01111000,%00100000
        db %00011000,%00100000
        db %00000110,%00010000
        db %00000001,%10010000
        db %00000000,%01101000
        db %00000000,%00011000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00001000,%01000000
        db %00001110,%01000000
        db %00000101,%11000000
        db %00000100,%10100000
        db %00111111,%00100000
        db %00010000,%00100000
        db %00001100,%00100000
        db %00000010,%00100000
        db %00000001,%00100000
        db %00000000,%11010000
        db %00000000,%00110000
        db %00000000,%00010000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000100,%00000000
        db %00000110,%00100000
        db %00000101,%01100000
        db %00000100,%11100000
        db %00111100,%10100000
        db %00010111,%00100000
        db %00001000,%00100000
        db %00000100,%00100000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000001,%00100000
        db %00000000,%10100000
        db %00000000,%01100000
        db %00000000,%00100000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000001,%00000000
        db %00000001,%10010000
        db %00000010,%10110000
        db %00011010,%01110000
        db %00001110,%01100000
        db %00001001,%10100000
        db %00000100,%00100000
        db %00000100,%00100000
        db %00000010,%00100000
        db %00000001,%00100000
        db %00000001,%01000000
        db %00000000,%11000000
        db %00000000,%11000000
        db %00000000,%01000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%10000000
        db %00000001,%01000000
        db %00001001,%01001000
        db %00001110,%00111000
        db %00000111,%01010000
        db %00000100,%10010000
        db %00000100,%00010000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000001,%01000000
        db %00000001,%01000000
        db %00000001,%01000000
        db %00000000,%10000000
        db %00000000,%10000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%01000000
        db %00000100,%11000000
        db %00000110,%11000000
        db %00000101,%00101100
        db %00000101,%00111000
        db %00000010,%11001000
        db %00000010,%00010000
        db %00000010,%00010000
        db %00000010,%00100000
        db %00000010,%01000000
        db %00000010,%01000000
        db %00000001,%10000000
        db %00000001,%10000000
        db %00000001,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00010000
        db %00000010,%00110000
        db %00000011,%01010000
        db %00000010,%10010000
        db %00000010,%10011110
        db %00000010,%01110100
        db %00000010,%00001000
        db %00000010,%00010000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000010,%01000000
        db %00000010,%10000000
        db %00000011,%00000000
        db %00000010,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000001,%00001000
        db %00000001,%10111000
        db %00000001,%11001000
        db %00000010,%01010000
        db %00000010,%01111110
        db %00000010,%00000100
        db %00000010,%00011000
        db %00000010,%00100000
        db %00000010,%01000000
        db %00000101,%10000000
        db %00000110,%00000000
        db %00000100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%01000000
        db %00000000,%01000000
        db %00000000,%11001100
        db %00000000,%11110100
        db %00000001,%00100100
        db %00000001,%00111000
        db %00000010,%00001111
        db %00000010,%00001100
        db %00000100,%00110000
        db %00000100,%11000000
        db %00001011,%00000000
        db %00001100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00100000
        db %00000000,%01100000
        db %00000000,%10100110
        db %00000000,%10111100
        db %00000001,%00100100
        db %00000010,%00101000
        db %00000100,%00011000
        db %00000100,%00001110
        db %00001011,%11110000
        db %00011100,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00010000
        db %00000000,%00110000
        db %00000000,%01010000
        db %00000000,%10111111
        db %00000011,%00100010
        db %00000100,%00100100
        db %00001000,%00011000
        db %00010000,%00001100
        db %00111111,%11111110
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00001000
        db %00000000,%00111000
        db %00000000,%11010000
        db %00000001,%00011100
        db %00000110,%00100011
        db %00011000,%00100110
        db %00111100,%00011000
        db %00000011,%11111100
        db %00000000,%00001110
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00001100
        db %00000000,%01111000
        db %00000001,%10011000
        db %00001110,%00010110
        db %00110000,%00100001
        db %00001110,%00010110
        db %00000001,%10001000
        db %00000000,%01111000
        db %00000000,%00001100
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00011110
        db %00000111,%11100100
        db %00111000,%00011000
        db %00011000,%00100110
        db %00000110,%00100111
        db %00000001,%00011000
        db %00000000,%11010000
        db %00000000,%00111000
        db %00000000,%00001000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00111111,%11111110
        db %00010000,%00000100
        db %00001000,%00011000
        db %00000100,%00100100
        db %00000011,%00100010
        db %00000000,%10111111
        db %00000000,%01010000
        db %00000000,%00110000
        db %00000000,%00010000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00011100,%00000000
        db %00001011,%11110000
        db %00000100,%00001110
        db %00000100,%00001100
        db %00000010,%00111000
        db %00000001,%00100100
        db %00000000,%10110100
        db %00000000,%10101110
        db %00000000,%01100000
        db %00000000,%00100000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00001100,%00000000
        db %00001011,%00000000
        db %00000100,%11000000
        db %00000100,%00110000
        db %00000010,%00001100
        db %00000010,%00001111
        db %00000001,%00111000
        db %00000001,%00101000
        db %00000000,%11100100
        db %00000000,%11011100
        db %00000000,%01000000
        db %00000000,%01000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000100,%00000000
        db %00000110,%00000000
        db %00000101,%10000000
        db %00000010,%01000000
        db %00000010,%00100000
        db %00000010,%00011000
        db %00000010,%00000100
        db %00000010,%01111110
        db %00000010,%10010000
        db %00000001,%11010000
        db %00000001,%00111000
        db %00000001,%00001000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000010,%00000000
        db %00000011,%00000000
        db %00000010,%10000000
        db %00000010,%01000000
        db %00000010,%00100000
        db %00000010,%00100000
        db %00000010,%00010000
        db %00000010,%00001000
        db %00000010,%01110100
        db %00000010,%10011110
        db %00000011,%10010000
        db %00000011,%01010000
        db %00000010,%00110000
        db %00000000,%00010000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000001,%00000000
        db %00000001,%10000000
        db %00000001,%10000000
        db %00000001,%01000000
        db %00000010,%01000000
        db %00000010,%00100000
        db %00000010,%00010000
        db %00000010,%00010000
        db %00000010,%11001000
        db %00000011,%00111000
        db %00000111,%00101100
        db %00000110,%10100000
        db %00000100,%11000000
        db %00000000,%01000000
; Rocas grandes 24x24, medianas 12x12, pequenas 8x8
rockl0:
        db %00000000,%00000000,%00000000
        db %00000000,%00000000,%00000000
        db %00000000,%11100000,%00000000
        db %00000111,%00010000,%00000000
        db %00000100,%00001000,%00000000
        db %00001000,%00000100,%00000000
        db %00001000,%00000010,%00000000
        db %00010000,%00000001,%10000000
        db %00010000,%00000000,%01111000
        db %00010000,%00000000,%00000110
        db %00100000,%00000000,%00000010
        db %00100000,%00000000,%00000100
        db %00100000,%00000000,%00000100
        db %01000000,%00000000,%00001000
        db %01000000,%00000000,%00001000
        db %00100000,%00000000,%00010000
        db %00010000,%00000000,%00100000
        db %00001000,%01111110,%00100000
        db %00000111,%10000001,%11000000
        db %00000000,%00000000,%00000000
        db %00000000,%00000000,%00000000
        db %00000000,%00000000,%00000000
        db %00000000,%00000000,%00000000
        db %00000000,%00000000,%00000000
rockl1:
        db %00000000,%00000000,%00000000
        db %00000000,%00011000,%00000000
        db %00000000,%01100100,%00000000
        db %00000000,%10000100,%00000000
        db %00000000,%10000010,%00000000
        db %00000001,%00000010,%00000000
        db %00000001,%00000001,%00111100
        db %00000001,%00000001,%11000100
        db %00000010,%00000000,%00000100
        db %00000010,%00000000,%00000100
        db %00000100,%00000000,%00000010
        db %00001000,%00000000,%00000010
        db %00010000,%00000000,%00000010
        db %00100000,%00000000,%00000010
        db %01000000,%00000000,%00000010
        db %00100000,%00000000,%00000100
        db %00010000,%00000000,%00001000
        db %00001000,%00000111,%11110000
        db %00000100,%00001000,%00000000
        db %00000011,%00010000,%00000000
        db %00000000,%10100000,%00000000
        db %00000000,%01000000,%00000000
        db %00000000,%00000000,%00000000
        db %00000000,%00000000,%00000000
rockl2:
        db %00000000,%00000000,%00000000
        db %00000000,%00011100,%00000000
        db %00000001,%11100011,%10000000
        db %00000110,%00000000,%01100000
        db %00001000,%00000000,%00100000
        db %00001000,%00000000,%00010000
        db %00010000,%00000000,%00010000
        db %00010000,%00000000,%00010000
        db %00100000,%00000000,%00010000
        db %00100000,%00000000,%00001000
        db %00100000,%00000000,%00001000
        db %00010000,%00000000,%00001000
        db %00010000,%00000000,%00001000
        db %00010000,%00000000,%00001000
        db %00010000,%00000000,%00000100
        db %00001000,%00000000,%00000100
        db %00001000,%00000000,%00000100
        db %00001000,%00000000,%00000100
        db %00000100,%00000000,%00011000
        db %00000010,%00000000,%01100000
        db %00000001,%00000011,%10000000
        db %00000000,%10011100,%00000000
        db %00000000,%01100000,%00000000
        db %00000000,%00000000,%00000000
rockm0:
        db %00000000,%00000000
        db %00001110,%00000000
        db %00110001,%11000000
        db %00100000,%00110000
        db %01000000,%00100000
        db %01000000,%00100000
        db %01000000,%01000000
        db %01000000,%01000000
        db %01000010,%01000000
        db %00101101,%10000000
        db %00010000,%10000000
        db %00000000,%00000000
rockm1:
        db %00000000,%00000000
        db %00011100,%00000000
        db %00010010,%00000000
        db %00100001,%10000000
        db %01000000,%01100000
        db %01000000,%00100000
        db %10000000,%00100000
        db %10000000,%00100000
        db %01100001,%11100000
        db %00011010,%00000000
        db %00000100,%00000000
        db %00000000,%00000000
rockm2:
        db %00000000,%00000000
        db %00000100,%00000000
        db %00000110,%00000000
        db %00011001,%10000000
        db %01100000,%01110000
        db %01000000,%00010000
        db %01000000,%00100000
        db %01000000,%00100000
        db %00101110,%01000000
        db %00110001,%10000000
        db %00000000,%00000000
        db %00000000,%00000000
rocks0:
        db %00011000
        db %00100100
        db %01000100
        db %10000011
        db %10000010
        db %01110010
        db %00001100
        db %00000100
rocks1:
        db %00011000
        db %00100110
        db %00100010
        db %01000010
        db %01000010
        db %10000010
        db %01101100
        db %00010000
rocks2:
        db %00000000
        db %00111100
        db %00100011
        db %01000001
        db %10000001
        db %01101110
        db %00010000
        db %00000000
; Platillos: grande 16x8 (centro 8,4) y pequeno 8x6 (centro 4,3)
saubig:
        db %00000011,%11000000
        db %00000100,%00100000
        db %00011111,%11111000
        db %01100000,%00000110
        db %11111111,%11111111
        db %01100000,%00000110
        db %00011111,%11111000
        db %00000000,%00000000
sausml:
        db %00011000,%00000000
        db %00100100,%00000000
        db %01111110,%00000000
        db %10000001,%00000000
        db %01111110,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
; Icono de vida
shipicon:
        db %00001000
        db %00001000
        db %00010100
        db %00010100
        db %00100100
        db %00101100
        db %01110110
        db %01000010
; ---- GEN END

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:  dw 1
score:  dw 0
nextlife: dw 0
saut:   dw 0
lurkt:  dw 0                    ; pasos seguidos con una o dos rocas (hasta LURK)
saux:   dw 0
sauy:   dw 0
sauvx:  dw 0
sauvy:  dw 0
sx:     dw 0
sy:     dw 0
svx:    dw 0
svy:    dw 0
hrtab:  dw 0
lives:  db 0
wave:   db 0
shipst: db 0                    ; 0 destruida, 1 en juego, 2 hiperespacio
sdir:   db 0
sdrawn: db 0
sdx:    db 0
sdy:    db 0
sfr:    db 0
deadt:  db 0
hypt:   db 0
thr:    db 0
keys:   db 0
pkeys:  db 0
tick:   db 0
lastf:  db 0
wdelay: db 0
gover:  db 0
saust:  db 0
sautype: db 0
saudist: db 0
saudrawn: db 0
saudx:  db 0
saudy:  db 0
saufire: db 0
sauvt:  db 0
adx:    db 0
ady:    db 0
kk:     db 0
hrr:    db 0
rhs:    db 0
sfxt:   db 0
sfxty:  db 0
hbint:  db 0
hbt:    db 0
hbdec:  db 0
hbn:    db 0
pk:     db 0
tmp:    db 0,0,0,0
xrow:   db 0
xcol:   db 0
xbase:  db 0
xk:     db 0

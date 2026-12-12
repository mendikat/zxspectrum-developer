; =====================================================================
;  RED MOON - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde REDMOON.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara la tabla de lineas de pantalla
;    49155  juega una partida completa; devuelve en BC los puntos / 10
;    49158  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;    49160  dibuja enemigos y etapas en la presentacion
;    49163  dibuja el motivo de la portada (figuras del juego)
;
;  La nave tiene tres etapas (I, II, III). Se empieza con la I; al
;  perderla entra la II y despues la III. Tras las oleadas 2 y 4 hay un
;  acoplamiento: la nave flota casi sin gravedad sobre la siguiente
;  etapa, el disparo la impulsa hacia arriba y hay que posarse alineado
;  y despacio antes de que acabe la cuenta atras. Las etapas quedan
;  apiladas y disparan juntas; el tiempo que sobra es la bonificacion.
;  Ciclo: orbes (que se parten en dos), orbes, acoplamiento, chips,
;  chips, acoplamiento, cangrejos, cangrejos, meteoritos; despues vuelve
;  a empezar, mas deprisa.
;
;  Pantalla: fila 0 marcador, filas 1-22 el espacio (176 lineas, y del
;  0 al 175), fila 23 etapas de reserva y oleada. La nave apilada ocupa
;  las filas 17-22 y cada etapa colorea sus dos filas.
;  Todo lo que se mueve se dibuja con XOR. El juego avanza a 25 pasos
;  por segundo; posiciones y velocidades en coma fija 8.8.
; =====================================================================

LTLO    EQU $F000       ; linea de pantalla de cada y del espacio (da la vuelta en 176)
PFY     EQU 176
ENEM    EQU $F200       ; enemigos: NEN x 16 bytes
NEN     EQU 8
SHOTS   EQU $F280       ; 5 disparos: on, x, y, dibujado
BOMBS   EQU $F2A0       ; NBOMB bombas: on, x, y, dibujada
NBOMB   EQU 6
STARS   EQU $F2C0       ; estrellas: x, y, velocidad, dibujada
NSTAR   EQU 16
PART    EQU $F300       ; restos de explosion (12 bytes)
NPART   EQU 24
ENBUF   EQU $F600       ; enemigo desplazado (16 x 3 = 48 bytes cada uno)
SHIPBUF EQU $F780       ; etapas de la nave desplazadas (48 bytes cada una)
BASEBUF EQU $F810       ; etapa que espera en el acoplamiento
TBUF    EQU $F840       ; presentacion

; Enemigo (IX): +0 activo, +1 tipo (0 orbe, 1 chip, 2 cangrejo, 3 meteorito,
; 4 medio orbe), +2/3 x (esquina), +4/5 y, +6/7 vx, +8/9 vy, +10 contador,
; +11 dibujado, +12 x +13 y donde se dibujo, +14 bit 0 fase (0 ronda,
; 1 picado) y bit 7 sentido de giro, +15 direccion (0-31)
; Punto (IX): +0 vida, +1/2 x, +3/4 y, +5/6 vx, +7/8 vy, +9 dibujado, +10 x +11 y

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
        db 104,1,5,8,$42
        db $00,$07,$F0,$00,$00,$00,$3F,$FE,$00,$00,$00,$FF,$FF,$80,$00,$01
        db $FF,$FF,$C0,$00,$07,$FF,$FF,$F0,$00,$0F,$FF,$EF,$F8,$00,$0F,$C7
        db $C7,$F8,$00,$1F,$83,$83,$FC,$00
        db 106,12,1,1,$45
        db $08
        db 106,14,3,6,$45
        db $00,$10,$00,$00,$10,$00,$00,$38,$00,$00,$6C,$00,$03,$EF,$80,$07
        db $EF,$C0
        db 108,18,1,1,$47
        db $08
        db 104,22,2,8,$43
        db $05,$A0,$12,$48,$4E,$72,$2C,$34,$1C,$38,$99,$99,$7B,$DE,$37,$EC
        db 108,26,1,1,$45
        db $08
        db 112,1,5,8,$42
        db $3F,$29,$C7,$FE,$00,$3E,$54,$EF,$FE,$00,$7E,$28,$FF,$BF,$00,$7E
        db $54,$FF,$1F,$00,$7F,$29,$FE,$0F,$00,$FF,$83,$FF,$1F,$80,$FB,$C7
        db $F8,$BF,$80,$F1,$FF,$E0,$3F,$80
        db 112,8,2,8,$43
        db $10,$08,$12,$48,$17,$E8,$1F,$F8,$7F,$FE,$EF,$F7,$E7,$E7,$FF,$FF
        db 112,14,3,8,$45
        db $06,$6C,$C0,$04,$6C,$40,$04,$38,$40,$00,$10,$00,$00,$38,$00,$00
        db $38,$00,$00,$FF,$00,$09,$81,$90
        db 112,22,2,8,$43
        db $37,$EC,$7B,$DE,$99,$99,$1C,$38,$2C,$34,$4E,$72,$12,$48,$05,$A0
        db 120,1,5,8,$42
        db $E0,$FF,$CA,$9F,$00,$F1,$FF,$D5,$5E,$80,$FB,$FF,$8A,$8D,$00,$FF
        db $FF,$95,$4A,$80,$7F,$8F,$8A,$85,$00,$7F,$07,$D5,$4A,$00,$7E,$23
        db $CA,$95,$00,$3E,$53,$E0,$2A,$00
        db 120,8,2,3,$43
        db $1F,$F8,$19,$98,$30,$0C
        db 120,14,3,8,$45
        db $0B,$A5,$D0,$0B,$A5,$D0,$0D,$A5,$B0,$0E,$81,$70,$0F,$7E,$F0,$06
        db $7E,$60,$00,$3C,$00,$00,$7E,$00
        db 120,28,2,8,$46
        db $0A,$50,$0A,$50,$0A,$50,$1F,$F8,$FC,$0F,$1D,$E8,$F1,$EF,$17,$E8
        db 128,1,5,8,$42
        db $3E,$23,$F8,$54,$00,$1F,$07,$FE,$A8,$00,$0F,$8F,$FD,$50,$00,$0F
        db $FF,$FA,$A8,$00,$07,$FF,$F5,$50,$00,$01,$FF,$EA,$80,$00,$00,$FF
        db $D5,$00,$00,$00,$3F,$AA,$00,$00
        db 128,14,3,8,$47
        db $00,$3C,$00,$01,$FF,$80,$0B,$00,$D0,$0B,$5A,$D0,$0B,$5A,$D0,$0D
        db $5A,$B0,$0E,$81,$70,$0F,$7E,$F0
        db 128,28,2,8,$46
        db $17,$E8,$F7,$8F,$17,$B8,$F0,$3F,$1F,$F8,$0A,$50,$0A,$50,$0A,$50
        db 136,1,5,1,$42
        db $00,$07,$50,$00,$00
        db 140,6,1,1,$47
        db $08
        db 136,14,3,8,$47
        db $0E,$FF,$70,$04,$FF,$20,$00,$7E,$00,$00,$DB,$00,$00,$FF,$00,$01
        db $5A,$80,$01,$24,$80,$02,$42,$40
        db 136,20,2,8,$43
        db $10,$08,$12,$48,$17,$E8,$1F,$F8,$7F,$FE,$EF,$F7,$E7,$E7,$FF,$FF
        db 140,25,1,1,$46
        db $80
        db 150,7,1,1,$47
        db $08
        db 146,12,1,1,$46
        db $80
        db 144,20,2,3,$43
        db $1F,$F8,$19,$98,$30,$0C
        db 148,30,1,1,$47
        db $08
        db 255
; ---- TITLEART END

; ---------------------------------------------------------------------
;  Preparacion y utilidades
; ---------------------------------------------------------------------
setup:  ld a,r
        ld l,a
        ld h,$3A
        ld (rseed),hl
        ld hl,LTLO              ; linea de pantalla 8 + (y mod 176)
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
        cp 184
        jr nz,ml2
        ld c,8
ml2:    inc l
        jr nz,ml1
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

absa:   or a
        ret p
        neg
        ret

; HL = y (8.8) + DE, dando la vuelta en 176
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

mul16k: ld hl,0
        ld a,(kk)
        ld b,a
mk1:    add hl,de
        djnz mk1
        ret

; DE = velocidad -> HL = +DE o -DE, hacia la nave
towardx: ld a,(ix+3)
        ld c,a
        ld a,(shipx)
        cp c
        ld h,d
        ld l,e
        ret nc
        ld hl,0
        or a
        sbc hl,de
        ret

; ---------------------------------------------------------------------
;  Dibujo con XOR
; ---------------------------------------------------------------------
; DE = datos, B = filas, C = bytes por fila, H = y, L = columna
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

; HL = dibujo de 16 de ancho, DE = bufer, B = filas: lo desplaza a (ox) y lo dibuja en (ox, oy)
objdraw: push de
        push bc
        ld a,(ox)
        and 7
        ld c,a
        call shift16
        pop bc
        pop de
; DE = bufer ya desplazado, B = filas: lo invierte en (ox, oy)
objxor: ld c,3
        ld a,(ox)
        rrca
        rrca
        rrca
        and 31
        ld l,a
        ld a,(oy)
        ld h,a
        jp xspr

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
;  Texto y marcador
; ---------------------------------------------------------------------
; A = caracter, B = fila, C = columna (avanza C)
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
        ld a,b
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

drawscore: ld hl,(score)
        ld bc,1
        call pnum5
        ld a,'0'
        jp printat
drawhi: ld hl,(hiscore)
        ld bc,13
        call pnum5
        ld a,'0'
        jp printat

; Etapas de reserva en la fila 23
drawresv: ld bc,23*256+0
        ld hl,txt1
        ld a,(resv)
        rra
        call drawr
        ld bc,23*256+2
        ld hl,txt2
        ld a,(resv)
        rra
        rra
        call drawr
        ld bc,23*256+5
        ld hl,txt3
        ld a,(resv)
        rra
        rra
        rra
drawr:  jp c,prints
drr1:   ld a,(hl)
        or a
        ret z
        ld a,' '
        call printat
        inc hl
        jr drr1

drawwave: ld hl,txtwave
        ld bc,23*256+23
        call prints
        ld a,(wavenum)
        jp print2

; A = puntos / 10
addscore: ld e,a
        ld d,0
        ld hl,(score)
        add hl,de
        ld (score),hl
        call drawscore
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
;  Colores: filas 1-22 del color de la oleada; cada etapa colorea sus filas
; ---------------------------------------------------------------------
; A = fila, C = atributo
setrow: ld e,a
        ld d,0
        ld hl,rowattr
        add hl,de
        ld (hl),c
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,$5800
        add hl,de
        ld b,32
sr1:    ld (hl),c
        inc hl
        djnz sr1
        ret

; Marcador en colores: filas 0 y 23
hudcol: ld hl,$5800
        ld de,hudtab
        call hc1
        ld hl,$5800+23*32
hc1:    ld a,(de)
        inc de
        or a
        ret z
        ld b,a
        ld a,(de)
        inc de
hc2:    ld (hl),a
        inc hl
        djnz hc2
        jr hc1

colours: ld a,(wseq)
        ld hl,encol
        call tabidx
        ld c,a
        ld a,1
co1:    push af
        push bc
        call setrow
        pop bc
        pop af
        inc a
        cp 23
        jr nz,co1
        ld a,(nstk)
co2:    or a
        ret z
        dec a
        ld (sk),a
        ld e,a
        ld d,0
        ld hl,stk
        add hl,de
        ld a,(hl)
        ld hl,stagecol-1
        call tabidx
        ld (cattr),a
        ld a,(sk)
        call skoff
        ld b,a
        ld a,(shipy)
        sub b
        ld b,a
        add a,11
        rrca
        rrca
        rrca
        and 31
        inc a
        ld (clast),a
        ld a,b
        rrca
        rrca
        rrca
        and 31
        inc a
co3:    push af
        ld a,(cattr)
        ld c,a
        pop af
        push af
        call setrow
        pop af
        ld hl,clast
        cp (hl)
        inc a
        jr c,co3
        ld a,(sk)
        jr co2

; A = posicion en la pila -> A = pixeles que sube sobre la de abajo
skoff:  ld b,a
        ld c,0
        ld hl,stk+1
sko1:   ld a,b
        or a
        ld a,c
        ret z
        ld a,(hl)
        inc hl
        push hl
        ld hl,stkh-1
        call tabidx
        pop hl
        add a,c
        ld c,a
        dec b
        jr sko1

; C = etapas de la pila como bits
stkmask: ld a,(nstk)
        ld b,a
        ld hl,stk
        ld c,0
smk1:   ld a,b
        or a
        ret z
        ld a,(hl)
        inc hl
        push hl
        ld hl,bittab-1
        call tabidx
        pop hl
        or c
        ld c,a
        dec b
        jr smk1

; A = etapas como bits: rehace la pila con la III abajo y la I arriba
stkbuild: ld c,a
        ld hl,stk
        ld b,0
        ld e,3
sbd1:   push hl
        ld a,e
        ld hl,bittab-1
        call tabidx
        pop hl
        and c
        jr z,sbd2
        ld (hl),e
        inc hl
        inc b
sbd2:   dec e
        jr nz,sbd1
        ld a,b
        ld (nstk),a
        ret

; ---------------------------------------------------------------------
;  Nave apilada: stk[0] es la etapa de abajo
; ---------------------------------------------------------------------
; A = etapa (1-3 con llama, 4-6 sin llama) -> HL = su dibujo
stagesrc: dec a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,stagespr
        add hl,de
        ret

; (sk) = posicion en la pila -> (ox), (oy) y DE = su bufer
skpos:  ld a,(shipdx)
        ld (ox),a
        ld a,(sk)
        call skoff
        ld c,a
        ld a,(shipdy)
        sub c
        ld (oy),a
        ld a,(sk)
        add a,a
        ld l,a
        ld h,0
        ld de,shipbufs
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret

stackdraw: ld a,(shipx)
        ld (shipdx),a
        ld a,(shipy)
        ld (shipdy),a
        ld a,1
        ld (shipdrawn),a
        xor a
        ld (sk),a
sd1:    ld a,(sk)
        ld hl,nstk
        cp (hl)
        ret nc
        ld e,a
        ld d,0
        ld hl,stk
        add hl,de
        ld a,(sk)
        or a
        ld a,(hl)
        jr z,sd2
        add a,3                 ; solo la etapa de abajo lleva llama
sd2:    call stagesrc
        push hl
        call skpos
        pop hl
        ld b,16
        call objdraw
        ld hl,sk
        inc (hl)
        jr sd1

stackerase: ld a,(shipdrawn)
        or a
        ret z
        xor a
        ld (shipdrawn),a
        ld (sk),a
se1:    ld a,(sk)
        ld hl,nstk
        cp (hl)
        ret nc
        call skpos
        ld b,16
        call objxor
        ld hl,sk
        inc (hl)
        jr se1

; A = posicion en la pila de la etapa destruida
stagelost: push af
        call stackerase
        pop af
        push af
        call skoff
        ld c,a
        ld a,(shipy)
        sub c
        add a,6
        ld d,a
        ld a,(shipx)
        add a,8
        ld e,a
        ld b,16
        call spawnpts
        ld a,3
        call sfxstart
        pop af
        ld e,a
        ld d,0
        ld hl,stk
        add hl,de
        ld d,h
        ld e,l
        inc hl
        ld bc,2
        ldir
        ld hl,nstk
        dec (hl)
        call colours
        ld a,(nstk)
        or a
        jp nz,stackdraw
        ld a,50
        ld (deadt),a
        ret

; Etapa de reserva mas pequena -> A
lowres: ld a,(resv)
        ld b,1
lr1:    rra
        jr c,lr2
        inc b
        jr lr1
lr2:    ld a,b
        ret

; Quita la etapa (basestg) de la reserva
clrresv: ld a,(basestg)
        ld b,a
        ld c,1
cl1:    dec b
        jr z,cl2
        sla c
        jr cl1
cl2:    ld a,c
        cpl
        ld hl,resv
        and (hl)
        ld (hl),a
        jp drawresv

; Mueve la nave y dispara
shipctl: ld a,(nstk)
        or a
        ret z
        ld a,(keys)
        ld c,a
        ld a,(shipx)
        bit 0,c
        jr z,sc1
        sub 3
        jr nc,sc1
        xor a
sc1:    bit 1,c
        jr z,sc2
        add a,3
        cp 241
        jr c,sc2
        ld a,240
sc2:    ld hl,shipx
        cp (hl)
        jr z,sc3
        push af
        call stackerase
        pop af
        ld (shipx),a
        call stackdraw
sc3:    ld a,(keys)
        bit 2,a
        ret z
; Cada etapa dispara por sus caniones si sus balas ya han acabado
        xor a
        ld (sk),a
fi1:    ld a,(sk)
        ld hl,nstk
        cp (hl)
        ret nc
        call skoff
        ld c,a
        ld a,(shipy)
        sub c
        sub 4
        ld (fy),a
        ld a,(sk)
        ld e,a
        ld d,0
        ld hl,stk
        add hl,de
        ld a,(hl)
        dec a
        add a,a
        add a,a
        ld e,a
        ld hl,shottab
        add hl,de
        call fireone
        inc hl
        inc hl
        call fireone
        ld hl,sk
        inc (hl)
        jr fi1
; HL -> hueco, desplazamiento
fireone: ld a,(hl)
        cp 255
        ret z
        push hl
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,SHOTS
        add hl,de
        ld a,(hl)
        or a
        jr nz,fo9
        ld (hl),1
        inc hl
        ex de,hl
        pop hl
        push hl
        inc hl
        ld a,(shipx)
        add a,(hl)
        ld (de),a
        inc de
        ld a,(fy)
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld a,1
        call sfxstart
fo9:    pop hl
        ret

; ---------------------------------------------------------------------
;  Disparos y bombas (lineas verticales de 4 y 3 pixeles)
; ---------------------------------------------------------------------
shot4:  ld b,4
shotn:  ld e,(ix+1)
        ld d,(ix+2)
s4a:    push bc
        push de
        call plot
        pop de
        pop bc
        inc d
        djnz s4a
        ret
bomb3:  ld b,3                  ; bomba: dos pixeles de ancho
        call shotn
        ld b,3
        ld a,(ix+1)
        xor 1
        ld e,a
        ld d,(ix+2)
        jr s4a

shotsupd: ld ix,SHOTS
        ld b,5
so1:    push bc
        ld a,(ix+0)
        or a
        call nz,shotone
        pop bc
        inc ix
        inc ix
        inc ix
        inc ix
        djnz so1
        ret
shotone: ld a,(ix+3)
        or a
        jr z,soo1
        call shot4
        xor a
        call bpaint
soo1:   ld (ix+3),0
        ld a,(ix+2)
        sub 8
        jr c,shoff
        ld (ix+2),a
        call shothit
        jr c,shoff
        call shot4
        ld a,$47                ; disparos en blanco
        call bpaint
        ld (ix+3),1
        ret

; Colorea las celdas del disparo o bomba IX con A (0 = vuelve al color de la fila)
bpaint: ld (bcol),a
        ld a,(ix+2)
        call bprow
        ld a,(ix+2)
        add a,3
bprow:  rrca
        rrca
        rrca
        and 31
        inc a
        ld c,a
        ld a,(bcol)
        or a
        jr nz,bp1
        ld hl,rowattr
        ld a,c
        call tabidx
bp1:    ld b,a
        ld l,c
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(ix+1)
        rrca
        rrca
        rrca
        and 31
        or l
        ld l,a
        ld de,$5800
        add hl,de
        ld (hl),b
        ret
shoff:  ld (ix+0),0
        ret

; Disparo IX contra los enemigos -> acarreo si ha dado en alguno
shothit: ld a,(ix+1)
        ld (hx),a
        ld a,(ix+2)
        ld (hy),a
        push ix
        ld ix,ENEM
        ld b,NEN
sh3:    ld a,(ix+0)
        or a
        jr z,sh4
        ld a,(hx)
        sub (ix+3)
        dec a
        cp 14
        jr nc,sh4
        ld a,(hy)
        sub (ix+5)
        add a,3
        cp 19
        jr nc,sh4
        call enhit
        pop ix
        scf
        ret
sh4:    ld de,16
        add ix,de
        djnz sh3
        pop ix
        or a
        ret

bombsupd: ld ix,BOMBS
        ld b,NBOMB
bo1:    push bc
        ld a,(ix+0)
        or a
        call nz,bombone
        pop bc
        inc ix
        inc ix
        inc ix
        inc ix
        djnz bo1
        ret
bombone: ld a,(ix+3)
        or a
        jr z,bmo1
        call bomb3
        xor a
        call bpaint
bmo1:   ld (ix+3),0
        ld a,(ix+2)
        add a,5
        cp PFY-3
        jr nc,bmoff
        ld (ix+2),a
        call bombhit
        jr c,bmoff
        call bomb3
        ld a,$42                ; bombas en rojo
        call bpaint
        ld (ix+3),1
        ret
bmoff:  ld (ix+0),0
        ret

; Bomba IX contra las etapas
bombhit: ld a,(nstk)
        or a
        ret z
        xor a
        ld (sk),a
bh1:    ld a,(sk)
        ld hl,nstk
        cp (hl)
        jr nc,bh9
        call skoff
        ld c,a
        ld a,(shipy)
        sub c
        ld c,a
        ld a,(ix+2)
        add a,2
        sub c
        cp 16
        jr nc,bh2
        ld a,(shipx)
        ld c,a
        ld a,(ix+1)
        sub c
        sub 2
        cp 12
        jr nc,bh2
        ld a,(sk)
        call stagelost
        scf
        ret
bh2:    ld hl,sk
        inc (hl)
        jr bh1
bh9:    or a
        ret

; Enemigo IX suelta una bomba
bombdrop: ld a,(ix+5)
        cp 120
        ret nc
        ld hl,BOMBS
        ld b,NBOMB
bd1:    ld a,(hl)
        or a
        jr z,bd2
        inc hl
        inc hl
        inc hl
        inc hl
        djnz bd1
        ret
bd2:    ld (hl),1
        inc hl
        ld a,(ix+3)
        add a,7
        ld (hl),a
        inc hl
        ld a,(ix+5)
        add a,16
        ld (hl),a
        inc hl
        ld (hl),0
        ret

; ---------------------------------------------------------------------
;  Restos de explosion
; ---------------------------------------------------------------------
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

; E = x, D = y, B = cuantos
spawnpts: ld a,d
        cp PFY
        jr c,sp0
        sub PFY
        ld d,a
sp0:    push ix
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
;  Estrellas que caen
; ---------------------------------------------------------------------
starinit: ld hl,STARS
        ld b,NSTAR
si1:    call rnd
        ld (hl),a
        inc hl
        call rnd
        and 127
        ld c,a
        call rnd
        and 31
        add a,c
        ld (hl),a
        inc hl
        call rnd
        and 3
        inc a
        ld (hl),a
        inc hl
        ld (hl),0
        inc hl
        djnz si1
        ret

starsupd: ld hl,STARS
        ld b,NSTAR
st1:    push bc
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        or a
        jr z,st2
        push hl
        push de
        push bc
        call plot
        pop bc
        pop de
        pop hl
st2:    ld a,d
        add a,c
        cp PFY
        jr c,st3
        sub PFY
st3:    ld d,a
        ld (hl),1
        dec hl
        dec hl
        ld (hl),d
        call plot
        pop hl
        inc hl
        inc hl
        inc hl
        inc hl
        pop bc
        djnz st1
        ret

starsclear: ld hl,STARS
        ld b,NSTAR
sc5:    push bc
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        inc hl
        ld a,(hl)
        or a
        jr z,sc6
        ld (hl),0
        call plot
sc6:    pop hl
        inc hl
        inc hl
        inc hl
        inc hl
        pop bc
        djnz sc5
        ret

; Borra enemigos, disparos, bombas, restos y estrellas
clearfield: ld ix,ENEM
        ld b,NEN
cf1:    push bc
        call enerase
        ld (ix+0),0
        pop bc
        ld de,16
        add ix,de
        djnz cf1
        ld ix,SHOTS
        ld b,5
cf2:    push bc
        ld a,(ix+3)
        or a
        call nz,shot4
        ld (ix+0),0
        ld (ix+3),0
        pop bc
        inc ix
        inc ix
        inc ix
        inc ix
        djnz cf2
        ld ix,BOMBS
        ld b,NBOMB
cf3:    push bc
        ld a,(ix+3)
        or a
        call nz,bomb3
        ld (ix+0),0
        ld (ix+3),0
        pop bc
        inc ix
        inc ix
        inc ix
        inc ix
        djnz cf3
        ld ix,PART
        ld b,NPART
cf4:    push bc
        call ptkill
        pop bc
        ld de,12
        add ix,de
        djnz cf4
        jp starsclear

; ---------------------------------------------------------------------
;  Enemigos
; ---------------------------------------------------------------------
; IX -> DE = su bufer
enbufde: push ix
        pop hl
        ld a,l
        rrca
        rrca
        rrca
        and $1E
        ld l,a
        ld h,0
        ld de,enbufs
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret

endraw: ld a,(ix+3)
        ld (ix+12),a
        ld (ox),a
        ld a,(ix+5)
        ld (ix+13),a
        ld (oy),a
        ld a,(tick)
        rrca
        rrca
        and 1
        ld c,a
        ld a,(ix+1)
        add a,a
        add a,c
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,enspr
        add hl,de
        push hl
        call enbufde
        pop hl
        ld b,16
        call objdraw
        ld (ix+11),1
        ret

enerase: ld a,(ix+11)
        or a
        ret z
        ld (ix+11),0
        ld a,(ix+12)
        ld (ox),a
        ld a,(ix+13)
        ld (oy),a
        call enbufde
        ld b,16
        jp objxor

enkill: call enerase
        ld (ix+0),0
        ld a,(ix+3)
        add a,8
        ld e,a
        ld a,(ix+5)
        add a,8
        ld d,a
        ld b,8
        call spawnpts
        ld a,(ix+1)
        ld hl,enpts
        call tabidx
        call addscore
        ld a,(ix+1)
        cp 4
        jr z,ek1                ; las mitades no cuentan: el orbe ya conto
        ld hl,killed
        inc (hl)
ek1:    ld a,2
        jp sfxstart

; Disparo contra el enemigo IX: el meteorito resiste, el orbe se parte
enhit:  ld a,(ix+1)
        cp 3
        ret z
        or a
        jp nz,enkill
        call enerase
        ld a,3
        call addscore
        ld hl,killed
        inc (hl)
        ld a,2
        call sfxstart
        ld a,(ix+3)
        add a,8
        ld e,a
        ld a,(ix+5)
        add a,8
        ld d,a
        ld b,5
        call spawnpts
        ld (ix+1),4             ; queda una mitad aqui...
        ld (ix+10),48
        ld (ix+14),0
        ld hl,ENEM
        ld de,16
        ld b,NEN
eh1:    ld a,(hl)
        or a
        jr z,eh2
        add hl,de
        djnz eh1
        ret
eh2:    push hl                 ; ...y la otra sale al reves, girando al otro lado
        ex de,hl
        push ix
        pop hl
        ld bc,16
        ldir
        pop hl
        ld de,14
        add hl,de
        ld (hl),$80
        inc hl
        ld a,(ix+15)
        add a,16
        and 31
        ld (hl),a
        ret

countact: ld hl,ENEM
        ld de,16
        ld b,NEN
        ld c,0
ca1:    ld a,(hl)
        or a
        jr z,ca2
        inc c
ca2:    add hl,de
        djnz ca1
        ld a,c
        ret

; Aparece un enemigo arriba cada medio segundo si hay sitio
enspawn: ld a,(nstk)
        or a
        ret z
        ld hl,spawnt
        dec (hl)
        ret nz
        ld (hl),12
        ld a,(wtype)
        cp 3
        jr z,es1
        ld a,(spawned)
        cp 16
        ret nc
es1:    call countact
        ld hl,maxact
        cp (hl)
        ret nc
        ld ix,ENEM
        ld b,NEN
es2:    ld a,(ix+0)
        or a
        jr z,es3
        ld de,16
        add ix,de
        djnz es2
        ret
es3:    ld (ix+0),1
        ld a,(wtype)
        ld (ix+1),a
        ld (ix+11),0
        ld (ix+14),0
        call rnd
        and 127
        ld b,a
        call rnd
        and 63
        add a,b
        add a,24
        ld (ix+3),a
        ld (ix+2),0
        ld (ix+5),0
        ld (ix+4),0
        call enreset
        ld hl,spawned
        inc (hl)
        ret

; Velocidad y contadores iniciales segun el tipo
enreset: call rnd
        and 31
        ld (ix+15),a
        call rnd
        and $80
        ld (ix+14),a            ; sentido de giro al azar, fase 0
        ld a,(ix+1)
        cp 4
        jr nz,er0
        ld (ix+10),48           ; medio orbe: espiral que se abre
        ret
er0:    or a
        jr nz,er1
        call rnd                ; orbe: unas cuantas vueltas antes de lanzarse
        and 31
        add a,40
        ld (ix+10),a
        ret
er1:    ld (ix+14),0
        cp 1
        jr nz,er2
        ld (ix+10),1            ; mosca: decide enseguida
        ld (ix+6),0
        ld (ix+7),0
        ld (ix+8),0
        ld (ix+9),1
        ret
er2:    cp 2
        jr nz,er3
        call rnd                ; rombo: gira unas vueltas
        and 31
        ld (ix+15),a
        call rnd
        and 31
        add a,30
        ld (ix+10),a
        ret
er3:    call rnd                ; meteorito: cae recto
        and 127
        sub 64
        ld l,a
        rla
        sbc a,a
        ld h,a
        ld (ix+6),l
        ld (ix+7),h
        call rnd
        ld l,a
        ld h,1
        ld a,(lvl)
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld de,128
        add hl,de
        ld (ix+8),l
        ld (ix+9),h
        ret

enemiesupd: call enspawn
        ld ix,ENEM
        ld b,NEN
eu1:    push bc
        ld a,(ix+0)
        or a
        call nz,enone
        pop bc
        ld de,16
        add ix,de
        djnz eu1
        ret

enone:  call enerase
        ld a,(ix+1)
        cp 2
        jr nc,eo1               ; cangrejo y meteorito no; los demas disparan a veces
        call rnd
        and 63
        call z,bombdrop
        ld a,(ix+1)
        cp 4
        jr z,beh4
eo1:    ld a,(ix+1)
        or a
        jr z,beh0
        cp 4
        jr z,beh4
        cp 1
        jp z,beh1
        cp 2
        jp z,beh2
        jp enmove

; Orbe: baja haciendo bucles hacia la nave y al final se lanza en picado
beh0:   bit 0,(ix+14)
        jp nz,enmove
        call spin
        ld a,7
        call angvel
        ld de,64
        call towardx
        ld e,(ix+6)
        ld d,(ix+7)
        add hl,de
        ld (ix+6),l
        ld (ix+7),h
        ld de,72
        call addvy
        dec (ix+10)
        jp nz,enmove
endive: set 0,(ix+14)
        ld de,320
        call towardx
        ld (ix+6),l
        ld (ix+7),h
        call lvlspeed
        ld de,640
        add hl,de
        ld (ix+8),l
        ld (ix+9),h
        jp enmove

; Medio orbe: gira en una espiral que se va abriendo y luego se lanza
beh4:   bit 0,(ix+14)
        jp nz,enmove
        call spin
        ld a,(ix+10)
        rrca
        rrca
        and 15
        ld b,a
        ld a,14
        sub b                   ; radio de 2 a 14
        call angvel
        ld de,40
        call addvy
        dec (ix+10)
        jp nz,enmove
        jr endive

; Gira la direccion (ix+15) un paso en su sentido
spin:   ld a,(ix+15)
        bit 7,(ix+14)
        jr z,spn1
        dec a
        dec a
spn1:   inc a
        and 31
        ld (ix+15),a
        ret

; A = rapidez (1-15): velocidad = direccion (ix+15) * A
angvel: ld (kk),a
        ld a,(ix+15)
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
        call mul16k
        ld (ix+6),l
        ld (ix+7),h
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        call mul16k
        ld (ix+8),l
        ld (ix+9),h
        ret

; vy += DE
addvy:  ld l,(ix+8)
        ld h,(ix+9)
        add hl,de
        ld (ix+8),l
        ld (ix+9),h
        ret

; Mosca: cambia de rumbo a menudo, casi siempre hacia la nave
beh1:   dec (ix+10)
        jp nz,enmove
        call rnd
        and 7
        add a,5
        ld (ix+10),a
        call rnd
        and 3
        add a,a
        ld l,a
        ld h,0
        ld de,mvx
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        call towardx
        call rnd
        and 3
        jr nz,b1a
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
b1a:    ld (ix+6),l
        ld (ix+7),h
        call rnd
        and 3
        add a,a
        ld l,a
        ld h,0
        ld de,mvy
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        call lvlspeed
        add hl,de
        ld (ix+8),l
        ld (ix+9),h
        jp enmove

; Rombo: gira en circulos soltando bombas y luego baja en picado
beh2:   ld a,(ix+14)
        or a
        jp nz,enmove
        ld a,(ix+15)
        inc a
        and 31
        ld (ix+15),a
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
        ld a,8
        ld (kk),a
        call mul16k
        ld (ix+6),l
        ld (ix+7),h
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        call mul16k
        ld de,40
        add hl,de
        ld (ix+8),l
        ld (ix+9),h
        call rnd
        and 31
        call z,bombdrop
        dec (ix+10)
        jp nz,enmove
        ld (ix+14),1
        ld de,256
        call towardx
        ld (ix+6),l
        ld (ix+7),h
        call lvlspeed
        ld de,768
        add hl,de
        ld (ix+8),l
        ld (ix+9),h
        jp enmove

; HL = nivel * 64
lvlspeed: ld a,(lvl)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ret

; Mueve el enemigo IX: rebota en los lados, no sube por arriba y al
; salir por abajo vuelve a aparecer arriba (el meteorito desaparece)
enmove: ld l,(ix+2)
        ld h,(ix+3)
        ld e,(ix+6)
        ld d,(ix+7)
        add hl,de
        ld a,h
        cp 240
        jr c,em1
        bit 7,d
        ld hl,0
        jr nz,em0
        ld hl,239*256
em0:    push hl
        ld hl,0
        or a
        sbc hl,de
        ld (ix+6),l
        ld (ix+7),h
        pop hl
em1:    ld (ix+2),l
        ld (ix+3),h
        ld l,(ix+4)
        ld h,(ix+5)
        ld e,(ix+8)
        ld d,(ix+9)
        add hl,de
        bit 7,d
        jr z,em3
        ld a,h
        cp 200
        jr c,em4
        ld hl,0
        ld (ix+8),128
        ld (ix+9),0
        jr em4
em3:    ld a,h
        cp PFY-16
        jr c,em4
        ld a,(ix+1)
        cp 3
        jr nz,em3b
        ld (ix+0),0             ; meteorito esquivado: 250 puntos
        ld a,25
        jp addscore
em3b:   call enreset
        ld hl,0
em4:    ld (ix+4),l
        ld (ix+5),h
        call encollide
        ld a,(ix+0)
        or a
        ret z
        jp endraw

; Enemigo IX contra las etapas de la nave
encollide: ld a,(nstk)
        or a
        ret z
        xor a
        ld (sk),a
ec1:    ld a,(sk)
        ld hl,nstk
        cp (hl)
        ret nc
        call skoff
        ld c,a
        ld a,(shipy)
        sub c
        ld c,a
        ld a,(ix+5)
        sub c
        call absa
        cp 12
        jr nc,ec2
        ld a,(ix+3)
        ld c,a
        ld a,(shipx)
        sub c
        call absa
        cp 12
        jr nc,ec2
        ld a,(sk)
        push af
        ld a,(ix+1)
        cp 3
        jr z,ec1b
        call enkill
        jr ec1c
ec1b:   call enerase
        ld (ix+0),0
ec1c:   pop af
        jp stagelost
ec2:    ld hl,sk
        inc (hl)
        jr ec1

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   ld hl,0
        ld (score),hl
        ld a,%110
        ld (resv),a
        ld a,1
        ld (stk),a
        ld (nstk),a
        xor a
        ld (wseq),a
        ld (lvl),a
        ld (wavenum),a
        ld (wtype),a
        ld (deadt),a
        ld (sfxt),a
        ld (shipdrawn),a
        ld (quit),a
        ld (lvlnum),a
        ld hl,ENEM
        ld de,ENEM+1
        ld bc,PART+NPART*12-ENEM-1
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
        call hudcol
        call drawscore
        call drawhi
        call drawresv
        call starinit
        ld a,120
        ld (shipx),a
        ld a,160
        ld (shipy),a
        call colours
        call stackdraw
        ld a,(23672)
        ld (lastf),a
        call lvlintro
gw:     ld a,(wseq)
        ld e,a
        ld d,0
        ld hl,wseqtab
        add hl,de
        ld a,(hl)
        cp 4
        jr nz,gw1
        call docking
        ld a,(quit)
        or a
        jr nz,gend
        call nextseq
        jr gw
gw1:    call wavebegin
gl:     call waittick
        ld hl,tick
        inc (hl)
        call readkeys
        ld (keys),a
        bit 5,a
        jr nz,gend
        call shipctl
        call shotsupd
        call enemiesupd
        call bombsupd
        call starsupd
        call partupd
        call sound
        ld a,(nstk)
        or a
        jr nz,gl3
        ld hl,deadt             ; sin nave: espera y entra la siguiente etapa
        dec (hl)
        jr nz,gl
        ld a,(resv)
        or a
        jr z,gend
        call respawn
        jr gl
gl3:    call waveover
        jr nc,gl
        call nextseq
        jr gw
gend:   xor a
        out ($FE),a
        ld bc,(score)
        ret

nextseq: ld a,(wseq)
        inc a
        cp 9
        jr c,ns1
        call lvlend
        ld hl,lvl
        ld a,(hl)
        cp 4
        jr nc,ns0
        inc (hl)
ns0:    xor a
ns1:    ld (wseq),a
        ret

; Fin de nivel: la nave despega hacia arriba y se felicita al jugador
lvlend: call clearfield
        call cyanfld
le1:    call waittick
        ld hl,tick
        inc (hl)
        call starsupd
        call starsupd
        call stackerase
        ld a,(shipy)
        sub 2
        ld (shipy),a
        call stackdraw
        ld b,15
        call noise
        ld a,(nstk)
        dec a
        call skoff
        ld b,a
        ld a,(shipy)
        sub b
        cp 6
        jr nc,le1
        call stackerase
        call starsclear
        ld hl,lvlnum
        inc (hl)
        ld hl,txtcongr
        ld bc,8*256+10
        call prints
        ld hl,txtlevel
        ld bc,10*256+8
        call prints
        ld a,(lvlnum)
        call print2
        ld hl,txtpassed
        call prints
        ld hl,melody
le2:    ld a,(hl)
        or a
        jr z,le3
        push hl
        ld c,a
        ld b,90
        call tone
        ld b,4
        call waitn
        pop hl
        inc hl
        jr le2
le3:    ld b,75
        call waitn
        call clrmsg
        call stkmask            ; el nivel nuevo empieza solo con la etapa
        ld a,c                  ; mas pequena (I, II o III); las demas
        neg                     ; vuelven a la reserva para acoplarlas otra vez
        and c
        ld b,a
        xor c
        ld hl,resv
        or (hl)
        ld (hl),a
        ld a,b
        call stkbuild
        call drawresv
        ld a,120
        ld (shipx),a
        ld a,160
        ld (shipy),a
        call stackdraw          ; y sigue en lvlintro: arranca el nivel nuevo

; Inicio de nivel: la nave sube hasta media pantalla y vuelve a bajar
; mientras suena una fanfarria de cuatro notas (18 pasos cada una)
lvlintro: call cyanfld
        xor a
        ld (itc),a
li1:    call waittick
        ld hl,tick
        inc (hl)
        call starsupd
        call stackerase
        ld a,(itc)
        cp 36
        ld a,(shipy)
        jr nc,li2
        sub 4                   ; subiendo: 36 pasos de 2 px
li2:    add a,2                 ; bajando
        ld (shipy),a
        call stackdraw
        ld a,(itc)              ; nota = paso / 18
        ld b,0
li3:    sub 18
        jr c,li4
        inc b
        jr li3
li4:    ld a,b
        add a,a
        ld e,a
        ld d,0
        ld hl,fanfare
        add hl,de
        ld c,(hl)
        inc hl
        ld b,(hl)
        call tone
        ld hl,itc
        inc (hl)
        ld a,(hl)
        cp 72
        jr nz,li1
        jp colours

; Pinta de cian todas las filas del campo de juego
cyanfld: ld c,$45
        ld a,1
cy1:    push af
        push bc
        call setrow
        pop bc
        pop af
        inc a
        cp 23
        jr nz,cy1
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
wt2:    ld a,(hl)
        ld (lastf),a
        ret

; Teclado: bit 0 izquierda (O Z 5), 1 derecha (P X 8), 2 disparo (ESPACIO M 0), 5 BREAK
readkeys: ld c,0
        ld a,$FE
        in a,($FE)
        ld b,a
        bit 1,a
        jr nz,k1
        set 0,c
k1:     bit 2,b
        jr nz,k2
        set 1,c
k2:     ld a,$DF
        in a,($FE)
        bit 1,a
        jr nz,k3
        set 0,c
k3:     bit 0,a
        jr nz,k4
        set 1,c
k4:     ld a,$EF
        in a,($FE)
        bit 0,a
        jr nz,k5
        set 2,c
k5:     bit 2,a
        jr nz,k6
        set 1,c
k6:     ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,k7
        set 0,c
k7:     ld a,$7F
        in a,($FE)
        bit 2,a
        jr nz,k8
        set 2,c
k8:     bit 0,a
        jr nz,k9
        set 2,c
        bit 0,b
        jr nz,k9
        set 5,c
k9:     ld a,c
        ret

; A = tipo de oleada
wavebegin: ld (wtype),a
        xor a
        ld (killed),a
        ld (spawned),a
        ld a,25
        ld (spawnt),a
        ld a,(wseq)
        and 1
        add a,4
        ld (maxact),a
        ld hl,625
        ld (wtimer),hl
        ld hl,wavenum
        inc (hl)
        call drawwave
        call clearfield
        call colours
        ld hl,txtwave
        ld bc,10*256+11
        call prints
        ld a,(wavenum)
        call print2
        ld a,(wtype)
        cp 3
        jr nz,wb1
        ld hl,txtmet
        ld bc,12*256+8
        call prints
wb1:    ld b,45
wb2:    push bc
        call waittick
        pop bc
        djnz wb2
        ld hl,txtblank
        ld bc,10*256+8
        call prints
        ld hl,txtblank
        ld bc,12*256+8
        jp prints

; Acarreo cuando la oleada ha terminado
waveover: ld a,(wtype)
        cp 3
        jr nz,wo1
        ld hl,(wtimer)          ; meteoritos: hay que aguantar 25 segundos
        dec hl
        ld (wtimer),hl
        ld a,h
        or l
        ret nz
        ld a,100
        call addscore
        scf
        ret
wo1:    ld a,(killed)
        cp 16
        ccf
        ret nc
        call countact
        or a
        ret nz
        scf
        ret

; Entra la siguiente etapa de reserva
respawn: call clearfield
        ld a,(killed)
        ld (spawned),a
        call lowres
        ld (basestg),a
        ld (stk),a
        call clrresv
        ld a,1
        ld (nstk),a
        ld a,120
        ld (shipx),a
        ld a,160
        ld (shipy),a
        call colours
        jp stackdraw

; ---------------------------------------------------------------------
;  Acoplamiento: la nave flota casi sin gravedad sobre la siguiente
;  etapa. El disparo da impulso hacia arriba; izquierda y derecha
;  empujan y la nave sigue deslizandose. Hay que posarse alineado y
;  despacio antes de que acabe la cuenta atras; lo que sobra de tiempo
;  se cuenta como bonificacion (100 puntos por segundo).
; ---------------------------------------------------------------------
GRAV    EQU 2               ; gravedad (1/256 px por paso cada paso)
THRUST  EQU 18              ; impulso del disparo
VMAX    EQU 256             ; velocidad maxima: 1 px por paso
SAFEV   EQU 128             ; velocidad maxima al posarse: 0.5 px por paso
DOCKX   EQU 120             ; x de la etapa que espera
DOCKT   EQU 25              ; segundos de la cuenta atras

docking: ld a,(resv)
        or a
        ret z
        ld a,(nstk)
        cp 3
        ret nc
        call clearfield
        call stackerase
        call lowres
        ld (basestg),a
        ld c,$45
        ld a,1
dk0:    push af
        push bc
        call setrow
        pop bc
        pop af
        inc a
        cp 21
        jr nz,dk0
        ld a,(basestg)
        ld hl,stagecol-1
        call tabidx
        ld c,a
        ld a,21
        push bc
        call setrow
        pop bc
        ld a,22
        call setrow
        ld a,DOCKX
        ld (ox),a
        ld a,160
        ld (oy),a
        ld a,(basestg)
        add a,3                 ; la etapa que espera esta apagada
        call stagesrc
        ld de,BASEBUF
        ld b,16
        call objdraw
        ld hl,txtdock
        ld bc,8*256+10
        call prints
        ld hl,txthelp1
        ld bc,10*256+8
        call prints
        ld hl,txthelp2
        ld bc,12*256+4
        call prints
        ld hl,$5800+23*32+8     ; tiempo y bonus en amarillo
        ld b,24
dkc:    ld (hl),$46
        inc hl
        djnz dkc
        ld hl,txtsp12
        ld bc,23*256+8
        call prints
        ld hl,txtsp12
        call prints
        ld a,DOCKT
        ld (dtime),a
        ld a,25
        ld (dtick),a
        call drawtime
        ld b,75
        call waitn
        call clrmsg
        call rnd                ; empieza lejos de la etapa
        and 63
        add a,16
        ld b,a
        call rnd
        rla
        ld a,b
        jr nc,dk1
        add a,144
dk1:    ld (shipx),a
        ld a,(nstk)
        dec a
        call skoff
        add a,4
        ld (shipy),a
        ld (miny),a
        xor a
        ld (shipyl),a
        ld (shipxl),a
        ld hl,0
        ld (dvx),hl
        ld hl,32
        ld (dvy),hl
        call stackdraw

dkl:    call waittick
        ld hl,tick
        inc (hl)
        call readkeys
        ld (keys),a
        bit 5,a
        jp nz,dkquit
        ld c,a
        ld hl,(dvy)             ; vertical: gravedad o impulso
        ld de,GRAV
        bit 2,c
        jr z,dv1
        ld de,-THRUST
dv1:    add hl,de
        ld de,VMAX
        call clampv
        ld (dvy),hl
        ld hl,(dvx)             ; horizontal: empuje o roce suave
        ld de,8
        bit 1,c
        jr nz,dh1
        ld de,-8
        bit 0,c
        jr nz,dh1
        ld a,h
        or l
        jr z,dh2
        ld de,4
        bit 7,h
        jr nz,dh1
        ld de,-4
dh1:    add hl,de
dh2:    ld de,192
        call clampv
        ld (dvx),hl
        ex de,hl
        ld a,(shipxl)
        ld l,a
        ld a,(shipx)
        ld h,a
        add hl,de
        ld a,h
        cp 241
        jr c,dx2
        ld hl,0                 ; contra el borde: se para
        bit 7,d
        jr nz,dx1
        ld hl,240*256
dx1:    ld de,0
        ld (dvx),de
dx2:    ld a,l
        ld (shipxl),a
        ld a,h
        ld (newx),a
        ld a,(shipyl)
        ld l,a
        ld a,(shipy)
        ld h,a
        ld de,(dvy)
        add hl,de
        ld a,(miny)
        ld b,a
        ld a,h
        cp 200
        jr nc,dk5
        cp b
        jr nc,dk6
dk5:    ld h,b                  ; no sale por arriba
        ld l,0
        ld de,0
        ld (dvy),de
dk6:    ld a,h
        cp 144
        jp nc,dkcon
        ld a,l
        ld (shipyl),a
        ld a,(shipy)
        cp h
        jr nz,dk7
        ld a,(shipx)
        ld b,a
        ld a,(newx)
        cp b
        jr z,dk8
dk7:    push hl
        call stackerase
        pop hl
        ld a,h
        ld (shipy),a
        ld a,(newx)
        ld (shipx),a
        call stackdraw
dk8:    call dkstatus
        ld a,(keys)
        bit 2,a
        jr z,dk9
        ld b,20
        call noise
dk9:    ld hl,dtick             ; cuenta atras
        dec (hl)
        jp nz,dkl
        ld (hl),25
        ld hl,dtime
        dec (hl)
        call drawtime
        ld bc,6*256+60
        call tone
        ld a,(dtime)
        or a
        jp nz,dkl
        call stackerase         ; se acabo el tiempo: la etapa sigue en reserva
        call baseerase
        ld hl,txtlate
        jp dkend

dkcon:  call stackerase             ; toca la etapa de abajo
        ld a,(newx)
        ld (shipx),a
        sub DOCKX
        call absa
        cp 4
        jp nc,dkfail
        ld hl,(dvy)
        ld de,-(SAFEV+1)
        add hl,de
        bit 7,h
        jp z,dkfail
        call baseerase              ; acoplada: se apilan en orden, la I arriba
        call stkmask
        ld a,(basestg)
        ld hl,bittab-1
        call tabidx
        or c
        call stkbuild
        call clrresv
        ld a,DOCKX
        ld (shipx),a
        ld a,160
        ld (shipy),a
        call colours
        call stackdraw
        ld a,4
        call sfxstart
        ld hl,txtok
        ld bc,8*256+11
        call prints
        ld b,25
        call waitn
dkb:    ld a,(dtime)                ; el tiempo que sobra pasa a los puntos
        or a
        jr z,dkb2
        dec a
        ld (dtime),a
        call drawtime
        ld a,10
        call addscore
        ld bc,40*256+20
        call tone
        ld b,3
        call waitn
        jr dkb
dkb2:   ld hl,txtsp12
        jr dkend
dkfail: call baseerase              ; choque: se pierde la etapa de abajo
        ld de,168*256+128
        ld b,16
        call spawnpts
        ld a,3
        call sfxstart
        call clrresv
        ld hl,txtfail
dkend:  push hl
        ld a,DOCKX
        ld (shipx),a
        ld a,160
        ld (shipy),a
        call stackerase
        call stackdraw
        pop hl
        ld bc,10*256+9
        call prints
        ld b,60
        call waitn
        call clrmsg
        ld hl,txtsp12               ; quita la cuenta atras y el estado
        ld bc,23*256+8
        call prints
        ld hl,txtsp12
        call prints
        ld hl,txtsp12
        ld bc,0*256+20
        call prints
        call hudcol
        call drawwave
        jp colours
dkquit: ld a,1
        ld (quit),a
        ret
baseerase: ld a,DOCKX
        ld (ox),a
        ld a,160
        ld (oy),a
        ld de,BASEBUF
        ld b,16
        jp objxor

; Velocidad y alineacion en la fila 0
dkstatus: ld hl,txtfast
        ld de,(dvy)
        ld a,d
        or a
        jr nz,dst1
        ld a,e
        cp SAFEV+1
        jr nc,dst1
        ld hl,txtslow
dst1:   bit 7,d
        jr z,dst2
        ld hl,txtup
dst2:   ld bc,0*256+20
        call prints
        ld a,(shipx)
        sub DOCKX
        ld hl,txtaok
        call absa
        cp 4
        jr c,dst3
        ld a,(shipx)
        cp DOCKX
        ld hl,txtgor
        jr c,dst3
        ld hl,txtgol
dst3:   ld bc,0*256+28
        jp prints

; TIEMPO nn  BONUS nn00 en la fila 23
drawtime: ld hl,txttime
        ld bc,23*256+9
        call prints
        ld a,(dtime)
        call print2
        ld hl,txtbonus
        call prints
        ld a,(dtime)
        or a
        jr z,dtm1
        call print2
        ld hl,txt00
        jp prints
dtm1:   ld hl,txtzero
        jp prints

; Borra los mensajes de las filas 8, 10 y 12
clrmsg: ld b,8
cm1:    push bc
        ld c,4
        ld hl,txtsp12
        call prints
        ld hl,txtsp12
        call prints
        ld hl,txtsp12
        call prints
        pop bc
        inc b
        inc b
        ld a,b
        cp 14
        jr nz,cm1
        ret

; Espera B pasos moviendo los restos y el sonido
waitn:  push bc
        call waittick
        ld hl,tick
        inc (hl)
        call partupd
        call sound
        pop bc
        djnz waitn
        ret

; HL limitado a +-DE
clampv: bit 7,h
        jr nz,cv1
        push hl
        or a
        sbc hl,de
        pop hl
        ret c
        ex de,hl
        ret
cv1:    push hl
        add hl,de
        bit 7,h
        pop hl
        ret z
        ld hl,0
        or a
        sbc hl,de
        ret

; ---------------------------------------------------------------------
;  Sonido (beeper): 1 disparo, 2 enemigo, 3 etapa perdida, 4 acoplada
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
        ret z
        dec a
        ld (sfxt),a
        ld c,a
        ld a,(sfxty)
        cp 1
        jr z,sofire
        cp 4
        jr z,sodock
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
        add a,14
        ld c,a
        ld b,24
        jr tone
sodock: ld a,c
        add a,a
        add a,16
        ld c,a
        ld b,40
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
        ld c,10
nz1:    dec c
        jr nz,nz1
        djnz noise
        xor a
        out ($FE),a
        ret

; ---------------------------------------------------------------------
;  Presentacion: enemigos y etapas junto a la tabla de puntos
; ---------------------------------------------------------------------
titlegfx: ld a,64
        ld (ox),a
        xor a
        ld (tt),a
tg1:    ld a,(tt)
        ld hl,titley
        call tabidx
        ld (oy),a
        ld a,(tt)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; tipo * 64
        ld de,enspr
        add hl,de
        ld de,TBUF
        ld b,16
        call objdraw
        ld hl,tt
        inc (hl)
        ld a,(hl)
        cp 4
        jr nz,tg1
        ld a,200
        ld (ox),a
        ld a,73
        ld (oy),a
        ld a,4
        call tgstage
        ld a,85
        ld (oy),a
        ld a,5
        call tgstage
        ld a,96
        ld (oy),a
        ld a,3
tgstage: call stagesrc
        ld de,TBUF
        ld b,16
        jp objdraw

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
wseqtab: db 0,0,4,1,1,4,2,2,3   ; 4 = acoplamiento
encol:  db $43,$46,$45,$46,$43,$45,$43,$46,$42 ; color de cada paso de wseqtab:
                                ; orbes morado y amarillo, chips amarillo y morado,
                                ; cangrejos morado y amarillo, meteoritos rojo
hudtab: db 8,$46,4,$47,8,$45,12,$44,0   ; puntos amarillo, record cian, estado verde
        db 8,$45,15,$46,9,$43,0         ; reserva cian, tiempo amarillo, oleada magenta
stkh:   db 12,11,12             ; alto de cada etapa sin llama (lo que sube la de encima)
bittab: db 1,2,4
stagecol: db $45,$45,$47        ; etapas I, II y III
enpts:  db 3,5,8,0,8            ; puntos / 10 (el orbe da 30 al partirse)
titley: db 48,72,96,120
shottab: db 0,7,255,0           ; etapa I: un canion en la punta
        db 1,0,2,15             ; etapa II: uno en cada ala
        db 3,0,4,15             ; etapa III: uno en cada ala
shipbufs: dw SHIPBUF,SHIPBUF+48,SHIPBUF+96
enbufs: dw ENBUF,ENBUF+48,ENBUF+96,ENBUF+144,ENBUF+192,ENBUF+240,ENBUF+288,ENBUF+336
mvx:    dw 160,256,352,448
mvy:    dw -160,128,352,512
sfxlen: db 3,5,12,15
noiselen: db 100,200
txt1:   db "I",0
txt2:   db "II",0
txt3:   db "III",0
txtwave: db "OLEADA ",0
txtmet: db "ESQUIVA 25 SEG.",0
txtdock: db "ACOPLAMIENTO",0
txthelp1: db "DISPARO: IMPULSO",0
txthelp2: db "POSATE DESPACIO Y ALINEADO",0
txtok:  db "ACOPLADA!",0
txtfail: db "ETAPA PERDIDA",0
txtlate: db " SIN TIEMPO  ",0
txttime: db "TIEMPO ",0
txtbonus: db "  BONUS ",0
txt00:  db "00",0
txtzero: db "   0",0
txtfast: db "RAPIDO  ",0
txtslow: db "LENTO OK",0
txtup:  db "SUBIENDO",0
txtaok: db " OK ",0
txtgor: db " >> ",0
txtgol: db " << ",0
txtcongr: db "FELICIDADES!",0
txtlevel: db "NIVEL ",0
txtpassed: db " SUPERADO",0
melody: db 60,48,40,30,40,30,24,0
fanfare: db 60,23,48,29,40,35,30,47     ; semiperiodo y ciclos de cada nota
txtsp12: db "            ",0
txtblank: db "                ",0

; ---- GEN BEGIN (generado: etapas, enemigos y tabla de direcciones)
; Direcciones (8.8, 0.2 px por paso): x, y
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
; Etapas de la nave: I, II y III con llama y despues sin llama (16x16)
stagespr:
        db %00000001,%00000000
        db %00000001,%00000000
        db %00000011,%10000000
        db %00000110,%11000000
        db %00111110,%11111000
        db %01111110,%11111100
        db %01100110,%11001100
        db %01000110,%11000100
        db %01000011,%10000100
        db %00000001,%00000000
        db %00000011,%10000000
        db %00000011,%10000000
        db %00000101,%01000000
        db %00001001,%00100000
        db %00000010,%10000000
        db %00000000,%00000000
        db %00001111,%11110000
        db %10011000,%00011001
        db %10111010,%01011101
        db %10111010,%01011101
        db %11011010,%01011011
        db %11101000,%00010111
        db %11110111,%11101111
        db %01100111,%11100110
        db %00000011,%11000000
        db %00000111,%11100000
        db %00000011,%11000000
        db %00000101,%10100000
        db %00001001,%10010000
        db %00000010,%01000000
        db %00000100,%00100000
        db %00000000,%00000000
        db %00011111,%11111000
        db %10110000,%00001101
        db %10110101,%10101101
        db %10110101,%10101101
        db %11010101,%10101011
        db %11101000,%00010111
        db %11110111,%11101111
        db %11101111,%11110111
        db %01001111,%11110010
        db %00000111,%11100000
        db %00001101,%10110000
        db %00001111,%11110000
        db %00010101,%10101000
        db %00010010,%01001000
        db %00100100,%00100100
        db %00000000,%00000000
        db %00000001,%00000000
        db %00000001,%00000000
        db %00000011,%10000000
        db %00000110,%11000000
        db %00111110,%11111000
        db %01111110,%11111100
        db %01100110,%11001100
        db %01000110,%11000100
        db %01000011,%10000100
        db %00000001,%00000000
        db %00000011,%10000000
        db %00000011,%10000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00001111,%11110000
        db %10011000,%00011001
        db %10111010,%01011101
        db %10111010,%01011101
        db %11011010,%01011011
        db %11101000,%00010111
        db %11110111,%11101111
        db %01100111,%11100110
        db %00000011,%11000000
        db %00000111,%11100000
        db %00000011,%11000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00011111,%11111000
        db %10110000,%00001101
        db %10110101,%10101101
        db %10110101,%10101101
        db %11010101,%10101011
        db %11101000,%00010111
        db %11110111,%11101111
        db %11101111,%11110111
        db %01001111,%11110010
        db %00000111,%11100000
        db %00001101,%10110000
        db %00001111,%11110000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
; Enemigos (16x16, dos pasos): orbe, chip, cangrejo, meteorito y medio orbe
enspr:
        db %00000101,%10100000
        db %00010010,%01001000
        db %01001110,%01110010
        db %00101100,%00110100
        db %00011100,%00111000
        db %10011001,%10011001
        db %01111011,%11011110
        db %00110111,%11101100
        db %00110111,%11101100
        db %01111011,%11011110
        db %10011001,%10011001
        db %00011100,%00111000
        db %00101100,%00110100
        db %01001110,%01110010
        db %00010010,%01001000
        db %00000101,%10100000
        db %00000010,%01000000
        db %00010010,%01001000
        db %00101110,%01110100
        db %01001100,%00110010
        db %00011100,%00111000
        db %01011001,%10011010
        db %00111010,%01011100
        db %00110101,%10101100
        db %00110101,%10101100
        db %00111010,%01011100
        db %01011001,%10011010
        db %00011100,%00111000
        db %01001100,%00110010
        db %00101110,%01110100
        db %00010010,%01001000
        db %00000010,%01000000
        db %00001010,%01010000
        db %00001010,%01010000
        db %00001010,%01010000
        db %00011111,%11111000
        db %11111100,%00001111
        db %00011101,%11101000
        db %11110001,%11101111
        db %00010111,%11101000
        db %00010111,%11101000
        db %11110111,%10001111
        db %00010111,%10111000
        db %11110000,%00111111
        db %00011111,%11111000
        db %00001010,%01010000
        db %00001010,%01010000
        db %00001010,%01010000
        db %00001010,%01010000
        db %00001010,%01010000
        db %00001010,%01010000
        db %00011111,%11111000
        db %11110000,%00111111
        db %00010111,%10111000
        db %11110111,%10001111
        db %00010111,%11101000
        db %00010111,%11101000
        db %11110001,%11101111
        db %00011101,%11101000
        db %11111100,%00001111
        db %00011111,%11111000
        db %00001010,%01010000
        db %00001010,%01010000
        db %00001010,%01010000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00010000,%00001000
        db %00010010,%01001000
        db %00010111,%11101000
        db %00011111,%11111000
        db %01111111,%11111110
        db %11101111,%11110111
        db %11100111,%11100111
        db %11111111,%11111111
        db %00011111,%11111000
        db %00011001,%10011000
        db %00110000,%00001100
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00100000,%00000100
        db %00010010,%01001000
        db %00010111,%11101000
        db %00011111,%11111000
        db %01111111,%11111110
        db %11110111,%11101111
        db %11100111,%11100111
        db %11111111,%11111111
        db %00011111,%11111000
        db %00011001,%10011000
        db %00001100,%00110000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000111,%11000000
        db %00011100,%01110000
        db %00110011,%00011000
        db %01100100,%10001100
        db %01000100,%10000100
        db %11000011,%00000110
        db %10011000,%00001010
        db %11010100,%11000110
        db %01001000,%10100100
        db %01100001,%10001100
        db %00111000,%00011000
        db %00001111,%11110000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000011,%11100000
        db %00001110,%00111000
        db %00011000,%11001100
        db %00110001,%00100110
        db %00100001,%00100010
        db %01100000,%11000011
        db %01010000,%00011001
        db %01100011,%00101011
        db %00100101,%00010010
        db %00110001,%10000110
        db %00011000,%00011100
        db %00001111,%11110000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%01010000
        db %00000001,%00100000
        db %00000100,%11100000
        db %00000010,%11000000
        db %00000001,%11000000
        db %00001001,%10010000
        db %00000111,%10110000
        db %00000011,%01110000
        db %00000011,%01110000
        db %00000111,%10110000
        db %00001001,%10010000
        db %00000001,%11000000
        db %00000010,%11000000
        db %00000100,%11100000
        db %00000001,%00100000
        db %00000000,%01010000
        db %00001010,%00000000
        db %00000100,%10000000
        db %00000111,%00100000
        db %00000011,%01000000
        db %00000011,%10000000
        db %00001001,%10010000
        db %00001101,%11100000
        db %00001110,%11000000
        db %00001110,%11000000
        db %00001101,%11100000
        db %00001001,%10010000
        db %00000011,%10000000
        db %00000011,%01000000
        db %00000111,%00100000
        db %00000100,%10000000
        db %00001010,%00000000
; ---- GEN END

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:  dw 1
score:  dw 0
wtimer: dw 0
dvy:    dw 0
dvx:    dw 0
stk:    db 0,0,0,0              ; etapas apiladas, de abajo arriba
nstk:   db 0
resv:   db 0                    ; bits 0-2: etapas I-III de reserva
basestg: db 0
shipx:  db 0
shipy:  db 0
shipyl: db 0
shipxl: db 0
dtime:  db 0
dtick:  db 0
miny:   db 0
newx:   db 0
shipdx: db 0
shipdy: db 0
shipdrawn: db 0
sk:     db 0
fy:     db 0
hx:     db 0
hy:     db 0
ox:     db 0
oy:     db 0
tt:     db 0
cattr:  db 0
clast:  db 0
bcol:   db 0
lvlnum: db 0
itc:    db 0
rowattr: ds 24
wseq:   db 0
wtype:  db 0
wavenum: db 0
lvl:    db 0
killed: db 0
spawned: db 0
spawnt: db 0
maxact: db 0
deadt:  db 0
quit:   db 0
keys:   db 0
tick:   db 0
lastf:  db 0
kk:     db 0
sfxt:   db 0
sfxty:  db 0
xrow:   db 0
xcol:   db 0
xbase:  db 0
xk:     db 0

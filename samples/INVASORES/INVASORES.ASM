; =====================================================================
;  INVASORES - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde INVASORES.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara la tabla de lineas de pantalla y los GDU A-J
;    49155  juega una partida completa; devuelve en BC los puntos / 10
;    49158  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;    49160  dibuja el motivo de la portada (figuras del juego)
;
;  Pantalla: fila 0 marcador, fila 2 la nave roja, filas 4-17 la
;  formacion (5 filas de 11), filas 18-19 los tres bloques de defensa,
;  fila 20 la "ultima fila" (desde ahi no disparan), fila 21 el canon,
;  linea de suelo en y=182 y fila 23 vidas y nivel.
;
;  La formacion se mueve como en la maquina: un invasor por fotograma,
;  de abajo a la izquierda hacia arriba a la derecha. Cuantos menos
;  quedan, mas deprisa se mueve el conjunto. Al tocar un borde, cada
;  invasor baja 8 pixeles (una fila de caracteres) y cambian de sentido.
;
;  Todo se dibuja con OR y se borra poniendo a cero la caja del objeto;
;  los choques se detectan mirando los pixeles de la pantalla.
; =====================================================================

LTLO    EQU $F000       ; byte bajo de la direccion de cada linea (y = 0-191); $F100 el alto
ATTR    EQU $5800
UDG     EQU 65368
AX      EQU $E000       ; x de cada invasor (55); el indice es el byte bajo de la direccion
AY      EQU $E038       ; y de cada invasor (IX+56)
AL      EQU $E070       ; 1 si esta vivo (IX+112)
NAL     EQU 55
SHIPY   EQU 168         ; y del canon (fila 21)
BUNKY   EQU 144         ; y de los bloques (filas 18-19)
LASTY   EQU 160         ; "ultima fila": si la formacion llega aqui ya no dispara
UFOY    EQU 16          ; y de la nave roja (fila 2)
GROUNDY EQU 182

        ORG 49152
        jp setup
        jp game
hiscore: dw 0
        jp titleart     ; 49160: dibuja el motivo de la portada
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
        db 104,7,2,8,$46
        db $0F,$00,$3F,$C0,$2F,$40,$3F,$C0,$16,$80,$0F,$00,$10,$80,$20,$40
        db 104,10,2,8,$46
        db $0F,$00,$3F,$C0,$2F,$40,$3F,$C0,$16,$80,$0F,$00,$10,$80,$20,$40
        db 104,13,2,8,$46
        db $0F,$00,$3F,$C0,$2F,$40,$3F,$C0,$16,$80,$0F,$00,$10,$80,$20,$40
        db 104,16,2,8,$46
        db $0F,$00,$3F,$C0,$2F,$40,$3F,$C0,$16,$80,$0F,$00,$10,$80,$20,$40
        db 104,19,2,8,$46
        db $0F,$00,$3F,$C0,$2F,$40,$3F,$C0,$16,$80,$0F,$00,$10,$80,$20,$40
        db 104,22,2,8,$46
        db $0F,$00,$3F,$C0,$2F,$40,$3F,$C0,$16,$80,$0F,$00,$10,$80,$20,$40
        db 104,27,2,7,$42
        db $07,$E0,$1F,$F8,$3F,$FC,$66,$66,$FF,$FF,$39,$9C,$10,$08
        db 112,6,18,8,$41
        db $00,$24,$00,$00,$24,$00,$00,$24,$00,$00,$24,$00,$00,$24,$00,$00
        db $24,$00,$00,$18,$00,$00,$18,$00,$00,$18,$00,$00,$18,$00,$00,$18
        db $00,$00,$18,$00,$00,$FF,$00,$00,$FF,$00,$00,$FF,$00,$00,$FF,$00
        db $00,$FF,$00,$00,$FF,$00,$01,$FF,$80,$01,$FF,$80,$01,$FF,$80,$01
        db $FF,$80,$01,$FF,$80,$01,$FF,$80,$03,$66,$C0,$03,$66,$C0,$03,$66
        db $C0,$03,$66,$C0,$03,$66,$C0,$03,$66,$C0,$01,$FF,$80,$01,$FF,$80
        db $01,$FF,$80,$01,$FF,$80,$01,$FF,$80,$01,$FF,$80,$00,$99,$00,$00
        db $99,$00,$00,$99,$00,$00,$99,$00,$00,$99,$00,$00,$99,$00,$01,$24
        db $80,$01,$24,$80,$01,$24,$80,$01,$24,$80,$01,$24,$80,$01,$24,$80
        db 120,6,18,8,$44
        db $00,$7E,$00,$00,$7E,$00,$00,$7E,$00,$00,$7E,$00,$00,$7E,$00,$00
        db $7E,$00,$01,$FF,$80,$01,$FF,$80,$01,$FF,$80,$01,$FF,$80,$01,$FF
        db $80,$01,$FF,$80,$03,$3C,$C0,$03,$3C,$C0,$03,$3C,$C0,$03,$3C,$C0
        db $03,$3C,$C0,$03,$3C,$C0,$03,$FF,$C0,$03,$FF,$C0,$03,$FF,$C0,$03
        db $FF,$C0,$03,$FF,$C0,$03,$FF,$C0,$00,$E7,$00,$00,$E7,$00,$00,$E7
        db $00,$00,$E7,$00,$00,$E7,$00,$00,$E7,$00,$01,$99,$80,$01,$99,$80
        db $01,$99,$80,$01,$99,$80,$01,$99,$80,$01,$99,$80,$03,$00,$C0,$03
        db $00,$C0,$03,$00,$C0,$03,$00,$C0,$03,$00,$C0,$03,$00,$C0,$01,$00
        db $80,$01,$00,$80,$01,$00,$80,$01,$00,$80,$01,$00,$80,$01,$00,$80
        db 128,3,3,8,$44
        db $03,$FF,$C0,$0F,$FF,$F0,$3F,$FF,$FC,$7F,$FF,$FE,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db 132,10,1,4,$45
        db $01,$01,$01,$01
        db 128,14,3,8,$44
        db $03,$FF,$C0,$0F,$FF,$F0,$3F,$FF,$FC,$7F,$FF,$FE,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db 130,20,1,6,$47
        db $08,$04,$08,$04,$08,$04
        db 128,25,3,8,$44
        db $03,$FF,$C0,$0F,$FF,$F0,$3F,$FF,$FC,$7F,$FF,$FE,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db 136,3,3,8,$44
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FE,$00,$7F,$FC
        db $00,$3F,$F8,$00,$1F,$F8,$00,$1F
        db 136,14,3,8,$44
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FE,$00,$7F,$FC
        db $00,$3F,$F8,$00,$1F,$F8,$00,$1F
        db 136,25,3,8,$44
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FE,$00,$7F,$FC
        db $00,$3F,$F8,$00,$1F,$F8,$00,$1F
        db 144,10,2,8,$45
        db $01,$00,$03,$80,$03,$80,$1F,$F0,$7F,$FC,$FF,$FE,$FF,$FE,$FF,$FE
        db 255
; ---- TITLEART END

; ---------------------------------------------------------------------
;  Preparacion
; ---------------------------------------------------------------------
setup:  ld a,r
        ld l,a
        ld h,$A5
        ld (rseed),hl
        call mklines
        ; GDU A-J: mitades de la nave roja, amarillo, azul, verde y canon
        ld de,UDG
        ld hl,sprufo
        call udg2
        ld hl,spr2a
        call udg2
        ld hl,spr1a
        call udg2
        ld hl,spr0a
        call udg2
        ld hl,sprcan
        call udg2
        ret

; HL = sprite de 8 filas x 2 bytes: mitad izquierda en DE, derecha en DE+8
udg2:   push hl
        ld b,8
ug1:    ld a,(hl)
        ld (de),a
        inc hl
        inc hl
        inc de
        djnz ug1
        pop hl
        inc hl
        ld b,8
ug2:    ld a,(hl)
        ld (de),a
        inc hl
        inc hl
        inc de
        djnz ug2
        ret

; Tabla con la direccion de cada linea de pantalla
mklines: ld hl,LTLO
        ld b,0
ml1:    ld a,b
        and 7
        ld c,a
        ld a,b
        and $C0
        rrca
        rrca
        rrca
        or c
        or $40
        inc h
        ld (hl),a
        dec h
        ld a,b
        and $38
        rlca
        rlca
        ld (hl),a
        inc l
        inc b
        ld a,b
        cp 192
        jr nz,ml1
        ret

; A = y -> HL = direccion de la linea (columna 0). Conserva BC y DE
lineaddr: ld l,a
        ld h,LTLO/256
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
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

; ---------------------------------------------------------------------
;  Dibujo de sprites de 16 pixeles de ancho (2 bytes por fila)
;  HL = filas, D = y, E = x, B = filas
;  spr_or los dibuja con OR; spr_and borra los pixeles puestos en el patron
; ---------------------------------------------------------------------
spr_or: xor a           ; nop
        ld (bop),a
        ld a,$B6        ; or (hl)
        ld (bop+1),a
        jr spr16
spr_and: ld a,$2F       ; cpl
        ld (bop),a
        ld a,$A6        ; and (hl)
        ld (bop+1),a
spr16:  ld a,e
        and 7
        ld (bsh),a
        ld a,e
        rrca
        rrca
        rrca
        and 31
        ld (bcol),a
        ld a,d
        ld (by),a
s16r:   push bc
        ld d,(hl)
        inc hl
        ld e,(hl)
        inc hl
        push hl
        ld c,0
        ld a,(bsh)
        or a
        jr z,s16n
        ld b,a
s16s:   srl d
        rr e
        rr c
        djnz s16s
s16n:   ld a,(by)
        cp 192
        jr nc,s16x
        call lineaddr
        ld a,(bcol)
        ld b,a
        add a,l
        ld l,a
        ld a,d
        call bop
        ld a,b
        cp 31
        jr nc,s16x
        inc l
        ld a,e
        call bop
        ld a,b
        cp 30
        jr nc,s16x
        inc l
        ld a,c
        call bop
s16x:   ld hl,by
        inc (hl)
        pop hl
        pop bc
        djnz s16r
        ret
bop:    nop             ; nop (OR) o cpl (borrar)
        or (hl)         ; or (hl) o and (hl)
        ld (hl),a
        ret

; ---------------------------------------------------------------------
;  Busca pixeles encendidos en una columna de hasta 8 pixeles de ancho
;  D = primera y, E = x, B = filas, C = mascara (bits a la izquierda),
;  (tdir) = 1 hacia abajo o 255 hacia arriba
;  Devuelve acarreo y A = y de la primera fila con algun pixel encendido
; ---------------------------------------------------------------------
tst:    push bc
        ld a,e
        and 7
        ld b,a
        ld a,c
        ld c,0
        jr z,ts1
ts0:    srl a
        rr c
        djnz ts0
ts1:    ld (tm0),a
        ld a,c
        ld (tm1),a
        ld a,e
        rrca
        rrca
        rrca
        and 31
        ld (bcol),a
        pop bc
ts2:    ld a,d
        cp 192
        jr nc,ts4
        call lineaddr
        ld a,(bcol)
        ld c,a
        add a,l
        ld l,a
        ld a,(tm0)
        and (hl)
        jr nz,ts5
        ld a,c
        cp 31
        jr nc,ts4
        inc l
        ld a,(tm1)
        and (hl)
        jr nz,ts5
ts4:    ld a,(tdir)
        add a,d
        ld d,a
        djnz ts2
        or a
        ret
ts5:    ld a,d
        scf
        ret

; ---------------------------------------------------------------------
;  Texto con el juego de caracteres de la ROM
; ---------------------------------------------------------------------
; A = caracter, B = fila, C = columna. Conserva B y avanza C
printc: push bc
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
        rlca
        rlca
        rlca
        call lineaddr
        ld a,l
        add a,c
        ld l,a
        ld b,8
pc1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pc1
        pop hl
        pop de
        pop bc
        inc c
        ret

; HL = texto acabado en 0, B = fila, C = columna
prints: ld a,(hl)
        or a
        ret z
        call printc
        inc hl
        jr prints

; HL = valor: lo escribe con 5 cifras
pnum5:  push de
        ld de,10000
        call pdig
        ld de,1000
        call pdig
        ld de,100
        call pdig
        ld de,10
        call pdig
        ld a,l
        add a,'0'
        call printc
        pop de
        ret
pdig:   ld a,'0'
pd1:    or a
        sbc hl,de
        jr c,pd2
        inc a
        jr pd1
pd2:    add hl,de
        jp printc

; Los puntos se guardan divididos entre 10: se escriben con un 0 detras
drawscore: ld hl,(score)
        ld bc,7
        call pnum5
        ld a,'0'
        jp printc
drawhi: ld hl,(hiscore)
        ld bc,26
        call pnum5
        ld a,'0'
        jp printc

drawlevel: ld hl,txtniv
        ld bc,23*256+24
        call prints
        ld a,(level)
        ld d,'0'-1
dv1:    inc d
        sub 10
        jr nc,dv1
        add a,10+'0'
        ld e,a
        ld a,d
        call printc
        ld a,e
        jp printc

; Vidas: numero y canones de reserva en la fila 23
drawlives: ld b,8
        ld a,184
dl0:    push af
        call lineaddr
        ld c,20
dl1:    ld (hl),0
        inc l
        dec c
        jr nz,dl1
        pop af
        inc a
        djnz dl0
        ld a,(lives)
        add a,'0'
        ld bc,23*256+0
        call printc
        ld a,(lives)
        cp 2
        ret c
        dec a
        cp 6
        jr c,dl2
        ld a,5
dl2:    ld b,a
        ld e,16
dl3:    push bc
        push de
        ld d,184
        ld hl,sprcan
        ld b,8
        call spr_or
        pop de
        ld a,e
        add a,16
        ld e,a
        pop bc
        djnz dl3
        ret

; A = puntos / 10
addscore: ld hl,(score)
        ld e,a
        ld d,0
        add hl,de
        jr nc,as0
        ld hl,65535
as0:    ld (score),hl
        ld a,(bonus)
        or a
        jr nz,as1
        ld de,150               ; vida extra a los 1500 puntos
        sbc hl,de
        jr c,as1
        ld a,1
        ld (bonus),a
        ld a,(lives)
        cp 9
        jr nc,as1
        inc a
        ld (lives),a
        call drawlives
        ld a,6
        call sfxstart
as1:    call drawscore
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
;  Colores
; ---------------------------------------------------------------------
fill:   ld (hl),a
        inc hl
        djnz fill
        ret

; A = fila, C = atributo
setrow: ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ATTR
        add hl,de
        ld b,32
sr1:    ld (hl),c
        inc hl
        djnz sr1
        ret

setattrs: ld hl,ATTR
        ld de,ATTR+1
        ld bc,767
        ld (hl),$47
        ldir
        ld hl,ATTR+7
        ld b,6
        ld a,$46
        call fill
        ld hl,ATTR+26
        ld b,6
        call fill
        ld a,2
        ld c,$42                ; nave roja
        call setrow
        ld a,21
        ld c,$45                ; canon
        call setrow
        ld a,22
        ld c,$44                ; suelo
        call setrow
        ld hl,ATTR+23*32
        ld b,20
        ld a,$45
        call fill
        jp fmcolor

; Colorea las filas 3-20: cada fila de invasores con vida tine su fila
; de caracteres y la de debajo (a la que bajara en el siguiente descenso)
fmcolor: ld a,3
fm1:    ld c,$47
        cp 18
        jr c,fm2
        cp 20
        jr nc,fm2
        ld c,$44                ; bloques de defensa
fm2:    push af
        call setrow
        pop af
        inc a
        cp 21
        jr nz,fm1
        ld c,0
fm3:    call rowfirst
        jr z,fm7
        rrca
        rrca
        rrca
        and 31
        ld b,a
        push bc
        ld hl,rowattr
        ld e,c
        ld d,0
        add hl,de
        ld c,(hl)
        ld a,b
        cp 21
        jr nc,fm6
        push bc
        call setrow
        pop bc
        ld a,b
        inc a
        cp 21
        jr nc,fm6
        call setrow
fm6:    pop bc
fm7:    inc c
        ld a,c
        cp 5
        jr nz,fm3
        ret

; C = fila de la formacion (0 abajo) -> NZ y A = y de un invasor vivo de esa fila; Z si no queda ninguno
rowfirst: push bc
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,c
        add a,c
        add a,c
        ld e,a
        ld d,0
        ld hl,AL
        add hl,de
        ld b,11
rf1:    ld a,(hl)
        or a
        jr nz,rf2
        inc hl
        djnz rf1
        pop bc
        ret
rf2:    ld de,AY-AL
        add hl,de
        ld a,(hl)
        pop bc
        or a
        ret

; ---------------------------------------------------------------------
;  Escenario
; ---------------------------------------------------------------------
clsall: ld hl,$4000
        ld de,$4001
        ld bc,6143
        ld (hl),0
        ldir
        ret

clsplay: ld a,8
cp1:    push af
        call lineaddr
        ld b,32
cp2:    ld (hl),0
        inc l
        djnz cp2
        pop af
        inc a
        cp 192
        jr nz,cp1
        ret

drawbunk: ld hl,bunkx
        ld b,3
db1:    push bc
        ld a,(hl)
        inc hl
        push hl
        ld c,a
        ld hl,bunker
        ld a,BUNKY
        ld b,16
db2:    push af
        push hl
        call lineaddr
        ld a,l
        add a,c
        ld e,a
        ld d,h
        pop hl
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(hl)
        ld (de),a
        inc hl
        pop af
        inc a
        djnz db2
        pop hl
        pop bc
        djnz db1
        ret

; A = indice del invasor -> HL = su sprite con el paso de animacion actual
alspr:  ld c,0
        cp 22
        jr c,asp1
        inc c
        cp 44
        jr c,asp1
        inc c
asp1:   ld a,c
        add a,a
        ld c,a
        ld a,(anim)
        add a,c
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,spr0a
        add hl,de
        ret

drawcan: ld a,(px)
        ld e,a
        ld d,SHIPY
        ld hl,sprcan
        ld b,8
        jp spr_or

erasecan: ld a,(px)
        ld e,a
        ld d,SHIPY
        ld hl,box16
        ld b,8
        jp spr_and

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   ld hl,0
        ld (score),hl
        ld a,3
        ld (lives),a
        xor a
        ld (bonus),a
        inc a
        ld (level),a
        call clsall
        ld hl,txtpts
        ld bc,0
        call prints
        ld hl,txtrec
        ld bc,19
        call prints
gm1:    call levelstart
        call drawscore
        call drawhi
gm2:    halt
        call frame
        ld a,(state)
        or a
        jr z,gm2
        cp 1
        jr nz,gm3
        call death              ; le han dado al canon
        ld a,(lives)
        or a
        jr z,gmend
        xor a
        ld (state),a
        jr gm2
gm3:    cp 3
        jr nz,gm4
        ld b,50                 ; formacion destruida: siguiente nivel
gm3a:   halt
        djnz gm3a
        ld hl,level
        inc (hl)
        jr gm1
gm4:    cp 2
        jr nz,gmend             ; 4 = abandona con CAPS+ESPACIO
        call death              ; han llegado abajo: se acabo
        xor a
        ld (lives),a
        call drawlives
gmend:  ld bc,(score)
        ret

levelstart: call clsplay
        ; formacion: cada nivel empieza mas abajo (se repite cada 8)
        ld a,(level)
        dec a
        and 7
        ld e,a
        ld d,0
        ld hl,lvloff
        add hl,de
        ld a,(hl)
        add a,12                ; fila de caracteres de la fila de abajo
        add a,a
        add a,a
        add a,a
        ld d,a
        ld ix,AX
        ld c,5
ls1:    ld e,40
        ld b,11
ls2:    ld (ix+0),e
        ld (ix+56),d
        ld (ix+112),1
        inc ix
        ld a,e
        add a,16
        ld e,a
        djnz ls2
        ld a,d
        sub 16
        ld d,a
        dec c
        jr nz,ls1
        xor a
        ld (aidx),a
        ld (drop),a
        ld (anim),a
        ld (pbon),a
        ld (ufoon),a
        ld (ufost),a
        ld (expt),a
        ld (sfxt),a
        ld (mgap),a
        ld (state),a
        ld (aftype),a
        ld (shotidx),a          ; la cuenta de disparos empieza en cada pantalla
        ld (shots),a
        ld hl,abtab
        ld b,15
ls2a:   ld (hl),a
        inc hl
        djnz ls2a
        ld a,2
        ld (dir),a
        ld a,NAL
        ld (nalive),a
        ld a,16
        ld (px),a
        ld a,100
        ld (firet),a
        ld hl,900
        ld (ufot),hl
        ; cadencia de disparo y velocidad de las balas segun el nivel
        ld a,(level)
        add a,a
        add a,a
        ld b,a
        ld a,52
        sub b
        jr c,ls2b
        cp 14
        jr nc,ls2c
ls2b:   ld a,14
ls2c:   ld (firedel),a
        ld a,(level)
        cp 4
        ld a,2
        jr c,ls2d
        inc a
ls2d:   ld (abspeed),a
        call setattrs
        call drawbunk
        ld a,GROUNDY
        call lineaddr
        ld b,32
ls3:    ld (hl),$FF
        inc l
        djnz ls3
        call drawlives
        call drawlevel
        ld ix,AX
        ld c,0
ls4:    push bc
        ld a,c
        call alspr
        ld e,(ix+0)
        ld d,(ix+56)
        ld b,8
        call spr_or
        pop bc
        inc ix
        inc c
        ld a,c
        cp NAL
        jr nz,ls4
        call calclow
        call drawcan
        ld hl,txtready
        ld bc,20*256+11
        call prints
        ld b,75
ls5:    halt
        djnz ls5
        ld hl,txtblank
        ld bc,20*256+11
        jp prints

; Un fotograma de juego
frame:  call readkeys
        ld (keys),a
        bit 3,a
        jr z,fr1
        ld a,4
        ld (state),a
        ret
fr1:    call movecannon
        call firecheck
        call alienstep
        ld a,(state)
        or a
        ret nz
        call pbullet
        call explupd
        call abullets
        ld a,(state)
        or a
        ret nz
        call alienfire
        call ufoupd
        call sound
        ld a,(nalive)
        or a
        ret nz
        ld a,(expt)
        or a
        ret nz
        ld a,3
        ld (state),a
        ret

; Teclado: bit 0 izquierda, 1 derecha, 2 disparo, 3 BREAK (CAPS+ESPACIO)
; O Z 5 6 izquierda; P X 8 7 derecha; ESPACIO M 0 disparo
readkeys: ld c,0
        ld a,$FE
        in a,($FE)
        ld b,a
        bit 1,a
        jr nz,rk1
        set 0,c
rk1:    bit 2,b
        jr nz,rk2
        set 1,c
rk2:    ld a,$DF
        in a,($FE)
        bit 1,a
        jr nz,rk3
        set 0,c
rk3:    bit 0,a
        jr nz,rk4
        set 1,c
rk4:    ld a,$EF
        in a,($FE)
        bit 0,a
        jr nz,rk5
        set 2,c
rk5:    bit 2,a
        jr nz,rk6
        set 1,c
rk6:    bit 3,a
        jr nz,rk7
        set 1,c
rk7:    bit 4,a
        jr nz,rk8
        set 0,c
rk8:    ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,rk9
        set 0,c
rk9:    ld a,$7F
        in a,($FE)
        bit 0,a
        jr nz,rk10
        set 2,c
        bit 0,b
        jr nz,rk10
        set 3,c
rk10:   bit 2,a
        jr nz,rk11
        set 2,c
rk11:   ld a,c
        ret

movecannon: ld a,(keys)
        and 3
        ret z
        cp 3
        ret z
        ld b,a
        ld a,(px)
        bit 0,b
        jr z,mc1
        cp 10
        ret c
        sub 2
        jr mc2
mc1:    cp 230
        ret nc
        add a,2
mc2:    push af
        call erasecan
        pop af
        ld (px),a
        jp drawcan

; ---------------------------------------------------------------------
;  Bala del canon (solo una en pantalla)
; ---------------------------------------------------------------------
firecheck: ld a,(keys)
        bit 2,a
        ret z
        ld a,(pbon)
        or a
        ret nz
        inc a
        ld (pbon),a
        xor a
        ld (pbdrawn),a
        ld a,(px)
        add a,7
        ld (pbx),a
        ld a,SHIPY
        ld (pby),a
        ; cada disparo avanza un puesto la tabla de puntos de la nave roja
        ld hl,shotidx
        ld a,(hl)
        inc a
        cp 15
        jr c,fi1
        xor a
fi1:    ld (hl),a
        ld hl,shots             ; disparos de la pantalla: al pasar de 255
        inc (hl)                ; sigue en 16 (par, como 256) para no volver
        jr nz,fi2               ; a quedarse por debajo de 9
        ld (hl),16
fi2:    ld a,1
        jp sfxstart

pberase: ld a,(pbdrawn)
        or a
        ret z
        xor a
        ld (pbdrawn),a
        ld a,(pby)
        ld d,a
        ld a,(pbx)
        ld e,a
        ld hl,pbspr
        ld b,4
        jp spr_and

pbullet: ld a,(pbon)
        or a
        ret z
        call pberase
        ld a,(pby)
        sub 4
        ld (pby),a
        cp 14
        jr nc,pb2
        xor a                   ; llega arriba
        ld (pbon),a
        ret
pb2:    add a,3
        ld d,a
        ld a,(pbx)
        ld e,a
        ld a,255
        ld (tdir),a
        ld b,4
        ld c,$80
        call tst
        jr c,pbhit
        ld a,(pby)
        ld d,a
        ld a,(pbx)
        ld e,a
        ld hl,pbspr
        ld b,4
        call spr_or
        ld a,1
        ld (pbdrawn),a
        ret
pbhit:  ld (hity),a
        xor a
        ld (pbon),a
        call pbvsab             ; contra una bala de los invasores
        ret c
        ld a,(hity)
        cp UFOY+8
        jr nc,ph2
        ld a,(ufoon)            ; contra la nave roja
        or a
        ret z
        ld a,(ufox)
        ld b,a
        ld a,(pbx)
        sub b
        cp 16
        ret nc
        jp ufohit
ph2:    call findalien
        jp c,killalien
        ld a,(hity)             ; contra un bloque: lo desgasta hacia arriba
        cp BUNKY
        ret c
        cp BUNKY+16
        ret nc
        sub 7
        ld d,a
        ld a,(pbx)
        sub 3
        ld e,a
        ld hl,splash
        ld b,8
        jp spr_and

; Choca con una bala de los invasores? -> acarreo y las dos desaparecen
pbvsab: ld ix,abtab
        ld b,3
pv1:    ld a,(ix+0)
        or a
        jr z,pv2
        ld a,(pbx)
        inc a
        sub (ix+1)
        cp 5
        jr nc,pv2
        ld a,(hity)
        add a,2
        sub (ix+2)
        cp 11
        jr nc,pv2
        call aberase
        ld (ix+0),0
        scf
        ret
pv2:    ld de,5
        add ix,de
        djnz pv1
        or a
        ret

; Invasor vivo en (pbx, hity) -> acarreo e IX
findalien: ld ix,AX
        ld b,NAL
fa1:    ld a,(ix+112)
        or a
        jr z,fa2
        ld a,(pbx)
        sub (ix+0)
        cp 12
        jr nc,fa2
        ld a,(hity)
        sub (ix+56)
        cp 8
        jr nc,fa2
        scf
        ret
fa2:    inc ix
        djnz fa1
        or a
        ret

killalien: ld (ix+112),0
        ld hl,nalive
        dec (hl)
        call explclear
        ld e,(ix+0)
        ld d,(ix+56)
        ld a,e
        ld (expx),a
        ld a,d
        ld (expy),a
        push de
        ld hl,box12
        ld b,8
        call spr_and
        pop de
        ld hl,sprexp
        ld b,8
        call spr_or
        ld a,16
        ld (expt),a
        push ix                 ; puntos segun la fila: 10, 20 o 30
        pop hl
        ld a,l
        ld b,1
        cp 22
        jr c,ka1
        inc b
        cp 44
        jr c,ka1
        inc b
ka1:    ld a,b
        call addscore
        ld a,2
        jp sfxstart

explupd: ld a,(expt)
        or a
        ret z
        dec a
        ld (expt),a
        ret nz
explerase: ld a,(expx)
        ld e,a
        ld a,(expy)
        ld d,a
        ld hl,box12
        ld b,8
        jp spr_and
explclear: ld a,(expt)
        or a
        ret z
        xor a
        ld (expt),a
        jr explerase

; ---------------------------------------------------------------------
;  Formacion: mueve un invasor por fotograma
; ---------------------------------------------------------------------
alienstep: ld a,(nalive)
        or a
        ret z
        ld a,(aidx)
as1a:   cp NAL
        jr c,as2
        call cycleend
        xor a
as2:    ld e,a
        ld d,0
        ld ix,AX
        add ix,de
        ld a,(ix+112)
        or a
        jr nz,as3
        ld a,e
        inc a
        jr as1a
as3:    ld a,e
        inc a
        ld (aidx),a
        ld e,(ix+0)
        ld d,(ix+56)
        ld hl,box12
        ld b,8
        call spr_and
        ld a,(drop)
        or a
        jr z,as4
        ld a,(ix+56)
        add a,8
        ld (ix+56),a
        cp SHIPY
        jr c,as5
        ld a,2                  ; han llegado a la fila del canon
        ld (state),a
        jr as5
as4:    ld a,(dir)
        add a,(ix+0)
        ld (ix+0),a
as5:    push ix
        pop hl
        ld a,l
        call alspr
        ld e,(ix+0)
        ld d,(ix+56)
        ld b,8
        jp spr_or

; Todos los invasores se han movido una vez
cycleend: ld a,(drop)
        or a
        jr z,ce1
        xor a                   ; acaba un descenso: cambia de sentido
        ld (drop),a
        ld a,(dir)
        neg
        ld (dir),a
        call fmcolor
        jr ce3
ce1:    ld ix,AX                ; toca algun borde?
        ld b,NAL
        ld c,255
        ld d,0
ce2:    ld a,(ix+112)
        or a
        jr z,ce2b
        ld a,(ix+0)
        cp c
        jr nc,ce2a
        ld c,a
ce2a:   cp d
        jr c,ce2b
        ld d,a
ce2b:   inc ix
        djnz ce2
        ld a,(dir)
        bit 7,a
        jr nz,ce2c
        ld a,d
        cp 232
        jr c,ce3
        jr ce2d
ce2c:   ld a,c
        cp 10
        jr nc,ce3
ce2d:   ld a,1
        ld (drop),a
ce3:    ld a,(anim)
        xor 1
        ld (anim),a
        call calclow
        ld a,(sfxt)             ; la marcha suena si no hay otro efecto
        or a
        ret nz
        ld a,(mgap)
        or a
        ret nz
        ld a,5
        ld (mgap),a
        ld a,3
        jp sfxstart

; y del invasor vivo mas bajo
calclow: ld ix,AX
        ld b,NAL
        ld c,0
cl1:    ld a,(ix+112)
        or a
        jr z,cl2
        ld a,(ix+56)
        cp c
        jr c,cl2
        ld c,a
cl2:    inc ix
        djnz cl1
        ld a,c
        ld (lowy),a
        ret

; ---------------------------------------------------------------------
;  Balas de los invasores (hasta 3: on, x, y, tipo, paso)
;  on: 0 libre, 1 sin dibujar todavia, 2 dibujada
; ---------------------------------------------------------------------
alienfire: ld a,(firet)
        or a
        jr z,af1
        dec a
        ld (firet),a
        ret
af1:    ld a,(lowy)             ; en la ultima fila no disparan
        cp LASTY
        ret nc
        ld ix,abtab
        ld b,3
af2:    ld a,(ix+0)
        or a
        jr z,af3
        ld de,5
        add ix,de
        djnz af2
        ret
af3:    ld a,(aftype)
        inc a
        cp 3
        jr c,af4
        xor a
af4:    ld (aftype),a
        or a
        jr nz,af5
        call targetcol          ; una de cada tres apunta al canon
        jr c,af6
af5:    call rnd
        and 15
        cp 11
        jr c,af6
        sub 5
af6:    call colbottom
        ret nc
        ld hl,AX
        add hl,de
        ld a,(hl)
        add a,4
        ld (ix+1),a
        ld hl,AY
        add hl,de
        ld a,(hl)
        add a,6
        ld (ix+2),a
        ld a,(aftype)
        ld (ix+3),a
        ld (ix+4),0
        ld (ix+0),1
        ld a,(firedel)
        ld b,a
        call rnd
        and 15
        add a,b
        ld (firet),a
        ret

; A = columna -> acarreo y E = indice del invasor vivo mas bajo de la columna
colbottom: ld e,a
        ld d,0
        ld b,5
cb1:    ld hl,AL
        add hl,de
        ld a,(hl)
        or a
        jr nz,cb2
        ld a,e
        add a,11
        ld e,a
        djnz cb1
        or a
        ret
cb2:    scf
        ret

; Columna que tiene un invasor sobre el canon -> acarreo y A
targetcol: ld a,(px)
        add a,7
        ld c,a
        ld e,0
tc1:    ld d,0
        ld hl,AL
        add hl,de
        ld a,(hl)
        or a
        jr z,tc2
        ld hl,AX
        add hl,de
        ld a,c
        sub (hl)
        cp 12
        jr c,tc3
tc2:    inc e
        ld a,e
        cp NAL
        jr c,tc1
        or a
        ret
tc3:    ld a,e
tc4:    sub 11
        jr nc,tc4
        add a,11
        scf
        ret

aberase: push bc
        ld d,(ix+2)
        ld e,(ix+1)
        ld hl,abbox
        ld b,7
        call spr_and
        pop bc
        ret

abullets: ld ix,abtab
        ld b,3
ab1:    push bc
        ld a,(ix+0)
        or a
        call nz,abone
        pop bc
        ld a,(state)
        or a
        ret nz
        ld de,5
        add ix,de
        djnz ab1
        ret

abone:  cp 2
        call z,aberase
        ld a,(abspeed)
        add a,(ix+2)
        ld (ix+2),a
        cp 176
        jr c,ao1
        ld (ix+0),0             ; llega al suelo
        ret
ao1:    ld d,a
        ld e,(ix+1)
        ld a,1
        ld (tdir),a
        ld b,7
        ld c,$E0
        call tst
        jr c,abhit
        ld a,(ix+4)
        xor 1
        ld (ix+4),a
        ld a,(ix+3)             ; sprite = abspr + (tipo*2+paso)*14
        add a,a
        add a,(ix+4)
        ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        or a
        sbc hl,de
        sbc hl,de
        ld de,abspr
        add hl,de
        ld e,(ix+1)
        ld d,(ix+2)
        ld b,7
        call spr_or
        ld (ix+0),2
        ret
abhit:  ld (hity),a
        ld (ix+0),0
        ld a,(pbon)             ; contra la bala del canon
        or a
        jr z,ah1
        ld a,(pbx)
        inc a
        sub (ix+1)
        cp 5
        jr nc,ah1
        ld a,(pby)
        ld b,a
        ld a,(hity)
        add a,2
        sub b
        cp 8
        jr nc,ah1
        call pberase
        xor a
        ld (pbon),a
        ret
ah1:    ld a,(hity)
        cp SHIPY
        jr c,ah2
        ld a,(px)               ; contra el canon
        ld b,a
        ld a,(ix+1)
        inc a
        sub b
        cp 16
        ret nc
        ld a,1
        ld (state),a
        ret
ah2:    cp BUNKY                ; contra un bloque: lo desgasta hacia abajo
        ret c
        cp BUNKY+16
        ret nc
        ld d,a
        ld a,(ix+1)
        sub 2
        ld e,a
        ld hl,splash
        ld b,8
        jp spr_and

clearbullets: call pberase
        xor a
        ld (pbon),a
        ld ix,abtab
        ld b,3
cbl1:   ld a,(ix+0)
        cp 2
        call z,aberase
        ld (ix+0),0
        ld de,5
        add ix,de
        djnz cbl1
        ret

; ---------------------------------------------------------------------
;  Nave roja: cruza cada ~18 s si quedan 8 invasores o mas y ya se han
;  hecho 9 disparos en la pantalla.
;  Su valor sale de una tabla de 15 que avanza con cada disparo y vuelve
;  al principio en cada pantalla, como en la maquina: el disparo 23 de la
;  pantalla vale 300 y luego cada 15 (38, 53...). Como no sale antes del
;  disparo 9, el disparo 8 (que tambien cae en el 300) nunca la alcanza.
; ---------------------------------------------------------------------
ufoupd: ld a,(ufost)
        or a
        jr z,uu1
        dec a
        ld (ufost),a
        jr nz,uu1
        ld a,(ufoc)             ; borra los puntos
        ld c,a
        ld b,2
        ld a,' '
        call printc
        ld a,' '
        call printc
        ld a,' '
        call printc
uu1:    ld a,(ufoon)
        or a
        jr nz,uu3
        ld hl,(ufot)
        dec hl
        ld (ufot),hl
        ld a,h
        or l
        ret nz
        ld hl,900
        ld (ufot),hl
        ld a,(nalive)
        cp 8
        ret c
        ld a,(shots)            ; antes del disparo 9 de la pantalla no sale
        cp 9
        ret c
        ld a,(ufost)
        or a
        ret nz
        ld a,1
        ld (ufoon),a
        ld a,(shots)            ; sale por un lado o por otro segun los disparos
        and 1
        jr nz,uu2
        xor a
        ld (ufox),a
        ld a,1
        ld (ufod),a
        jr drawufo
uu2:    ld a,240
        ld (ufox),a
        ld a,255
        ld (ufod),a
        jr drawufo
uu3:    call ufoerase
        ld a,(ufod)
        ld b,a
        ld a,(ufox)
        add a,b
        ld (ufox),a
        cp 241
        jr c,drawufo
        xor a
        ld (ufoon),a
        ret
drawufo: ld a,(ufox)
        ld e,a
        ld d,UFOY
        ld hl,sprufo
        ld b,8
        jp spr_or
ufoerase: ld a,(ufox)
        ld e,a
        ld d,UFOY
        ld hl,box16
        ld b,8
        jp spr_and
ufooff: ld a,(ufoon)
        or a
        ret z
        xor a
        ld (ufoon),a
        jr ufoerase

ufohit: call ufoerase
        xor a
        ld (ufoon),a
        ld a,(shotidx)
        ld e,a
        ld d,0
        ld hl,ufotab
        add hl,de
        ld a,(hl)
        push af
        call addscore
        pop af
        ld l,a                  ; puntos = valor * 10
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl
        ld a,(ufox)
        add a,2
        rrca
        rrca
        rrca
        and 31
        cp 30
        jr c,uh1
        ld a,29
uh1:    ld (ufoc),a
        ld c,a
        ld b,2
        ld a,h
        or a
        jr nz,uh2
        ld a,l
        cp 100
        jr nc,uh2
        ld a,' '
        call printc
        jr uh3
uh2:    ld de,100
        call pdig
uh3:    ld de,10
        call pdig
        ld a,l
        add a,'0'
        call printc
        ld a,60
        ld (ufost),a
        ld a,5
        jp sfxstart

; ---------------------------------------------------------------------
;  Muerte del canon
; ---------------------------------------------------------------------
death:  call clearbullets
        call ufooff
        ld b,48
de1:    push bc
        halt
        call erasecan
        pop bc
        push bc
        ld a,b
        and 4
        ld hl,sprdie1
        jr z,de2
        ld hl,sprdie2
de2:    ld a,(px)
        ld e,a
        ld d,SHIPY
        ld b,8
        call spr_or
        call snoise
        pop bc
        djnz de1
        call erasecan
        ld hl,lives
        dec (hl)
        call drawlives
        ld b,40
de3:    halt
        djnz de3
        ld a,16
        ld (px),a
        ld a,(lives)
        or a
        ret z
        ld a,60
        ld (firet),a
        jp drawcan

; ---------------------------------------------------------------------
;  Sonido (beeper). Un efecto a la vez; la nave roja suena si no hay otro
;  1 disparo, 2 invasor alcanzado, 3 nota de la marcha, 5 nave roja alcanzada, 6 vida extra
; ---------------------------------------------------------------------
sfxstart: ld (sfxty),a
        ld e,a
        ld d,0
        ld hl,sfxlen-1
        add hl,de
        ld a,(hl)
        ld (sfxt),a
        ret

sound:  ld a,(mgap)
        or a
        jr z,so0
        dec a
        ld (mgap),a
so0:    ld a,(sfxt)
        or a
        jr z,soufo
        dec a
        ld (sfxt),a
        ld c,a
        ld a,(sfxty)
        cp 1
        jr z,sshot
        cp 2
        jr z,snoise
        cp 3
        jr z,smarch
        cp 5
        jr z,sufohit
        ld a,c                  ; vida extra
        add a,a
        add a,20
        ld c,a
        ld b,12
        jr tone
soufo:  ld a,(ufoon)
        or a
        ret z
        ld a,(ufox)
        and 7
        add a,a
        add a,a
        add a,20
        ld c,a
        ld b,6
        jr tone
sshot:  ld a,7
        sub c
        add a,a
        add a,a
        add a,a
        add a,24
        ld c,a
        ld b,8
        jr tone
sufohit: ld a,c
        and 3
        add a,a
        add a,a
        add a,a
        add a,a
        add a,20
        ld c,a
        ld b,10
        jr tone
smarch: ld a,(march)
        inc a
        and 3
        ld (march),a
        ld e,a
        ld d,0
        ld hl,mnotes
        add hl,de
        ld c,(hl)
        ld b,2
tonel:  ld a,$10
        out ($FE),a
        ld d,c
tl2:    ex (sp),hl
        ex (sp),hl
        dec d
        jr nz,tl2
        xor a
        out ($FE),a
        ld d,c
tl3:    ex (sp),hl
        ex (sp),hl
        dec d
        jr nz,tl3
        djnz tonel
        ret
snoise: ld b,120
sn1:    call rnd
        and $10
        out ($FE),a
        djnz sn1
        xor a
        out ($FE),a
        ret
; B = ciclos, C = medio periodo
tone:   ld a,$10
        out ($FE),a
        ld d,c
tn2:    dec d
        jr nz,tn2
        xor a
        out ($FE),a
        ld d,c
tn3:    dec d
        jr nz,tn3
        djnz tone
        ret

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
sfxlen: db 8,10,1,0,20,30
mnotes: db 150,135,120,110
rowattr: db $44,$44,$41,$41,$46         ; verde, verde, azul, azul, amarillo
lvloff: db 0,1,2,3,4,4,5,5
bunkx:  db 4,14,24
; Valores de la nave roja / 10: el puesto avanza con cada disparo del canon
ufotab: db 10,5,5,10,15,10,10,5,30,10,10,10,5,15,10

txtpts: db "PUNTOS",0
txtrec: db "RECORD",0
txtniv: db "NIVEL ",0
txtready: db "PREPARADO",0
txtblank: db "         ",0

; Invasores: 12 pixeles de ancho, dos pasos de animacion
; Verde (filas de abajo, 10 puntos)
spr0a:  db %00011111,%10000000
        db %01111111,%11100000
        db %11001111,%00110000
        db %11111111,%11110000
        db %00111001,%11000000
        db %01100110,%01100000
        db %11000000,%00110000
        db %01000000,%00100000
spr0b:  db %00011111,%10000000
        db %01111111,%11100000
        db %11001111,%00110000
        db %11111111,%11110000
        db %00111001,%11000000
        db %00100110,%01000000
        db %00100000,%01000000
        db %00010000,%10000000
; Azul (filas del medio, 20 puntos)
spr1a:  db %00001001,%00000000
        db %00000110,%00000000
        db %00111111,%11000000
        db %01111111,%11100000
        db %11011001,%10110000
        db %01111111,%11100000
        db %00100110,%01000000
        db %01001001,%00100000
spr1b:  db %00010000,%10000000
        db %00000110,%00000000
        db %00111111,%11000000
        db %01111111,%11100000
        db %11101111,%01110000
        db %01111111,%11100000
        db %01001001,%00100000
        db %00100110,%01000000
; Amarillo (fila de arriba, 30 puntos)
spr2a:  db %00001111,%00000000
        db %00111111,%11000000
        db %00101111,%01000000
        db %00111111,%11000000
        db %00010110,%10000000
        db %00001111,%00000000
        db %00010000,%10000000
        db %00100000,%01000000
spr2b:  db %00001111,%00000000
        db %00111111,%11000000
        db %00110110,%11000000
        db %00111111,%11000000
        db %00010110,%10000000
        db %00001111,%00000000
        db %00001001,%00000000
        db %00001001,%00000000
sprexp: db %10010000,%10010000
        db %01001001,%00100000
        db %00100000,%01000000
        db %11000000,%00110000
        db %00100000,%01000000
        db %01001001,%00100000
        db %10010000,%10010000
        db 0,0
sprufo: db %00000111,%11100000
        db %00011111,%11111000
        db %00111111,%11111100
        db %01100110,%01100110
        db %11111111,%11111111
        db %00111001,%10011100
        db %00010000,%00001000
        db 0,0
sprcan: db %00000001,%00000000
        db %00000011,%10000000
        db %00000011,%10000000
        db %00011111,%11110000
        db %01111111,%11111100
        db %11111111,%11111110
        db %11111111,%11111110
        db %11111111,%11111110
sprdie1: db %00100001,%00010000
        db %00001000,%00100000
        db %00100110,%10010000
        db %01011111,%11001000
        db %00111111,%11100000
        db %01111111,%11110100
        db %11111111,%11111100
        db %11111111,%11111110
sprdie2: db %10000010,%00001000
        db %00010000,%01000000
        db %01000101,%00010000
        db %00010111,%10001000
        db %01110111,%11000000
        db %00111111,%11110010
        db %01111111,%11111100
        db %11111111,%11111110
box12:  db $FF,$F0,$FF,$F0,$FF,$F0,$FF,$F0,$FF,$F0,$FF,$F0,$FF,$F0,$FF,$F0
box16:  db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
pbspr:  db $80,0,$80,0,$80,0,$80,0
abbox:  db $E0,0,$E0,0,$E0,0,$E0,0,$E0,0,$E0,0,$E0,0
; Balas de los invasores: 3 tipos x 2 pasos x 7 filas
abspr:  db $40,0,$80,0,$40,0,$20,0,$40,0,$80,0,$40,0
        db $40,0,$20,0,$40,0,$80,0,$40,0,$20,0,$40,0
        db $40,0,$40,0,$60,0,$40,0,$C0,0,$40,0,$40,0
        db $40,0,$40,0,$C0,0,$40,0,$60,0,$40,0,$40,0
        db $40,0,$40,0,$40,0,$40,0,$40,0,$E0,0,$40,0
        db $E0,0,$40,0,$40,0,$40,0,$40,0,$40,0,$40,0
; Mordisco que dejan las balas en los bloques. La columna central (bit $10)
; se borra en todas las filas, y la primera y la ultima fila borran las tres
; centrales ($38): ahi esta el pixel que ha tocado la bala (abajo el de la
; del canon, arriba el de la de los invasores). Si quedara, la siguiente bala
; chocaria en el mismo sitio y el bloque no se podria atravesar nunca.
splash: db $B9,0,$3A,0,$7C,0,$FE,0,$7F,0,$3C,0,$56,0,$B9,0
; Bloque de defensa: 24 x 16 pixeles
bunker: db $03,$FF,$C0
        db $0F,$FF,$F0
        db $3F,$FF,$FC
        db $7F,$FF,$FE
        db $FF,$FF,$FF
        db $FF,$FF,$FF
        db $FF,$FF,$FF
        db $FF,$FF,$FF
        db $FF,$FF,$FF
        db $FF,$FF,$FF
        db $FF,$FF,$FF
        db $FF,$FF,$FF
        db $FE,$00,$7F
        db $FC,$00,$3F
        db $F8,$00,$1F
        db $F8,$00,$1F

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:  dw 1
score:  dw 0
ufot:   dw 0
lives:  db 0
level:  db 0
bonus:  db 0
shotidx: db 0
shots:  db 0
state:  db 0
keys:   db 0
px:     db 0
pbon:   db 0
pbdrawn: db 0
pbx:    db 0
pby:    db 0
hity:   db 0
nalive: db 0
aidx:   db 0
dir:    db 0
drop:   db 0
anim:   db 0
lowy:   db 0
firet:  db 0
firedel: db 0
abspeed: db 0
aftype: db 0
expt:   db 0
expx:   db 0
expy:   db 0
ufoon:  db 0
ufox:   db 0
ufod:   db 0
ufost:  db 0
ufoc:   db 0
sfxt:   db 0
sfxty:  db 0
mgap:   db 0
march:  db 0
bsh:    db 0
bcol:   db 0
by:     db 0
tm0:    db 0
tm1:    db 0
tdir:   db 0
abtab:  ds 15

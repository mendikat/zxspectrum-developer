; =====================================================================
;  GALAXIANS - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde GALAXIANS.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara tablas, sprites desplazados, estrellas y GDU A-L
;    49155  juega una partida completa; devuelve en BC los puntos / 10
;    49158  mueve las estrellas y lee las teclas (para la presentacion)
;    49161  colorea el cielo (tinta al azar en las filas 1-22)
;    49164  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;    49166  dibuja el motivo de la portada (figuras del juego)
;
;  Pantalla: fila 0 marcador, filas 3-8 la formacion, nave en y=176,
;  fila 23 naves de reserva y banderas de oleada.
;  Todo se dibuja con OR y se borra poniendo los bytes a cero; la
;  formacion se repinta entera (una fila por fotograma), asi que
;  cualquier hueco que deje otro objeto dura como mucho 6 fotogramas.
; =====================================================================

LTLO    EQU $F000       ; byte bajo de la direccion de cada linea (y = 0-191)
LTLOH   EQU $F0
SHIFTED EQU $E000       ; sprites desplazados 0-7 pixeles: 14 x 8 x 24 bytes
ATTRS   EQU $5800
UDG     EQU 65368
NSPR    EQU 14
NSTARS  EQU 24
NDIV    EQU 7           ; atacantes a la vez
NBOMB   EQU 4
NFX     EQU 4
SHIPY   EQU 176
VMAX    EQU $0180       ; velocidad lateral maxima en picado (8.8)
CALMT   EQU 160         ; fotogramas de calma tras derribar un capitan en vuelo

; Registro de un atacante (DREC bytes, apuntado por IX)
DST     EQU 0           ; estado: 0 libre, 1 despega, 2 picado, 3 vuelve
DT      EQU 1           ; tipo: 0 capitan, 1 escolta, 2 morado, 3 azul
DSL     EQU 2           ; hueco en la formacion (0-59)
DXL     EQU 3           ; x (8.8)
DXH     EQU 4
DY      EQU 5           ; y (8.8)
DYF     EQU 6
DVL     EQU 7           ; velocidad lateral (8.8 con signo)
DVH     EQU 8
DC      EQU 9           ; paso del despegue
DL      EQU 10          ; capitan al que escolta (indice+1, 0 ninguno)
DO      EQU 11          ; separacion lateral respecto al capitan
DPX     EQU 12          ; donde se dibujo
DPY     EQU 13
DD      EQU 14          ; 1 si esta dibujado
DDIR    EQU 15          ; lado del despegue (1 o 255)
DIX     EQU 16         ; su indice+1
DR      EQU 17          ; fila y columna del hueco
DCL     EQU 18
DREC    EQU 20

        ORG 49152
        jp setup
        jp game
        jp titlefx
        jp colorsky
hiscore: dw 0
        jp titleart     ; 49166: dibuja el motivo de la portada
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
        db 110,11,1,1,$45
        db $08
        db 104,13,2,7,$46
        db $09,$00,$06,$00,$7F,$E0,$EF,$70,$FF,$F0,$2F,$40,$60,$60
        db 104,17,2,7,$46
        db $09,$00,$06,$00,$7F,$E0,$EF,$70,$FF,$F0,$2F,$40,$60,$60
        db 107,25,1,1,$42
        db $10
        db 107,27,1,1,$47
        db $40
        db 119,4,1,1,$41
        db $10
        db 118,7,1,1,$46
        db $01
        db 112,10,11,7,$42
        db $02,$00,$42,$00,$42,$00,$42,$00,$42,$00,$40,$03,$18,$C3,$18,$C3
        db $18,$C3,$18,$C3,$18,$C0,$01,$DB,$81,$DB,$81,$DB,$81,$DB,$81,$DB
        db $80,$00,$FF,$00,$FF,$00,$FF,$00,$FF,$00,$FF,$00,$01,$BD,$81,$BD
        db $81,$BD,$81,$BD,$81,$BD,$80,$03,$18,$C3,$18,$C3,$18,$C3,$18,$C3
        db $18,$C0,$02,$00,$42,$00,$42,$00,$42,$00,$42,$00,$40
        db 113,26,1,1,$45
        db $02
        db 120,8,15,7,$43
        db $00,$18,$00,$18,$00,$18,$00,$18,$00,$18,$00,$18,$00,$18,$00,$00
        db $3C,$00,$3C,$00,$3C,$00,$3C,$00,$3C,$00,$3C,$00,$3C,$00,$02,$66
        db $42,$66,$42,$66,$42,$66,$42,$66,$42,$66,$42,$66,$40,$03,$7E,$C3
        db $7E,$C3,$7E,$C3,$7E,$C3,$7E,$C3,$7E,$C3,$7E,$C0,$01,$FF,$81,$FF
        db $81,$FF,$81,$FF,$81,$FF,$81,$FF,$81,$FF,$80,$00,$66,$00,$66,$00
        db $66,$00,$66,$00,$66,$00,$66,$00,$66,$00,$00,$C3,$00,$C3,$00,$C3
        db $00,$C3,$00,$C3,$00,$C3,$00,$C3,$00
        db 131,5,1,1,$44
        db $08
        db 128,6,19,7,$45
        db $01,$00,$81,$00,$81,$00,$81,$00,$81,$00,$81,$00,$81,$00,$81,$00
        db $81,$00,$80,$00,$81,$00,$81,$00,$81,$00,$81,$00,$81,$00,$81,$00
        db $81,$00,$81,$00,$81,$00,$00,$FF,$00,$FF,$00,$FF,$00,$FF,$00,$FF
        db $00,$FF,$00,$FF,$00,$FF,$00,$FF,$00,$01,$BD,$81,$BD,$81,$BD,$81
        db $BD,$81,$BD,$81,$BD,$81,$BD,$81,$BD,$81,$BD,$80,$03,$FF,$C3,$FF
        db $C3,$FF,$C3,$FF,$C3,$FF,$C3,$FF,$C3,$FF,$C3,$FF,$C3,$FF,$C0,$02
        db $81,$42,$81,$42,$81,$42,$81,$42,$81,$42,$81,$42,$81,$42,$81,$42
        db $81,$40,$00,$66,$00,$66,$00,$66,$00,$66,$00,$66,$00,$66,$00,$66
        db $00,$66,$00,$66,$00
        db 134,27,2,2,$42
        db $80,$10,$C6,$30
        db 139,2,1,1,$47
        db $01
        db 140,3,1,1,$45
        db $01
        db 138,4,1,1,$41
        db $04
        db 139,6,1,1,$46
        db $40
        db 140,7,1,1,$43
        db $08
        db 137,15,1,4,$47
        db $08,$08,$08,$08
        db 141,23,1,1,$41
        db $10
        db 136,27,2,5,$42
        db $76,$E0,$3F,$C0,$6F,$60,$C6,$30,$80,$10
        db 144,14,3,8,$47
        db $00,$20,$00,$00,$20,$00,$00,$70,$00,$00,$50,$00,$02,$FA,$00,$06
        db $FB,$00,$0F,$FF,$80,$0C,$89,$80
        db 145,25,1,1,$41
        db $20
        db 255
; ---- TITLEART END

; ---------------------------------------------------------------------
;  Preparacion
; ---------------------------------------------------------------------
setup:  ld a,r
        ld l,a
        ld h,$5A
        ld (rseed),hl
        call mklines
        call preshift
        call initstars
        ; GDU A-J: mitades izquierda y derecha de capitan, escolta, morado, azul y nave
        ld hl,sprites
        ld de,UDG
        ld b,5
su1:    push bc
        push hl
        ld b,8
su2:    ld a,(hl)
        ld (de),a
        inc hl
        inc hl
        inc de
        djnz su2
        pop hl
        push hl
        inc hl
        ld b,8
su3:    ld a,(hl)
        ld (de),a
        inc hl
        inc hl
        inc de
        djnz su3
        pop hl
        ld bc,32
        add hl,bc
        pop bc
        djnz su1
        ; GDU K-L: nave pequena y bandera
        ld hl,glyphs
        ld bc,16
        ldir
        ret

; Tabla con la direccion de cada linea de pantalla
mklines: ld hl,LTLO
        ld b,0
ml1:    ld a,b
        and 7
        ld d,a
        ld a,b
        and $C0
        rrca
        rrca
        rrca
        or d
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

; Cada sprite de 16x8 se guarda desplazado 0-7 pixeles (24 bits por fila)
preshift: ld hl,sprites
        ld de,SHIFTED
        ld b,NSPR
ps1:    push bc
        ld c,0
ps2:    push hl
        ld b,8
ps3:    push bc
        push hl
        ld a,(hl)
        inc hl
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
        inc hl
        pop bc
        djnz ps3
        pop hl
        inc c
        ld a,c
        cp 8
        jr nz,ps2
        ld bc,16
        add hl,bc
        pop bc
        djnz ps1
        ret

; Estrellas: fila, columna, velocidad, direccion (2 bytes) y mascara
initstars: ld ix,startab
        ld b,NSTARS
is1:    call rnd
        and 127
        ld c,a
        call rnd
        and 31
        add a,c
        add a,8
        ld (ix+0),a
        call rnd
        ld (ix+1),a
        and 7
        ld c,a
        inc c
        ld a,$80
        jr is3
is2:    rrca
is3:    dec c
        jr nz,is2
        ld (ix+5),a
        call rnd
        and 1
        inc a
        ld (ix+2),a
        ld (ix+4),0
        ld de,6
        add ix,de
        djnz is1
        ret

; Numero al azar en A (xorshift de 16 bits); conserva el resto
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

; Cielo: tinta al azar con brillo en las filas 1-22
colorsky: ld hl,ATTRS+32
        ld bc,704
cs1:    call rnd
        and 7
        jr nz,cs2
        ld a,7
cs2:    or 64
        ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,cs1
        ret

titlefx: call stars
        call input
        ld c,a
        ld b,0
        ret

; ---------------------------------------------------------------------
;  Estrellas: cada una baja 1-2 pixeles; solo se pinta en bytes vacios
;  y solo se borra si sigue siendo ella sola
; ---------------------------------------------------------------------
stars:  ld ix,startab
        ld b,NSTARS
st1:    ld l,(ix+3)
        ld h,(ix+4)
        ld a,h
        or a
        jr z,st2
        ld a,(hl)
        cp (ix+5)
        jr nz,st2
        ld (hl),0
st2:    ld a,(ix+0)
        add a,(ix+2)
        cp 176
        jr c,st3
        sub 168
st3:    ld (ix+0),a
        ld l,a
        ld h,LTLOH
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ld a,(ix+1)
        rrca
        rrca
        rrca
        and 31
        or l
        ld l,a
        ld a,(hl)
        or a
        jr nz,st4
        ld a,(ix+5)
        ld (hl),a
        ld (ix+3),l
        ld (ix+4),h
        jr st5
st4:    ld (ix+4),0
st5:    ld de,6
        add ix,de
        djnz st1
        ret

; ---------------------------------------------------------------------
;  Teclado: devuelve A con bit0 izquierda, bit1 derecha, bit2 disparo
;  Izquierda O Z 5, derecha P X 8, disparo ESPACIO M 0
; ---------------------------------------------------------------------
input:  ld c,0
        ld a,$DF
        in a,($FE)
        rra
        jr c,in1
        set 1,c
in1:    rra
        jr c,in2
        set 0,c
in2:    ld a,$EF
        in a,($FE)
        rra
        jr c,in3
        set 2,c
in3:    rra
        rra
        jr c,in4
        set 1,c
in4:    ld a,$F7
        in a,($FE)
        and $10
        jr nz,in5
        set 0,c
in5:    ld a,$7F
        in a,($FE)
        rra
        jr c,in6
        set 2,c
in6:    and 2
        jr nz,in7
        set 2,c
in7:    ld a,$FE
        in a,($FE)
        rra
        rra
        jr c,in8
        set 0,c
in8:    rra
        jr c,in9
        set 1,c
in9:    ld a,c
        ret

; ---------------------------------------------------------------------
;  Dibujo
; ---------------------------------------------------------------------

; HL = datos del sprite A desplazado (E and 7) pixeles
sprptr: ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,e
        and 7
        or l
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,SHIFTED
        add hl,de
        ret

; Sprite A en x=E (0-232), y=D (0-184), con OR
drawspr: push de
        call sprptr
        pop de
        ex de,hl
        ld a,l
        rrca
        rrca
        rrca
        and 31
        ld c,a
        ld a,h
        ld b,8
dsp1:   push af
        ld l,a
        ld h,LTLOH
        ld a,(hl)
        inc h
        ld h,(hl)
        add a,c
        ld l,a
        ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc l
        ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc l
        ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        pop af
        inc a
        djnz dsp1
        ret

; Borra los 3 bytes x 8 lineas de un sprite en x=E, y=D
erasespr: ld a,e
        rrca
        rrca
        rrca
        and 31
        ld c,a
        ld a,d
        ld b,8
esp1:   ld e,a
        ld l,a
        ld h,LTLOH
        ld a,(hl)
        inc h
        ld h,(hl)
        add a,c
        ld l,a
        xor a
        ld (hl),a
        inc l
        ld (hl),a
        inc l
        ld (hl),a
        ld a,e
        inc a
        djnz esp1
        ret

; Color A en las casillas que ocupa la figura (x+2..x+13, y..y+6)
sprattr: ld (sacol),a
        ld a,e
        add a,2
        rrca
        rrca
        rrca
        and 31
        ld c,a
        ld a,e
        add a,13
        rrca
        rrca
        rrca
        and 31
        sub c
        inc a
        ld b,a
        ld a,d
        and $F8
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld a,l
        add a,c
        ld l,a
        ld a,h
        add a,$58
        ld h,a
        ld a,(sacol)
        push bc
        push hl
sat1:   ld (hl),a
        inc hl
        djnz sat1
        pop hl
        pop bc
        ld a,d
        and 7
        cp 2
        ret c
        ld de,32
        add hl,de
        ld a,(sacol)
sat2:   ld (hl),a
        inc hl
        djnz sat2
        ret

; Mascara C y columna E de un punto en x=E (para disparos y bombas)
linexy: ld a,e
        and 7
        ld b,a
        inc b
        ld a,$80
        jr lx2
lx1:    rrca
lx2:    djnz lx1
        ld c,a
        ld a,e
        rrca
        rrca
        rrca
        and 31
        ld e,a
        ret

; Raya vertical de 4 pixeles en x=E, y=D
drawline: call linexy
        ld b,4
dl1:    ld l,d
        ld h,LTLOH
        ld a,(hl)
        inc h
        ld h,(hl)
        add a,e
        ld l,a
        ld a,(hl)
        or c
        ld (hl),a
        inc d
        djnz dl1
        ret

eraseline: call linexy
        ld a,c
        cpl
        ld c,a
        ld b,4
el1:    ld l,d
        ld h,LTLOH
        ld a,(hl)
        inc h
        ld h,(hl)
        add a,e
        ld l,a
        ld a,(hl)
        and c
        ld (hl),a
        inc d
        djnz el1
        ret

; Fila r (A) de la formacion: limpia la franja, pone su color y pinta los que estan
band:   ld (bnr),a
        add a,a
        add a,a
        add a,a
        add a,24
        ld (bny),a
        ld d,a
        ld b,8
bd1:    push bc
        push de
        ld l,d
        ld h,LTLOH
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ld d,h
        ld e,l
        inc de
        ld (hl),0
        ld bc,31
        ldir
        pop de
        inc d
        pop bc
        djnz bd1
        ld a,(bnr)
        ld e,a
        ld d,0
        ld hl,rowtype
        add hl,de
        ld a,(hl)
        ld (bnt),a
        ld e,a
        ld hl,typecol
        add hl,de
        ld c,(hl)
        ld a,(bnr)
        add a,3
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ATTRS
        add hl,de
        ld b,32
bd2:    ld (hl),c
        inc hl
        djnz bd2
        ld a,(bnr)
        ld e,a
        ld d,0
        ld hl,rowframe
        add hl,de
        ld a,(hl)
        xor 1
        ld (hl),a
        ld c,a
        ld a,(bnt)
        add a,a
        add a,c
        ld (bns),a
        ld hl,rowfx
        add hl,de
        ld a,(fx)
        ld (hl),a
        ld (bnx),a
        ld a,(bnr)
        ld b,a
        add a,a
        add a,a
        add a,b
        add a,a
        call formaddr
        ld b,10
bd3:    ld a,(hl)
        cp 1
        jr nz,bd4
        push hl
        push bc
        ld a,(bny)
        ld d,a
        ld a,(bnx)
        ld e,a
        ld a,(bns)
        call drawspr
        pop bc
        pop hl
bd4:    inc hl
        ld a,(bnx)
        add a,16
        ld (bnx),a
        djnz bd3
        ret

; HL = form + A
formaddr: ld hl,form
        add a,l
        ld l,a
        ret nc
        inc h
        ret

; ---------------------------------------------------------------------
;  Texto (fuente de la ROM; 128-129 nave pequena y bandera)
; ---------------------------------------------------------------------
printc: push bc
        push de
        push hl
        cp 128
        jr c,pc1
        sub 128
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,glyphs
        jr pc2
pc1:    ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,$3C00
pc2:    add hl,de
        ex de,hl
        ld a,b
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,LTLOH
        ld a,(hl)
        inc h
        ld h,(hl)
        add a,c
        ld l,a
        push bc
        ld b,8
pc3:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pc3
        pop bc
        ld l,b
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,l
        add a,c
        ld l,a
        ld a,h
        add a,$58
        ld h,a
        ld a,(pcolor)
        ld (hl),a
        pop hl
        pop de
        pop bc
        ret

; Texto en HL: 0 fin, 1 fila col = posicion, 2 color = color
printstr: ld a,(hl)
        inc hl
        or a
        ret z
        cp 1
        jr nz,pst1
        ld a,(hl)
        ld (prow),a
        inc hl
        ld a,(hl)
        ld (pcolm),a
        inc hl
        jr printstr
pst1:   cp 2
        jr nz,pst2
        ld a,(hl)
        ld (pcolor),a
        inc hl
        jr printstr
pst2:   ld bc,(pcolm)
        call printc
        inc c
        ld (pcolm),bc
        jr printstr

; HL (puntos / 10) en 6 cifras en la fila B, columna C
printnum: push bc
        ld de,numbuf
        ld bc,-10000
        call pnd
        ld bc,-1000
        call pnd
        ld bc,-100
        call pnd
        ld bc,-10
        call pnd
        ld a,l
        add a,'0'
        ld (de),a
        inc de
        ld a,'0'
        ld (de),a
        inc de
        xor a
        ld (de),a
        pop bc
        ld hl,numbuf
pn1:    ld a,(hl)
        or a
        ret z
        call printc
        inc hl
        inc c
        jr pn1
pnd:    ld a,'0'-1
pnd1:   inc a
        add hl,bc
        jr c,pnd1
        sbc hl,bc
        ld (de),a
        inc de
        ret

; Numero A (0-99) en la posicion de printstr
printbyte: ld b,'0'
pb1:    cp 10
        jr c,pb2
        sub 10
        inc b
        jr pb1
pb2:    add a,'0'
        ld c,a
        ld a,b
        cp '0'
        jr z,pb3
        push bc
        ld bc,(pcolm)
        call printc
        inc c
        ld (pcolm),bc
        pop bc
pb3:    ld a,c
        ld bc,(pcolm)
        jp printc

drawscore: ld a,66
        ld (pcolor),a
        ld hl,(score)
        ld bc,4
        jp printnum

drawhud: ld hl,hudtxt
        call printstr
        call drawscore
        ld hl,(hiscore)
        ld bc,15
        call printnum
drawlives: ld a,71
        ld (pcolor),a
        ld a,(lives)
        sub 1
        jr nc,dlv0
        xor a
dlv0:   ld e,a
        ld b,23
        ld c,0
dlv1:   ld a,c
        cp e
        ld a,128
        jr c,dlv2
        ld a,' '
dlv2:   call printc
        inc c
        ld a,c
        cp 6
        jr nz,dlv1
        ; banderas: una grande con un 10 por cada diez oleadas y una pequena por cada una de las demas
        ld a,66
        ld (pcolor),a
        ld c,8
dlv3:   ld a,' '
        call printc
        inc c
        ld a,c
        cp 32
        jr nz,dlv3
        ld a,(wave)
        ld d,0
dlv4:   cp 10
        jr c,dlv5
        sub 10
        inc d
        jr dlv4
dlv5:   ld e,a
        ld a,d
        cp 6
        jr c,dlv6
        ld d,5
dlv6:   ld c,31
        ld a,e
        or a
        jr z,dlv8
dlv7:   ld a,129
        call printc
        dec c
        dec e
        jr nz,dlv7
dlv8:   ld a,d
        or a
        ret z
dlv9:   dec c
        ld a,130
        call printc
        inc c
        ld a,131
        call printc
        dec c
        dec c
        dec c
        dec d
        jr nz,dlv9
        ret

; ---------------------------------------------------------------------
;  Sonido (un trocito por fotograma)
; ---------------------------------------------------------------------
sound:  ld a,(sfxt)
        or a
        ret z
        dec a
        ld (sfxt),a
        ld e,a
        ld a,(sfxk)
        cp 1
        jr nz,snd2
        ; disparo: pitido que baja
        ld a,6
        sub e
        add a,a
        add a,a
        add a,a
        add a,10
        ld e,a
        ld b,6
snd1:   ld a,16
        out ($FE),a
        ld c,e
snd1a:  dec c
        jr nz,snd1a
        xor a
        out ($FE),a
        ld c,e
snd1b:  dec c
        jr nz,snd1b
        djnz snd1
        ret
        ; explosion: ruido
snd2:   ld b,50
snd3:   ld a,r
        and 16
        out ($FE),a
        ld c,e
        inc c
snd4:   dec c
        jr nz,snd4
        djnz snd3
        xor a
        out ($FE),a
        ret

boom:   ld a,2
        ld (sfxk),a
        ld a,8
        ld (sfxt),a
        ret

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   ld hl,0
        ld (score),hl
        ld a,3
        ld (lives),a
        ld a,1
        ld (wave),a
        xor a
        ld (extra),a
        ld (sfxt),a
        ld (esc),a
gm1:    call wavestart
gm2:    call lifestart
gm3:    halt
        call drawphase
        call stars
        call sound
        call logic
        ld hl,(loops)
        inc hl
        ld (loops),hl
        ld a,(dead)
        or a
        jr nz,gm4
        ld a,(alive)
        or a
        jr nz,gm3
        call waveclear
        ld hl,wave
        inc (hl)
        jr gm1
gm4:    call deathseq
        ld hl,lives
        dec (hl)
        call drawlives
        ld a,(lives)
        or a
        jr nz,gm2
        call eraseall
        ld bc,(score)
        ret

; Nueva oleada: pantalla limpia, formacion completa y dificultad segun la oleada
wavestart: ld c,0
        ld b,192
ws1:    push bc
        ld l,c
        ld h,LTLOH
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ld d,h
        ld e,l
        inc de
        ld (hl),0
        ld bc,31
        ldir
        pop bc
        inc c
        djnz ws1
        call colorsky
        ; filas 0 y 23 en blanco con brillo y sin parpadeo (quita lo que dejo BASIC)
        ld hl,ATTRS
        ld b,32
wsa1:   ld (hl),71
        inc hl
        djnz wsa1
        ld hl,ATTRS+736
        ld b,32
wsa2:   ld (hl),71
        inc hl
        djnz wsa2
        ld hl,formpat
        ld de,form
        ld bc,60
        ldir
        ld hl,recs
        ld de,recs+1
        ld bc,recsend-recs-1
        ld (hl),0
        ldir
        ld a,46
        ld (alive),a
        ; los capitanes que escaparon en la oleada anterior vuelven (como mucho 4 en total)
        ld hl,alive
        ld a,(esc)
        or a
        jr z,wsx
        ld a,1
        ld (form+4),a
        inc (hl)
        ld a,(esc)
        cp 2
        jr c,wsx
        ld a,1
        ld (form+5),a
        inc (hl)
wsx:    xor a
        ld (esc),a
        call newtgt
        ld a,48
        ld (fx),a
        ld a,1
        ld (fdir),a
        ld a,3
        ld (fcnt),a
        ; dificultad: c = oleada-1 (hasta 15)
        ld a,(wave)
        dec a
        cp 16
        jr c,ws2
        ld a,15
ws2:    ld c,a
        add a,a
        add a,a
        add a,a
        ld b,a
        ld a,72
        sub b
        jr c,ws3
        cp 24
        jr nc,ws4
ws3:    ld a,24
ws4:    ld (lrate),a
        ld a,c
        srl a
        add a,3
        cp 8
        jr c,ws5
        ld a,7
ws5:    ld (maxdiv),a
        ld l,c
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,$0140
        add hl,de
        ld a,h
        cp 2
        jr c,ws6
        ld hl,$0240
ws6:    ld (vyl),hl
        ld a,c
        add a,4
        cp 13
        jr c,ws7
        ld a,12
ws7:    ld (firer),a
        ld b,0
ws8:    push bc
        ld a,b
        call band
        pop bc
        inc b
        ld a,b
        cp 6
        jr nz,ws8
        jp drawhud

; Nueva vida: nave en el centro y aviso de la oleada
lifestart: ld a,116
        ld (shipx),a
        xor a
        ld (dead),a
        ld a,60
        ld (ltimer),a
        ld hl,msgwave
        call printstr
        ld a,(wave)
        call printbyte
        ld hl,msgready
        call printstr
        ld b,90
ls1:    push bc
        halt
        call drawphase
        call stars
        pop bc
        djnz ls1
        ld hl,msgclr
        jp printstr

; La nave explota; luego todos vuelven a su sitio
deathseq: call erasephase
        call drawobjs
        ld b,48
dq1:    push bc
        halt
        call shippos
        call erasespr
        pop bc
        push bc
        call shippos
        ld a,b
        and 4
        ld a,70
        jr z,dq2
        ld a,66
dq2:    call sprattr
        pop bc
        push bc
        call shippos
        ld a,b
        rrca
        rrca
        and 1
        add a,12
        call drawspr
        pop bc
        push bc
        ld a,2
        ld (sfxk),a
        ld a,b
        srl a
        srl a
        inc a
        ld (sfxt),a
        call sound
        call stars
        pop bc
        djnz dq1
        call shippos
        call erasespr
        call eraseall
        ; los atacantes vuelven a la formacion
        ld ix,divers
        ld b,NDIV
dq3:    ld a,(ix+DST)
        or a
        jr z,dq4
        ld (ix+DST),0
        ld a,(ix+DSL)
        call formaddr
        ld (hl),1
dq4:    ld de,DREC
        add ix,de
        djnz dq3
        xor a
        ld (ndivs),a
        ld (gl),a
        ld (dead),a
        ld (calm),a
        ld b,0
dq5:    push bc
        ld a,b
        call band
        pop bc
        inc b
        ld a,b
        cp 6
        jr nz,dq5
        ld b,40
dq6:    halt
        push bc
        call stars
        pop bc
        djnz dq6
        ret

shippos: ld a,(shipx)
        ld e,a
        ld d,SHIPY
        ret

; Oleada destruida
waveclear: ld b,30
wc1:    push bc
        halt
        call drawphase
        call stars
        call sound
        call fxtick
        pop bc
        djnz wc1
        call eraseall
        ld hl,msgclear
        call printstr
        ld b,100
wc2:    push bc
        halt
        call stars
        pop bc
        djnz wc2
        ret

; Borra todo lo que se mueve y vacia bombas, disparo y efectos
eraseall: call erasephase
        ld a,(pop_t)
        or a
        call nz,popclear
        ld hl,bombs
        ld de,bombs+1
        ld bc,NBOMB*6+NFX*8-1
        ld (hl),0
        ldir
        xor a
        ld (bul_on),a
        ret

; ---------------------------------------------------------------------
;  Fotograma: borrar lo movil, repintar 2 filas de la formacion, dibujar
; ---------------------------------------------------------------------
drawphase: call erasephase
        ld a,(bandi)
        call band
        ld a,(bandi)
        inc a
        cp 6
        jr c,dph1
        xor a
dph1:   ld (bandi),a
        jp drawobjs

erasephase: ld ix,divers
        ld b,NDIV
ep1:    ld a,(ix+DD)
        or a
        jr z,ep2
        push bc
        ld d,(ix+DPY)
        ld e,(ix+DPX)
        call erasespr
        pop bc
        ld (ix+DD),0
ep2:    ld de,DREC
        add ix,de
        djnz ep1
        ld ix,fxtab
        ld b,NFX
ep3:    ld a,(ix+3)
        or a
        jr z,ep4
        push bc
        ld e,(ix+4)
        ld d,(ix+5)
        call erasespr
        pop bc
        ld (ix+3),0
ep4:    ld de,8
        add ix,de
        djnz ep3
        ld a,(bul_dr)
        or a
        jr z,ep5
        ld a,(bul_py)
        ld d,a
        ld a,(bul_px)
        ld e,a
        call eraseline
        xor a
        ld (bul_dr),a
ep5:    ld ix,bombs
        ld b,NBOMB
ep6:    ld a,(ix+3)
        or a
        jr z,ep7
        push bc
        ld e,(ix+4)
        ld d,(ix+5)
        call eraseline
        pop bc
        ld (ix+3),0
ep7:    ld de,6
        add ix,de
        djnz ep6
        ld a,(ship_dr)
        or a
        ret z
        ld a,(ship_px)
        ld e,a
        ld d,SHIPY
        call erasespr
        xor a
        ld (ship_dr),a
        ret

drawobjs: ld ix,divers
        ld b,NDIV
do1:    ld a,(ix+DST)
        or a
        jr z,do2
        push bc
        ld e,(ix+DXH)
        ld d,(ix+DY)
        ld (ix+DPX),e
        ld (ix+DPY),d
        ld (ix+DD),1
        push de
        ld c,(ix+DT)
        ld b,0
        ld hl,typecol
        add hl,bc
        ld a,(hl)
        call sprattr
        pop de
        ld a,(fcount)
        rrca
        rrca
        rrca
        and 1
        ld c,a
        ld a,(ix+DT)
        add a,a
        add a,c
        call drawspr
        pop bc
do2:    ld de,DREC
        add ix,de
        djnz do1
        ld ix,fxtab
        ld b,NFX
do3:    ld a,(ix+0)
        or a
        jr z,do5
        push bc
        ld e,(ix+1)
        ld d,(ix+2)
        ld (ix+4),e
        ld (ix+5),d
        ld (ix+3),1
        push de
        ld a,70
        call sprattr
        pop de
        ld a,(ix+0)
        cp 6
        ld a,10
        jr nc,do4
        inc a
do4:    call drawspr
        pop bc
do5:    ld de,8
        add ix,de
        djnz do3
        ld a,(bul_on)
        or a
        jr z,do6
        ld a,(bul_x)
        ld e,a
        ld (bul_px),a
        ld a,(bul_y)
        ld d,a
        ld (bul_py),a
        call drawline
        ld a,1
        ld (bul_dr),a
do6:    ld ix,bombs
        ld b,NBOMB
do7:    ld a,(ix+0)
        or a
        jr z,do8
        push bc
        ld e,(ix+1)
        ld d,(ix+2)
        ld (ix+4),e
        ld (ix+5),d
        ld (ix+3),1
        call drawline
        pop bc
do8:    ld de,6
        add ix,de
        djnz do7
        ld a,(dead)
        or a
        ret nz
        ld a,(shipx)
        ld e,a
        ld (ship_px),a
        ld d,SHIPY
        push de
        ld a,71
        call sprattr
        pop de
        ld a,(bul_on)
        add a,8
        call drawspr
        ld a,1
        ld (ship_dr),a
        ret

; ---------------------------------------------------------------------
;  Logica de un fotograma
; ---------------------------------------------------------------------
logic:  ld hl,fcount
        inc (hl)
        call input
        ld (keys),a
        and 3
        cp 1
        jr nz,lg1
        ld a,(shipx)
        cp 10
        jr c,lg2
        sub 2
        ld (shipx),a
        jr lg2
lg1:    cp 2
        jr nz,lg2
        ld a,(shipx)
        cp 230
        jr nc,lg2
        add a,2
        ld (shipx),a
lg2:    ld a,(keys)
        and 4
        jr z,lg3
        ld a,(bul_on)
        or a
        jr nz,lg3
        inc a
        ld (bul_on),a
        ld a,(shipx)
        add a,7
        ld (bul_x),a
        ld a,SHIPY-4
        ld (bul_y),a
        ld a,1
        ld (sfxk),a
        ld a,6
        ld (sfxt),a
lg3:    ld a,(bul_on)
        or a
        jr z,lg4
        ld a,(bul_y)
        sub 6
        ld (bul_y),a
        cp 8
        jr nc,lg3a
        xor a
        ld (bul_on),a
        jr lg4
lg3a:   call bulhit
lg4:    call sway
        call launch
        call movedivers
        call movebombs
        jp fxtick

; Vaiven de la formacion: un pixel cada 3 fotogramas
sway:   ld hl,fcnt
        dec (hl)
        ret nz
        ld (hl),3
        ld a,(fdir)
        ld b,a
        ld a,(fx)
        add a,b
        ld (fx),a
        cp 8
        jr z,sw1
        cp 88
        ret nz
sw1:    ld a,b
        neg
        ld (fdir),a
        ret

; ¿Ha dado el disparo a alguien?
bulhit: ld a,(bul_y)
        cp 24
        jr c,bh2
        cp 72
        jr nc,bh2
        sub 24
        rrca
        rrca
        rrca
        and 7
        ld (bhr),a
        ld e,a
        ld d,0
        ld hl,rowfx
        add hl,de
        ld a,(bul_x)
        sub (hl)
        jr c,bh2
        cp 160
        jr nc,bh2
        ld c,a
        and 15
        cp 2
        jr c,bh2
        cp 14
        jr nc,bh2
        ld a,c
        rrca
        rrca
        rrca
        rrca
        and 15
        ld c,a
        ld a,(bhr)
        ld b,a
        add a,a
        add a,a
        add a,b
        add a,a
        add a,c
        call formaddr
        ld a,(hl)
        cp 1
        jr nz,bh2
        ld (hl),0
        ; puntos en la formacion
        ld a,(bhr)
        ld e,a
        ld d,0
        ld hl,rowtype
        add hl,de
        ld a,(hl)
        ld e,a
        ld hl,formpts
        add hl,de
        ld a,(hl)
        push bc
        call addscore
        pop bc
        ; explosion en su sitio
        ld a,(bhr)
        ld e,a
        ld d,0
        ld hl,rowfx
        add hl,de
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,a
        add a,(hl)
        ld e,a
        ld a,(bhr)
        add a,a
        add a,a
        add a,a
        add a,24
        ld d,a
        call newfx
        jp killed
bh2:    ld ix,divers
        ld b,NDIV
bh3:    ld a,(ix+DST)
        or a
        jr z,bh4
        ld a,(bul_x)
        sub (ix+DXH)
        jr c,bh4
        cp 2
        jr c,bh4
        cp 14
        jr nc,bh4
        ld a,(bul_y)
        add a,3
        sub (ix+DY)
        jr c,bh4
        cp 16
        jp c,hitdiver
bh4:    ld de,DREC
        add ix,de
        djnz bh3
        ret

killed: ld hl,alive
        dec (hl)
        xor a
        ld (bul_on),a
        jp boom

; Atacante IX derribado. El capitan vale 150 solo, 300 escoltado
; y 800 si antes han caido sus dos escoltas
hitdiver: ld (ix+DST),0
        ld hl,ndivs
        dec (hl)
        ld a,(ix+DSL)
        call formaddr
        ld (hl),0
        ld e,(ix+DXH)
        ld d,(ix+DY)
        call newfx
        ld a,(ix+DT)
        or a
        jr z,hd2
        ld a,(ix+DL)
        or a
        jr z,hd1
        ld b,a
        ld a,(gl)
        cp b
        jr nz,hd1
        ld hl,gk
        inc (hl)
hd1:    ld e,(ix+DT)
        ld d,0
        ld hl,divepts
        add hl,de
        ld a,(hl)
        call addscore
        jp killed
hd2:    ld a,CALMT          ; el enjambre se desconcierta: ni ataques ni bombas
        ld (calm),a
        ld a,(gl)
        cp (ix+DIX)
        ld a,15
        jr nz,hd4
        ld a,(ge)
        or a
        ld a,15
        jr z,hd3
        ld a,(gk)
        cp 2
        ld a,80
        jr z,hd3
        ld a,30
hd3:    push af
        xor a
        ld (gl),a
        ld a,(ix+DIX)
        call release
        pop af
hd4:    push af
        call addscore
        pop af
        call popup
        jp killed

; Las escoltas del capitan A siguen por su cuenta
release: ld c,a
        push ix
        ld ix,divers
        ld b,NDIV
rl1:    ld a,(ix+DL)
        cp c
        jr nz,rl2
        ld (ix+DL),0
rl2:    ld de,DREC
        add ix,de
        djnz rl1
        pop ix
        ret

; Suma A*10 puntos; nave extra al llegar a 7000
addscore: ld hl,(score)
        ld e,a
        ld d,0
        add hl,de
        ld (score),hl
        ld a,(extra)
        or a
        jr nz,as1
        ld de,700
        or a
        sbc hl,de
        jr c,as1
        ld a,1
        ld (extra),a
        ld hl,lives
        inc (hl)
        call drawlives
as1:    jp drawscore

; Puntos del capitan (A*10) donde cayo: se apuntan aqui y se ven al acabar la explosion
popup:  push af
        ld a,(pop_t)
        or a
        call nz,popclear
        pop af
        ld b,'0'
pp1:    cp 10
        jr c,pp2
        sub 10
        inc b
        jr pp1
pp2:    add a,'0'
        ld (popt+1),a
        ld a,b
        ld (popt),a
        ; fila del texto: por debajo de la formacion (si no, la borraria) y por encima de la nave
        ld a,(ix+DY)
        add a,4
        rrca
        rrca
        rrca
        and 31
        cp 9
        jr nc,ppr1
        ld a,9
ppr1:   cp 22
        jr c,ppr2
        ld a,21
ppr2:   ld (pop_r),a
        ld a,(ix+DXH)
        add a,2
        rrca
        rrca
        rrca
        and 31
        cp 30
        jr c,pp3
        ld a,29
pp3:    ld (pop_c),a
        ld a,60
        ld (pop_t),a
        ret

; Muestra los puntos del capitan cuando ya ha pasado la explosion
popshow: ld a,70
        ld (pcolor),a
        ld hl,popt
        ld a,(pop_r)
        ld b,a
        ld a,(pop_c)
        ld c,a
pp4:    ld a,(hl)
        or a
        ret z
        call printc
        inc hl
        inc c
        jr pp4

popclear: ld a,(pop_r)
        ld b,a
        ld a,(pop_c)
        ld c,a
        ld a,' '
        call printc
        inc c
        ld a,' '
        call printc
        inc c
        ld a,' '
        call printc
        xor a
        ld (pop_t),a
        ret

; Explosion en x=E, y=D
newfx:  ld hl,fxtab
        ld b,NFX
nf1:    ld a,(hl)
        or a
        jr z,nf2
        push de
        ld de,8
        add hl,de
        pop de
        djnz nf1
        ld hl,fxtab
nf2:    ld (hl),12
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        ret

fxtick: ld hl,fxtab
        ld b,NFX
ft1:    ld a,(hl)
        or a
        jr z,ft2
        dec (hl)
ft2:    ld de,8
        add hl,de
        djnz ft1
        ld a,(pop_t)
        or a
        ret z
        dec a
        ld (pop_t),a
        jp z,popclear
        ; pasada la explosion, se repinta cada fotograma (otras explosiones podrian taparlo)
        cp 48
        ret nc
        jp popshow

; ---------------------------------------------------------------------
;  Lanzamiento de ataques
; ---------------------------------------------------------------------
launch: ld a,(calm)
        or a
        jr z,la0
        dec a
        ld (calm),a
        ret
la0:    ld hl,ltimer
        dec (hl)
        ret nz
        ld a,(lrate)
        ld b,a
        ld a,(alive)
        cp 9
        ld a,b
        jr nc,la1
        srl a
la1:    ld (hl),a
        ld a,(ndivs)
        ld b,a
        ld a,(maxdiv)
        sub b
        ret z
        ret c
        ld c,a
        ld hl,lcount
        inc (hl)
        ld a,(hl)
        and 3
        jp nz,single
        ld a,(gl)
        or a
        jp nz,single
        ld a,c
        cp 3
        jp c,single
        ; un capitan con su escolta (si queda alguno en la formacion)
        call pickflag
        jp nc,single

group:  ld a,c
        ld (sgs),a
        ld (gpc),a
        xor a
        ld (sgr),a
        ld (lwl),a
        ld (lwo),a
        call launchone
        ret nc
        ld a,(ix+DIX)
        ld (gl),a
        ld (lwl),a
        xor a
        ld (ge),a
        ld (gk),a
        ld a,256-13
        ld (lwo),a
        ld a,1
        ld (sgr),a
        ld a,(gpc)
        dec a
        ld c,a
        ld b,3
gp1:    push bc
        ld a,(ge)
        cp 2
        jr nc,gp2
        ld a,c
        add a,10
        ld (sgs),a
        call formaddr
        ld a,(hl)
        cp 1
        jr nz,gp2
        call launchone
        jr nc,gp2
        ld hl,ge
        inc (hl)
        ld a,13
        ld (lwo),a
gp2:    pop bc
        inc c
        djnz gp1
        xor a
        ld (lwl),a
        ld (lwo),a
        ret

; Uno suelto: desde un lado, la primera columna con alguien en las filas 1-5
single: xor a
        ld (lwl),a
        ld (lwo),a
        call rnd
        and 1
        ld (sgside),a
        ld c,0
        jr z,sg1
        ld c,9
sg1:    ld b,10
sg2:    push bc
        call rnd
        and 7
        cp 5
        jr c,sg3
        sub 3
sg3:    ld e,a
        ld d,5
sg4:    ld a,e
        inc a
        ld (sgr),a
        ld b,a
        add a,a
        add a,a
        add a,b
        add a,a
        add a,c
        ld (sgs),a
        call formaddr
        ld a,(hl)
        cp 1
        jr z,sg8
        inc e
        ld a,e
        cp 5
        jr c,sg5
        ld e,0
sg5:    dec d
        jr nz,sg4
        pop bc
        ld a,(sgside)
        or a
        jr nz,sg6
        inc c
        jr sg7
sg6:    dec c
sg7:    djnz sg2
        ; solo quedan capitanes: sale uno sin escolta
        ld a,(gl)
        or a
        ret nz
        call pickflag
        ret nc
        ld a,c
        ld (sgs),a
        xor a
        ld (sgr),a
        ld (ge),a
        ld (gk),a
        call launchone
        ret nc
        ld a,(ix+DIX)
        ld (gl),a
        ret
sg8:    pop bc
        jp launchone

; C = columna de un capitan que esta en la formacion (empezando al azar); acarreo si hay
pickflag: call rnd
        and 15
        cp 10
        jr c,pf1
        sub 6
pf1:    ld c,a
        ld b,10
pf2:    ld a,c
        call formaddr
        ld a,(hl)
        cp 1
        scf
        ret z
        inc c
        ld a,c
        cp 10
        jr c,pf3
        ld c,0
pf3:    djnz pf2
        or a
        ret

; Z si todos los que quedan son capitanes
onlyflags: ld hl,form
        ld bc,10*256
of1:    ld a,(hl)
        or a
        jr z,of2
        inc c
of2:    inc hl
        djnz of1
        ld a,(alive)
        cp c
        ret

; Pasadas (1-3 al azar) que hace un capitan solo antes de escapar
newtgt: call rnd
        and 3
        jr nz,nt1
        ld a,2
nt1:    ld (ftgt),a
        xor a
        ld (fpass),a
        ret

; Saca de la formacion el hueco (sgs), fila (sgr), columna C.
; (lwl) = su capitan, (lwo) = su lado. Devuelve IX y acarreo si sale
launchone: ld ix,divers
        ld b,NDIV
lo1:    ld a,(ix+DST)
        or a
        jr z,lo2
        ld de,DREC
        add ix,de
        djnz lo1
        or a
        ret
lo2:    ld a,NDIV+1
        sub b
        ld (ix+DIX),a
        ld a,(sgs)
        ld (ix+DSL),a
        call formaddr
        ld (hl),2
        ld a,(sgr)
        ld (ix+DR),a
        ld e,a
        ld d,0
        ld hl,rowtype
        add hl,de
        ld a,(hl)
        ld (ix+DT),a
        ld a,e
        add a,a
        add a,a
        add a,a
        add a,24
        ld (ix+DY),a
        ld (ix+DYF),0
        ld a,c
        ld (ix+DCL),a
        add a,a
        add a,a
        add a,a
        add a,a
        ld b,a
        ld hl,rowfx
        add hl,de
        ld a,(hl)
        add a,b
        ld (ix+DXH),a
        ld (ix+DXL),0
        ld (ix+DVL),0
        ld (ix+DVH),0
        ld (ix+DC),0
        ld (ix+DD),0
        ld a,(lwl)
        ld (ix+DL),a
        ld a,(lwo)
        ld (ix+DO),a
        ld a,c
        cp 5
        ld a,255
        jr c,lo3
        ld a,1
lo3:    ld (ix+DDIR),a
        ld a,(lwl)
        or a
        ld a,1
        jr z,lo4
        inc a
lo4:    ld (ix+DST),a
        ld hl,ndivs
        inc (hl)
        scf
        ret

; ---------------------------------------------------------------------
;  Movimiento de los atacantes
; ---------------------------------------------------------------------
movedivers: ld ix,divers
        ld b,NDIV
md1:    push bc
        ld a,(ix+DST)
        or a
        jr z,md2
        call diver
        ld a,(ix+DST)
        or a
        call nz,shipcol
md2:    pop bc
        ld de,DREC
        add ix,de
        djnz md1
        ret

; Choque de un atacante con la nave
shipcol: ld a,(ix+DY)
        cp SHIPY-6
        ret c
        ld a,(ix+DXH)
        ld b,a
        ld a,(shipx)
        sub b
        jr nc,sc1
        neg
sc1:    cp 11
        ret nc
        ld a,1
        ld (dead),a
        ret

diver:  ld a,(ix+DL)
        or a
        jr z,dv5
        ; escolta: vuela delante del capitan, a un lado
        dec a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld de,divers
        add hl,de
        ld a,(hl)
        inc hl
        inc hl
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        cp 1
        jr z,dv1
        cp 2
        jr nz,dv4
dv1:    ld a,d
        cp 160
        jr nc,dv4
        add a,6
        ld (ix+DY),a
        ld a,(ix+DO)
        bit 7,a
        jr z,dv2
        ld a,e
        cp 13
        jr c,dv3b
        sub 13
        jr dv3
dv2:    ld a,e
        cp 220
        jr nc,dv3a
dv3b:   add a,13
        jr dv3
dv3a:   sub 13
dv3:    ld (ix+DXH),a
        ret
dv4:    ld (ix+DL),0
        ld (ix+DST),2
        ld (ix+DVL),0
        ld (ix+DVH),0
dv5:    ld a,(ix+DST)
        cp 1
        jr z,arc
        cp 2
        jp z,dive
        jp goback

; Despegue: medio rizo hacia fuera (tabla arctab)
arc:    ld a,(ix+DC)
        add a,a
        ld e,a
        ld d,0
        ld hl,arctab
        add hl,de
        ld a,(hl)
        inc hl
        bit 7,(ix+DDIR)
        jr z,ar1
        neg
ar1:    add a,(ix+DXH)
        ld (ix+DXH),a
        ld a,(hl)
        add a,(ix+DY)
        ld (ix+DY),a
        inc (ix+DC)
        ld a,(ix+DC)
        cp 16
        jr nz,clampx
        ld (ix+DST),2
        ld (ix+DVL),0
        ld (ix+DVH),0
clampx: ld a,(ix+DXH)
        cp 241
        jr c,cx1
        xor a
        jr cx2
cx1:    cp 233
        ret c
        ld a,232
cx2:    ld (ix+DXH),a
        ld (ix+DVL),0
        ld (ix+DVH),0
        ret

; Picado: baja y se va cerrando hacia la nave; suelta bombas
dive:   ld a,(vyl)
        add a,(ix+DYF)
        ld (ix+DYF),a
        ld a,(vyh)
        adc a,(ix+DY)
        ld (ix+DY),a
        cp 178
        jr c,dvv1
        ; sale por abajo: si es un capitan y solo quedan capitanes, tras 1-3
        ; pasadas escapa y vuelve en la oleada siguiente
        ld a,(ix+DT)
        or a
        jr nz,dvb1
        call onlyflags
        jr nz,dvb1
        ld hl,fpass
        inc (hl)
        ld a,(ftgt)
        cp (hl)
        jr z,flee
dvb1:   ld (ix+DST),3
        ld (ix+DY),8
        ld a,(ix+DIX)
        jp release
; El capitan se va: deja su hueco vacio y cuenta para la oleada siguiente
flee:   ld (ix+DST),0
        ld hl,ndivs
        dec (hl)
        ld a,(ix+DSL)
        call formaddr
        ld (hl),0
        ld a,(gl)
        cp (ix+DIX)
        jr nz,fl1
        xor a
        ld (gl),a
fl1:    ld hl,esc
        inc (hl)
        ld hl,alive
        dec (hl)
        call newtgt
        ld a,(ix+DIX)
        jp release
dvv1:   ld l,(ix+DVL)
        ld h,(ix+DVH)
        ld de,$0010
        ld a,(shipx)
        cp (ix+DXH)
        jr nc,dvv2
        ld de,-$0010
dvv2:   add hl,de
        bit 7,h
        jr nz,dvv3
        push hl
        ld de,VMAX+1
        or a
        sbc hl,de
        pop hl
        jr c,dvv4
        ld hl,VMAX
        jr dvv4
dvv3:   push hl
        ld de,VMAX
        add hl,de
        pop hl
        jr c,dvv4
        ld hl,-VMAX
dvv4:   ld (ix+DVL),l
        ld (ix+DVH),h
        ld a,(ix+DXL)
        add a,l
        ld (ix+DXL),a
        ld a,(ix+DXH)
        adc a,h
        ld (ix+DXH),a
        call clampx
        ; bomba (no durante la calma)
        ld a,(calm)
        or a
        ret nz
        ld a,(ix+DY)
        cp 40
        ret c
        cp 140
        ret nc
        call rnd
        ld b,a
        ld a,(firer)
        cp b
        ret c
        ld hl,bombs
        ld b,NBOMB
dvv5:   ld a,(hl)
        or a
        jr z,dvv6
        ld de,6
        add hl,de
        djnz dvv5
        ret
dvv6:   ld (hl),1
        inc hl
        ld a,(ix+DXH)
        add a,7
        ld (hl),a
        inc hl
        ld a,(ix+DY)
        add a,8
        ld (hl),a
        ret

; Vuelta: baja desde arriba hasta su hueco y se queda en la formacion
goback: ld a,(ix+DCL)
        add a,a
        add a,a
        add a,a
        add a,a
        ld b,a
        ld a,(fx)
        add a,b
        ld c,a
        ld a,(ix+DR)
        add a,a
        add a,a
        add a,a
        add a,24
        ld b,a
        ld a,(ix+DY)
        cp b
        jr nc,gb2
        add a,2
        cp b
        jr c,gb1
        ld a,b
gb1:    ld (ix+DY),a
gb2:    ld a,(ix+DXH)
        cp c
        jr z,gb5
        jr c,gb3
        sub 2
        cp c
        jr nc,gb4
        ld a,c
        jr gb4
gb3:    add a,2
        cp c
        jr c,gb4
        ld a,c
gb4:    ld (ix+DXH),a
        ret
gb5:    ld a,(ix+DY)
        cp b
        ret nz
        ld (ix+DST),0
        ld hl,ndivs
        dec (hl)
        ld a,(ix+DSL)
        call formaddr
        ld (hl),1
        ld a,(gl)
        cp (ix+DIX)
        ret nz
        xor a
        ld (gl),a
        ret

; Bombas: bajan 3 pixeles por fotograma
movebombs: ld hl,bombs
        ld b,NBOMB
mb1:    ld a,(hl)
        or a
        jr z,mb3
        push hl
        inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        add a,3
        ld (hl),a
        pop hl
        cp 181                  ; sin tocar la fila 23 (banderas)
        jr c,mb2
        ld (hl),0
        jr mb3
mb2:    cp SHIPY-3
        jr c,mb3
        ld a,(shipx)
        ld d,a
        ld a,c
        sub d
        jr c,mb3
        cp 1
        jr c,mb3
        cp 15
        jr nc,mb3
        ld a,1
        ld (dead),a
mb3:    ld de,6
        add hl,de
        djnz mb1
        ret

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
rowtype: db 0,1,2,3,3,3
typecol: db 70,66,67,69          ; amarillo, rojo, magenta, cian (con brillo)
formpts: db 6,5,4,3              ; puntos/10 en la formacion
divepts: db 15,10,8,6            ; puntos/10 en picado (el capitan, aparte)

formpat: db 0,0,0,1,0,0,1,0,0,0
        db 0,0,1,1,1,1,1,1,0,0
        db 0,1,1,1,1,1,1,1,1,0
        db 1,1,1,1,1,1,1,1,1,1
        db 1,1,1,1,1,1,1,1,1,1
        db 1,1,1,1,1,1,1,1,1,1

; Despegue: (dx, dy) de cada paso; dx se invierte hacia la izquierda
arctab: db 0,254, 1,254, 1,254, 1,255, 1,255, 2,255, 2,255, 2,0
        db 2,0, 2,1, 2,1, 1,1, 1,1, 1,2, 1,2, 0,2

hudtxt: db 2,71,1,0,0,"1UP",1,0,12,"HI",0
msgwave: db 2,70,1,13,11,"OLEADA ",0
msgready: db 2,71,1,15,12,"LISTOS!",0
msgclr: db 1,13,11,"         ",1,15,12,"       ",0
msgclear: db 2,68,1,13,9,"SECTOR LIMPIO!",0

; Sprites de 16x8 (dos bytes por fila)
sprites:
; 0-1 capitan
        db %00000010,%01000000
        db %00000001,%10000000
        db %00011111,%11111000
        db %00111011,%11011100
        db %00111111,%11111100
        db %00001011,%11010000
        db %00011000,%00011000
        db %00000000,%00000000

        db %00000010,%01000000
        db %00000001,%10000000
        db %00000111,%11100000
        db %00111011,%11011100
        db %00111111,%11111100
        db %00101011,%11010100
        db %00100000,%00000100
        db %00000000,%00000000
; 2-3 escolta
        db %00100000,%00000100
        db %00110001,%10001100
        db %00011101,%10111000
        db %00001111,%11110000
        db %00011011,%11011000
        db %00110001,%10001100
        db %00100000,%00000100
        db %00000000,%00000000

        db %00000000,%00000000
        db %00000001,%10000000
        db %00100011,%11000100
        db %00111011,%11011100
        db %00011111,%11111000
        db %00000101,%10100000
        db %00001001,%10010000
        db %00000000,%00000000
; 4-5 morado
        db %00000001,%10000000
        db %00000011,%11000000
        db %00100110,%01100100
        db %00110111,%11101100
        db %00011111,%11111000
        db %00000110,%01100000
        db %00001100,%00110000
        db %00000000,%00000000

        db %00000001,%10000000
        db %00000011,%11000000
        db %00000110,%01100000
        db %00110111,%11101100
        db %00111111,%11111100
        db %00100110,%01100100
        db %00000100,%00100000
        db %00000000,%00000000
; 6-7 azul
        db %00010000,%00001000
        db %00001000,%00010000
        db %00001111,%11110000
        db %00011011,%11011000
        db %00111111,%11111100
        db %00101000,%00010100
        db %00000110,%01100000
        db %00000000,%00000000

        db %00010000,%00001000
        db %00001000,%00010000
        db %00001111,%11110000
        db %00011011,%11011000
        db %00111111,%11111100
        db %00001000,%00010000
        db %00010000,%00001000
        db %00000000,%00000000
; 8 nave con misil, 9 sin el
        db %00000001,%00000000
        db %00000001,%00000000
        db %00000011,%10000000
        db %00000010,%10000000
        db %00010111,%11010000
        db %00110111,%11011000
        db %01111111,%11111100
        db %01100100,%01001100

        db %00000000,%00000000
        db %00000000,%00000000
        db %00000011,%10000000
        db %00000010,%10000000
        db %00010111,%11010000
        db %00110111,%11011000
        db %01111111,%11111100
        db %01100100,%01001100
; 10-11 explosion de alien
        db %00000000,%00000000
        db %00001001,%00100000
        db %00000101,%01000000
        db %00011000,%00110000
        db %00000101,%01000000
        db %00001001,%00100000
        db %00000000,%00000000
        db %00000000,%00000000

        db %00100001,%00001000
        db %00010000,%00010000
        db %00000000,%00000000
        db %01000010,%10000100
        db %00000000,%00000000
        db %00010000,%00010000
        db %00100001,%00001000
        db %00000000,%00000000
; 12-13 explosion de la nave
        db %00010010,%00100100
        db %00001010,%10101000
        db %01001111,%11100100
        db %00011100,%01110000
        db %01001111,%11100100
        db %00001010,%10101000
        db %00010010,%00100100
        db %00000000,%00000000

        db %01000010,%01000010
        db %00010001,%10001000
        db %00000100,%00100000
        db %01100000,%00000110
        db %00000100,%00100000
        db %00010001,%10001000
        db %01000010,%01000010
        db %00000000,%00000000

; Caracteres 128-129: nave de reserva y bandera de oleada (130-131 mas abajo)
glyphs: db %00010000
        db %00010000
        db %00111000
        db %01111100
        db %11111110
        db %11010110
        db %10000010
        db %00000000
        db %11111000
        db %11111100
        db %11111000
        db %10000000
        db %10000000
        db %10000000
        db %11100000
        db %00000000
; Caracteres 130-131: bandera grande (mitad izquierda y derecha) con un 10
        db %11111111,%11111011,%11110011,%11111011,%11111011,%11110001,%11111111,%10000000
        db %11111110,%00011110,%01011110,%01011110,%01011110,%00011110,%11111110,%00000000

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:  dw 1
loops:  dw 0
score:  dw 0
lives:  db 0
wave:   db 0
extra:  db 0
alive:  db 0
fx:     db 0
fdir:   db 0
fcnt:   db 0
bandi:  db 0
fcount: db 0
keys:   db 0
shipx:  db 0
dead:   db 0
lrate:  db 0
ltimer: db 0
lcount: db 0
maxdiv: db 0
vyl:    db 0
vyh:    db 0
firer:  db 0
sfxk:   db 0
sfxt:   db 0
pcolm:  db 0
prow:   db 0
pcolor: db 0
sacol:  db 0
bnr:    db 0
bny:    db 0
bnt:    db 0
bns:    db 0
bnx:    db 0
bhr:    db 0
sgside: db 0
sgr:    db 0
sgs:    db 0
gpc:    db 0
lwl:    db 0
lwo:    db 0
ship_px: db 0
ship_dr: db 0
pop_t:  db 0
pop_r:  db 0
pop_c:  db 0
esc:    db 0            ; capitanes que han escapado en esta oleada
ftgt:   db 0            ; pasadas que hace el capitan solo antes de escapar
popt:   db "000",0
numbuf: ds 8
rowframe: ds 6
rowfx:  ds 6
form:   ds 60
startab: ds NSTARS*6
; Lo que se vacia al empezar cada oleada
recs:
ndivs:   db 0
gl:     db 0
ge:     db 0
gk:     db 0
calm:   db 0            ; calma tras derribar un capitan en vuelo
fpass:  db 0
bul_on: db 0
bul_x:  db 0
bul_y:  db 0
bul_dr: db 0
bul_px: db 0
bul_py: db 0
divers: ds NDIV*DREC
bombs:  ds NBOMB*6
fxtab:  ds NFX*8
recsend:
codeend:

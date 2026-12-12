; =====================================================================
;  TERROR ESPACIAL - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde TERROR.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara el generador de numeros al azar
;    49155  juega una partida completa; devuelve en BC los puntos / 10
;    49158  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;    49160  dibuja los enemigos en la presentacion
;    49163  dibuja el motivo de la portada (figuras del juego)
;
;  El astronauta no salta ni dispara: con Z cava y con X tapa un agujero
;  en el piso, al lado de los pies hacia donde mira. Los agujeros no se
;  cierran solos. Si anda hacia un agujero abierto y vacio se tira por el
;  y cae al piso de abajo (o mas abajo, si hay mas agujeros abiertos
;  debajo): asi puede escapar.
;  Un enemigo que pisa un agujero abierto queda atrapado; si se tapa el
;  agujero con el dentro cae, y por los agujeros abiertos de debajo sigue
;  cayendo. La LARVA muere cayendo un piso, el SARGENTO necesita dos y el
;  CAPITAN tres; si cae menos se levanta y sigue, salvo que caiga encima
;  de otro: entonces mueren todos. Cuantos mas pisos cae, mas puntos
;  (tabla fallpts); los aplastados valen el doble y el que cae multiplica
;  sus puntos. Los puntos se ven un rato donde muere cada enemigo. Si el
;  atrapado tarda en ser tapado, sale y tapa el agujero; desde la fase 3
;  sale ascendido: la LARVA pasa a SARGENTO y el SARGENTO a CAPITAN. Los enemigos que
;  pisan un agujero a medio cavar lo rellenan.
;  El aire se acaba: es el tiempo de cada fase y lo que sobra se cobra
;  como bonificacion. Desde la fase 3, con menos de un tercio de aire,
;  puede salir una bombona de oxigeno: llena el aire y da 500 puntos
;  (como mucho una por fase). Una vida extra a los 5000 puntos.
;
;  Pantalla en celdas: fila 0 marcador, fila 1 aire, fila 2 mensajes,
;  pisos en las filas 5, 9, 13, 17 y 21 (el de abajo no se puede cavar),
;  fila 23 vidas y fase. Cada personaje ocupa una celda de ancho y dos de
;  alto y se mueve de celda en celda. El juego avanza a 25 pasos por
;  segundo.
; =====================================================================

MAP     EQU $F000       ; 24 x 32 celdas: 0 vacio, 1 piso, 2 escalera,
                        ; 3 escalera que cruza un piso, 4-6 agujero a
                        ; medio cavar, 7 agujero abierto
ENEM    EQU $F300       ; enemigos: NEN x 16 bytes
NEN     EQU 6
HOLES   EQU $F500       ; agujeros: NHOLE x 8 bytes
NHOLE   EQU 24
MBUF    EQU $F3E0       ; dibujo dado la vuelta (16 bytes)
POPS    EQU $F400       ; puntos en pantalla: NPOP x 12 bytes (+0 cuenta,
NPOP    EQU 6           ; +1 fila, +2 columna, +3 largo, +4 cifras)

BARC    EQU 5           ; primera columna de la barra de aire
AIRMAX  EQU 192         ; 24 celdas de 8 pixeles
PSPD    EQU 3           ; pasos entre movimientos del astronauta
DIGRATE EQU 3           ; pasos entre golpes de pala
HOLET   EQU 150         ; (sin uso: los agujeros no se cierran solos)
PX0     EQU 16          ; salida del astronauta
PY0     EQU 19
WARNT   EQU 50          ; los 2 ultimos segundos antes de escapar: aviso
ESCMIN  EQU 100         ; minimo que dura atrapado (4 s)

; Enemigo (IX): +0 estado (0 no hay, 1 anda, 2 escalera, 3 atrapado,
; 4 cae, 5 muere, 6 espera para entrar), +1 tipo (0 larva, 1 sargento,
; 2 capitan), +2 columna, +3 fila de arriba, +4 sentido (0 derecha,
; 1 izquierda), +5 sentido en la escalera (1 baja, 255 sube),
; +6 cuenta para moverse, +7 dibujo, +8 cuenta del estado,
; +9 dibujado, +10/+11 columna y fila donde se dibujo, +12 piso desde el
; que cae, +13 agujero en el que esta, +14 pasos sin subir escaleras
; (al caer, enemigos que ha aplastado),
; +15 pasos entre movimientos
; Agujero (IX): +0 activo, +1 columna, +2 fila, +3 hondura (1-4),
; +4 0 cavando / 1 tapando, +5 vida, +6 libre, +7 enemigo atrapado + 1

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
        db 106,5,1,6,$43
        db $42,$24,$3C,$7E,$DB,$DB
        db 104,14,1,8,$46
        db $3C,$7E,$DB,$FF,$C3,$7E,$3C,$FF
        db 112,5,1,8,$43
        db $FF,$7E,$3C,$7E,$FF,$BD,$A5,$24
        db 112,14,1,8,$46
        db $FF,$BD,$BD,$FF,$66,$66,$66,$E7
        db 117,20,2,3,$44
        db $01,$80,$03,$C0,$07,$E0
        db 120,0,20,8,$42
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        db $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5
        db $A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$99,$99,$99,$99
        db $99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99
        db $99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99
        db $99,$99,$99,$99,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5
        db $A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        db $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db 120,20,2,8,$44
        db $05,$A0,$07,$E0,$0B,$D0,$09,$90,$07,$E0,$0B,$D0,$03,$C0,$04,$20
        db 120,22,10,8,$42
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$C3,$C3,$C3,$C3,$C3,$C3
        db $C3,$C3,$C3,$C3,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$99,$99
        db $99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99
        db $99,$99,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$C3,$C3,$C3,$C3
        db $C3,$C3,$C3,$C3,$C3,$C3,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db 128,10,1,8,$45
        db $42,$7E,$42,$42,$42,$7E,$42,$42
        db 129,16,2,7,$47
        db $03,$C0,$04,$20,$04,$E0,$04,$E0,$03,$C0,$01,$80,$07,$C0
        db 128,20,2,2,$44
        db $08,$10,$08,$10
        db 128,28,1,8,$45
        db $42,$7E,$42,$42,$42,$7E,$42,$42
        db 136,10,1,8,$45
        db $42,$7E,$42,$42,$42,$7E,$42,$42
        db 136,16,3,8,$47
        db $0F,$E8,$00,$0B,$C4,$00,$0B,$C2,$00,$03,$C1,$00,$02,$40,$C0,$02
        db $40,$C0,$02,$40,$00,$03,$60,$00
        db 136,28,1,8,$45
        db $42,$7E,$42,$42,$42,$7E,$42,$42
        db 144,0,32,8,$42
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        db $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        db $A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5
        db $A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5
        db $99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99
        db $99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99
        db $99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99
        db $99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99,$99
        db $A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5
        db $A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5,$A5
        db $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
        db $C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3,$C3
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

; B = fila, C = columna -> HL en la pantalla, en el mapa o en los atributos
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
mapaddr: ld a,b
        rrca
        rrca
        rrca
        ld l,a
        and 3
        or $F0
        ld h,a
        ld a,l
        and $E0
        or c
        ld l,a
        ret

; A = celda del mapa en B, C (fuera de la pantalla es vacio)
cellat: ld a,c
        cp 32
        jr nc,ca1
        push hl
        call mapaddr
        ld a,(hl)
        pop hl
        ret
ca1:    xor a
        ret

; Acarreo si A es escalera (2, 3) / si A se puede pisar (1, 3)
isladder: cp 2
        jr z,yes
        cp 3
        jr z,yes
        or a
        ret
isfloor: cp 1
        jr z,yes
        cp 3
        jr z,yes
        or a
        ret
yes:    scf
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
;  Marcador
; ---------------------------------------------------------------------
drawscore: ld hl,(score)
        ld bc,4
        call pnum5
        ld a,'0'
        jp printat
drawhi: ld hl,(hiscore)
        ld bc,16
        call pnum5
        ld a,'0'
        jp printat

; A = puntos / 10
addscore: ld e,a
        ld d,0
addde:  ld hl,(score)           ; DE = puntos / 10
        add hl,de
        ld (score),hl
        call drawscore
        ld hl,(score)           ; una vida extra a los 5000 puntos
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

; Vidas que quedan, en la fila 23
drawlives: ld hl,txtlives
        ld bc,23*256+0
        call prints
        ld a,(lives)
        call print2
        ld bc,23*256+0
        ld e,8
        ld a,$45
        jp fillattr

drawfase: ld hl,txtfase
        ld bc,23*256+23
        call prints
        ld a,(fase)
        inc a
        jp print2

; Barra de aire en la fila 1: verde, roja cuando queda poco
drawair: ld a,(air)
        ld e,a
        ld c,BARC
        ld a,$44
        ld (airat),a
        ld a,(air)
        cp 48
        jr nc,dr0
        ld a,$42
        ld (airat),a
dr0:    ld a,e
        cp 8
        jr c,dr1
        sub 8
        ld e,a
        ld d,$FF
        jr dr2
dr1:    ld hl,partab
        call tabidx
        ld d,a
        ld e,0
dr2:    ld b,1
        call scraddr
        ld (hl),0
        inc h
        ld b,6
dr3:    ld (hl),d
        inc h
        djnz dr3
        ld (hl),0
        ld b,1
        call attraddr
        ld a,(airat)
        ld (hl),a
        inc c
        ld a,c
        cp BARC+24
        jr nz,dr0
        ret

drawhud: ld hl,txt1up
        ld bc,0
        call prints
        ld hl,txtrec
        ld bc,12
        call prints
        ld hl,txtair
        ld bc,1*256+0
        call prints
        ld bc,0
        ld e,3
        ld a,$42
        call fillattr
        ld bc,12
        ld e,3
        ld a,$42
        call fillattr
        ld bc,1*256+0
        ld e,4
        ld a,$45
        call fillattr
        ld bc,23*256+23
        ld e,9
        ld a,$46
        call fillattr
        call drawscore
        call drawhi
        call drawlives
        call drawfase
        jp drawair

; Mensaje en la fila 2 (HL texto, C columna) y borrado de la fila
msg:    ld b,2
        jp prints
clrmsg: ld hl,txtsp16
        ld bc,2*256+0
        call prints
        ld hl,txtsp16
        jp prints

; ---------------------------------------------------------------------
;  Mapa
; ---------------------------------------------------------------------
clrmap: ld hl,MAP
        ld de,MAP+1
        ld bc,767
        ld (hl),0
        ldir
        ret

; Cinco pisos de lado a lado y las escaleras de la fase (fase mod 4)
buildmap: call clrmap
        ld b,5
bm1:    ld c,0
        call mapaddr
        ld e,32
bm2:    ld (hl),1
        inc hl
        dec e
        jr nz,bm2
        ld a,b
        add a,4
        ld b,a
        cp 25
        jr c,bm1
        ld a,(fase)
        and 3
        add a,a
        ld e,a
        ld d,0
        ld hl,laytab
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
bm3:    ld a,(hl)
        cp 255
        ret z
        add a,a                 ; fila del piso de arriba: 5 + 4 x hueco
        add a,a
        add a,5
        ld b,a
        inc hl
        ld c,(hl)
        inc hl
        push hl
        call mapaddr
        ld (hl),3
        ld de,32
        ld b,3
bm4:    add hl,de
        ld (hl),2
        djnz bm4
        pop hl
        jr bm3

; Celda del mapa en B, C dibujada con su color (no toca BC, DE, HL)
drawcellm: push bc
        push de
        push hl
        call mapaddr
        ld a,(hl)
        push af
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,cellgfx
        add hl,de
        ex de,hl
        call scraddr
        push bc
        ld b,8
dc1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz dc1
        pop bc
        call attraddr
        pop af
        push hl
        ld hl,cellattr
        call tabidx
        pop hl
        ld (hl),a
        pop hl
        pop de
        pop bc
        ret

drawmap: ld b,2
dm1:    ld c,0
dm2:    call drawcellm
        inc c
        ld a,c
        cp 32
        jr nz,dm2
        inc b
        ld a,b
        cp 23
        jr nz,dm1
        ret

; ---------------------------------------------------------------------
;  Personajes: 8 x 16 pixeles; se dibujan sobre la celda del mapa
; ---------------------------------------------------------------------
; HL = dibujo -> MBUF dado la vuelta; HL = MBUF
mirror16: ld de,MBUF
        ld c,16
mi1:    push de
        ld a,(hl)
        ld b,8
mi2:    rra
        rl e
        djnz mi2
        ld a,e
        pop de
        ld (de),a
        inc de
        inc hl
        dec c
        jr nz,mi1
        ld hl,MBUF
        ret

; B = fila de arriba, C = columna, HL = dibujo, A = atributo; (mirr) le da la vuelta
drawact: ld (aattr),a
        ld a,(mirr)
        or a
        jr z,da0
        push bc
        call mirror16
        pop bc
da0:    call da1
        inc b
da1:    ld a,b
        cp 24
        jr nc,da3
        call drawcellm
        push bc
        push hl
        ex de,hl
        call scraddr
        ld b,8
da2:    ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        inc h
        djnz da2
        pop hl
        pop bc
        push hl
        call attraddr
        ld a,(aattr)
        ld (hl),a
        pop hl
da3:    ld de,8
        add hl,de
        ret

; Borra lo dibujado y vuelve a dibujar a todos
render: ld a,(pdrawn)
        or a
        jr z,rn1
        xor a
        ld (pdrawn),a
        ld a,(pdy)
        ld b,a
        ld a,(pdx)
        ld c,a
        call drawcellm
        inc b
        call drawcellm
rn1:    ld ix,ENEM
        ld b,NEN
rn2:    push bc
        ld a,(ix+9)
        or a
        jr z,rn3
        ld (ix+9),0
        ld b,(ix+11)
        ld c,(ix+10)
        call drawcellm
        inc b
        call drawcellm
rn3:    ld de,16
        add ix,de
        pop bc
        djnz rn2
        call drawtank
        ld ix,ENEM
        ld b,NEN
rn4:    push bc
        ld a,(ix+0)
        or a
        jr z,rn5
        cp 5
        call c,drawen           ; el que muere deja ver sus puntos
rn5:    ld de,16
        add ix,de
        pop bc
        djnz rn4
        jp drawpl

drawen: ld (ix+9),1
        ld c,(ix+2)
        ld (ix+10),c
        ld b,(ix+3)
        ld (ix+11),b
        ld a,(ix+4)
        ld (mirr),a
        ld e,(ix+7)
        ld a,(ix+0)
        cp 3
        jr nz,de1
        ld a,(ix+8)             ; atrapado: forcejea, y mas deprisa
        cp WARNT                ; cuando esta a punto de escapar
        ld a,(tick)
        jr c,de0
        rrca
        rrca
de0:    and 1
        ld e,a
de1:    ld a,(ix+1)
        add a,a
        add a,e
        add a,a
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,enspr
        add hl,de
        push hl
        ld a,(ix+1)
        ld hl,encol
        call tabidx
        ld d,a
        ld a,(ix+0)             ; a punto de escapar: parpadea en blanco
        cp 3
        jr nz,de2
        ld a,(ix+8)
        cp WARNT
        jr nc,de2
        ld a,(tick)
        and 2
        jr z,de2
        ld d,$47
de2:    ld a,d
        pop hl
        jp drawact

drawpl: ld a,1
        ld (pdrawn),a
        ld a,(px)
        ld (pdx),a
        ld c,a
        ld a,(py)
        ld (pdy),a
        ld b,a
        ld a,(pface)
        ld (mirr),a
        ld a,(pframe)
        cp 2
        jr c,dp1
        cp 4
        jr z,dp1
        push af                 ; en la escalera se le ve de espaldas
        xor a
        ld (mirr),a
        pop af
dp1:    add a,a
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,astspr
        add hl,de
        ld a,(pattr)
        jp drawact

; ---------------------------------------------------------------------
;  Teclado: bit 0 izquierda (O 5), 1 derecha (P 8), 2 sube (Q 7),
;  3 baja (A 6), 4 cava (Z), 5 tapa (X),
;  6 BREAK (CAPS+ESPACIO), 7 pausa (ENTER)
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
        rra
        rra
        jr c,rk5
        set 4,c
rk5:    rra
        jr c,rk6
        set 5,c
rk6:    ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,rk7
        set 0,c
rk7:    ld a,$EF
        in a,($FE)
        bit 2,a
        jr nz,rk8
        set 1,c
rk8:    bit 3,a
        jr nz,rk9
        set 2,c
rk9:    bit 4,a
        jr nz,rk10
        set 3,c
rk10:   ld a,$BF
        in a,($FE)
        rra
        jr c,rk11
        set 7,c
rk11:   ld a,$7F
        in a,($FE)
        rra
        jr c,rk12
        bit 0,b
        jr nz,rk12
        set 6,c
rk12:   ld a,c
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

waitn:  push bc
        call waittick
        pop bc
        djnz waitn
        ret

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   ld hl,0
        ld (score),hl
        ld hl,500
        ld (nextx),hl
        ld a,3
        ld (lives),a
        xor a
        ld (fase),a
        ld a,(23672)
        ld (lastf),a
gm1:    call setupfase
        call playfase
        or a
        jr nz,gend
        call fasebonus
        ld hl,fase
        inc (hl)
        jr gm1
gend:   xor a
        out ($FE),a
        ld bc,(score)
        ret

; Prepara la fase: mapa, marcador, dificultad y enemigos
setupfase: ld hl,$4000
        ld de,$4001
        ld bc,6143
        ld (hl),0
        ldir
        ld hl,$5800
        ld de,$5801
        ld bc,767
        ld (hl),$47
        ldir
        ld hl,HOLES
        ld de,HOLES+1
        ld bc,NHOLE*8-1
        ld (hl),0
        ldir
        ld hl,POPS
        ld de,POPS+1
        ld bc,NPOP*12-1
        ld (hl),0
        ldir
        xor a
        ld (tankon),a
        ld (tankused),a
        ld a,AIRMAX
        ld (air),a
        call buildmap
        call drawmap
        ld a,(fase)             ; dificultad con la fase (hasta la 10)
        cp 10
        jr c,sf1
        ld a,10
sf1:    ld (fc),a
        srl a
        ld b,a
        ld a,8                  ; aire: un punto de la barra cada 8 pasos
        sub b
        cp 4
        jr nc,sf2
        ld a,4
sf2:    ld (airk),a
        ld a,(fc)               ; agresividad 140 + 9 x fase
        ld b,a
        add a,a
        add a,a
        add a,a
        add a,b
        add a,140
        ld (aggr),a
        ld b,0                  ; tiempo que tarda cada tipo en escapar
sf3:    ld a,(fc)
        add a,a
        add a,a
        add a,a                 ; 8 x fase
        ld c,a
        ld a,b
        ld hl,escbase
        call tabidx
        sub c
        jr c,sf4
        cp ESCMIN
        jr nc,sf5
sf4:    ld a,ESCMIN
sf5:    ld hl,esct
        ld e,b
        ld d,0
        add hl,de
        ld (hl),a
        ld a,(fc)               ; pasos entre movimientos de cada tipo
        srl a
        ld c,a
        ld a,b
        ld hl,spdbase
        call tabidx
        sub c
        cp 3
        jr nc,sf6
        ld a,3
sf6:    ld hl,spdt
        add hl,de
        ld (hl),a
        inc b
        ld a,b
        cp 3
        jr nz,sf3
        ld a,(fase)             ; enemigos de la fase
        cp 7
        jr c,sf7
        ld a,7
sf7:    ld e,a
        add a,a
        add a,a
        add a,a
        sub e                   ; x 7
        ld hl,comptab
        call tabidx
        xor a
        ld (nenem),a
        ld (killed),a
        ld ix,ENEM
        ld b,NEN
sf8:    ld (ix+0),0
        ld (ix+9),0
        ld a,(hl)
        cp 255
        jr z,sf9
        ld (ix+0),1
        ld (ix+1),a
        push hl
        ld hl,spdt
        call tabidx
        ld (ix+15),a
        pop hl
        inc hl
        ld a,(nenem)
        inc a
        ld (nenem),a
sf9:    ld de,16
        add ix,de
        djnz sf8
        call drawhud
        call resetpos
        ld hl,txtfase           ; FASE nn
        ld bc,2*256+12
        call prints
        ld a,(fase)
        inc a
        call print2
        call render
        ld hl,jingle
sf10:   ld a,(hl)
        or a
        jr z,sf11
        push hl
        ld c,a
        ld b,60
        call tone
        ld b,3
        call waitn
        pop hl
        inc hl
        jr sf10
sf11:   ld b,25
        call waitn
        jp clrmsg

; Todos a su sitio: se cierran los agujeros, los enemigos vuelven a
; entrar por arriba y el astronauta sale abajo con el aire lleno
resetpos: ld a,(tankon)
        or a
        call nz,tankoff
        ld ix,POPS              ; quita los puntos que se estaban viendo
        ld b,NPOP
        ld de,12
rp0:    ld a,(ix+0)
        or a
        jr z,rp00
        ld (ix+0),1
rp00:   add ix,de
        djnz rp0
        call popupd
        ld ix,HOLES
        ld b,NHOLE
rp1:    push bc
        ld a,(ix+0)
        or a
        jr z,rp2
        ld (ix+7),0
        call closehole
rp2:    ld de,8
        add ix,de
        pop bc
        djnz rp1
        ld ix,ENEM
        ld b,0
rp3:    ld a,(ix+0)
        or a
        jr z,rp5
        cp 5
        jr nz,rp4
        ld (ix+0),0
        ld hl,killed
        inc (hl)
        jr rp5
rp4:    ld (ix+0),6
        ld a,b
        ld hl,spawnt
        call tabidx
        ld (ix+8),a
        ld a,b
        ld hl,spawnc
        call tabidx
        ld (ix+2),a
        ld (ix+3),3
        call rnd
        and 1
        ld (ix+4),a
        xor a
        ld (ix+7),a
        ld (ix+14),a
        inc a
        ld (ix+6),a
rp5:    ld de,16
        add ix,de
        inc b
        ld a,b
        cp NEN
        jr nz,rp3
        ld a,PX0
        ld (px),a
        ld a,PY0
        ld (py),a
        xor a
        ld (pface),a
        ld (pframe),a
        ld (pmovt),a
        ld (pdigt),a
        ld (diglatch),a
        ld (pfall),a
        ld (pdead),a
        ld a,$47
        ld (pattr),a
        ld a,AIRMAX
        ld (air),a
        ld a,(airk)
        ld (airt),a
        jp drawair

; Bucle de una fase: A = 0 superada, 1 sin vidas, 2 abandona
playfase: call waittick
        ld hl,tick
        inc (hl)
        call render
        call popupd
        call readkeys
        ld (keys),a
        bit 6,a
        jr z,pf1
        ld a,2
        ret
pf1:    bit 7,a
        call nz,pause
        call playerupd
        call collide
        call enemiesupd
        call collide
        call airupd
        call tankupd
        ld a,(pdead)
        or a
        jr z,pf2
        call pdie
        ld a,(lives)
        or a
        ld a,1
        ret z
        call resetpos
        jr playfase
pf2:    ld a,(nenem)
        ld b,a
        ld a,(killed)
        cp b
        jr c,playfase
        call render
        xor a
        ret

pause:  ld hl,txtpause
        ld c,13
        call msg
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
        jp clrmsg

; El aire baja; al acabarse se pierde una vida
airupd: ld hl,airt
        dec (hl)
        ret nz
        ld a,(airk)
        ld (hl),a
        ld hl,air
        ld a,(hl)
        or a
        jr z,au2
        dec (hl)
        call drawair
        ld a,(air)              ; alarma cuando queda poco
        cp 48
        ret nc
        and 3
        ret nz
        ld bc,30*256+28
        jp tone
au2:    ld a,1
        ld (pdead),a
        ret

; El astronauta parpadea y se pierde una vida
pdie:   ld b,40
pdl:    push bc
        call waittick
        pop bc
        push bc
        ld a,b
        and 4
        ld a,$42
        jr z,pd3
        ld a,$47
pd3:    ld (pattr),a
        call render
        pop bc
        push bc
        ld a,b
        add a,a
        add a,20
        ld c,a
        ld b,12
        call tone
        pop bc
        djnz pdl
        ld hl,lives
        dec (hl)
        call drawlives
        ld b,20
        jp waitn

; Fase superada: el aire que sobra se cuenta como puntos
fasebonus: ld hl,txtfase
        ld bc,2*256+8
        call prints
        ld a,(fase)
        inc a
        call print2
        ld hl,txtdone
        call prints
        ld b,25
        call waitn
fb1:    ld a,(air)
        or a
        jr z,fb2
        dec a
        ld (air),a
        call drawair
        ld a,1
        call addscore
        ld a,(air)
        add a,20
        ld c,a
        ld b,8
        call tone
        jr fb1
fb2:    ld b,50
        jp waitn

; ---------------------------------------------------------------------
;  Astronauta
; ---------------------------------------------------------------------
playerupd: ld a,(pfall)
        or a
        jp nz,pfalls
        ld a,(pmovt)
        or a
        jr z,pu0
        dec a
        ld (pmovt),a
pu0:    ld a,(py)
        inc a
        ld (pfeet),a
        inc a
        ld b,a
        ld a,(px)
        ld c,a
        call cellat
        ld (punder),a
        ld a,(keys)
        and %00110000
        jp nz,pldig
        ld a,(pframe)
        cp 4
        jr nz,pu1
        xor a
        ld (pframe),a
pu1:    ld a,(pmovt)
        or a
        ret nz
        ld a,(keys)
        bit 2,a
        jr z,pu2
        ld a,(pfeet)            ; sube si a la altura de los pies hay escalera
        ld b,a
        ld a,(px)
        ld c,a
        call cellat
        call isladder
        jr nc,pu2
        ld hl,py
        dec (hl)
        jp pclimb
pu2:    ld a,(keys)
        bit 3,a
        jr z,pu3
        ld a,(punder)           ; baja si debajo de los pies hay escalera
        call isladder
        jr nc,pu3
        ld hl,py
        inc (hl)
        jp pclimb
pu3:    ld a,(punder)           ; andar solo con los pies en un piso
        call isfloor
        ret nc
        ld a,(pframe)
        cp 2
        jr c,pu4
        xor a
        ld (pframe),a
pu4:    ld a,(pfeet)
        inc a
        ld b,a
        ld a,(keys)
        bit 0,a
        jr z,pu5
        ld a,1
        ld (pface),a
        ld a,(px)
        or a
        ret z
        dec a
        ld c,a
        call pcanwalk
        ret nc
        ld hl,px
        dec (hl)
        jr pwalk
pu5:    bit 1,a
        ret z
        xor a
        ld (pface),a
        ld a,(px)
        inc a
        cp 32
        ret nc
        ld c,a
        call pcanwalk
        ret nc
        ld hl,px
        inc (hl)
pwalk:  ld a,(pframe)
        xor 1
        and 1
        ld (pframe),a
        ld a,PSPD
        ld (pmovt),a
        ld a,(pfeet)            ; ha pisado un agujero abierto: se cae
        inc a
        ld b,a
        ld a,(px)
        ld c,a
        call cellat
        cp 7
        jr nz,pw1
        ld a,1
        ld (pfall),a
        ld a,5
        ld (pframe),a
        ld bc,10*256+30
        jp tone
pw1:    ld bc,2*256+90
        jp tone
pclimb: ld a,(pframe)
        xor 1
        and 1
        or 2
        ld (pframe),a
        ld a,PSPD
        ld (pmovt),a
        ld bc,2*256+60
        jp tone

; Acarreo si el astronauta puede ir a la celda B, C: un piso o un
; agujero abierto en el que no haya nadie (por el que se tira)
pcanwalk: call cellat
        call isfloor
        ret c
        cp 7
        jr nz,pcw1
        push ix
        call findhole
        jr nc,pcw0
        ld a,(ix+7)
        or a
        jr nz,pcw0
        pop ix
        scf
        ret
pcw0:   pop ix
pcw1:   or a
        ret

; Cae una fila por paso con los brazos en alto; sigue por los agujeros
; abiertos de debajo y al llegar a un piso se levanta
pfalls: ld hl,py
        inc (hl)
        ld a,(hl)
        add a,a
        add a,a
        add a,30
        ld c,a
        ld b,8
        call tone
        ld a,(py)
        add a,2
        ld b,a
        sub 5
        and 3
        ret nz
        ld a,(px)
        ld c,a
        call cellat
        cp 7
        ret z
        xor a
        ld (pfall),a
        ld (pframe),a
        ld a,PSPD*2
        ld (pmovt),a
        ld b,90
        jp noise

; Z cava y X tapa en el piso, al lado de los pies hacia donde mira
pldig:  ld a,(punder)
        call isfloor
        ret nc
        ld a,(pfeet)
        inc a
        ld b,a
        ld a,(px)
        ld c,a
        ld a,(pface)
        or a
        jr z,pg2
        dec c
        jr pg3
pg2:    inc c
pg3:    ld a,4
        ld (pframe),a
        ld a,b
        cp 21                   ; el piso de abajo no se cava
        ret nc
        ld a,c
        cp 32
        ret nc
        ld a,(pdigt)
        or a
        jr z,pg4
        dec a
        ld (pdigt),a
        ret
pg4:    ld a,DIGRATE
        ld (pdigt),a
        call cellat
        ld (tmpv),a
        ld a,(keys)
        bit 4,a
        jr z,pgfill
        ld a,(tmpv)             ; Z: cava un poco mas
        cp 1
        jr z,pgnew
        cp 4
        ret c
        cp 7
        ret nc
        call findhole
        ret nc
        inc (ix+3)
        ld a,(ix+3)
        cp 4
        jr c,pgset
        ld (ix+5),HOLET         ; abierto
        push bc
        ld bc,20*256+40
        call tone
        pop bc
        jr pgset
pgfill: ld a,(tmpv)             ; X: tapa un poco
        cp 4
        ret c
        cp 8
        ret nc
        call findhole
        ret nc
        dec (ix+3)
        jr z,pgclose
        push bc
        ld bc,15*256+60
        call tone
        pop bc
pgset:  ld a,(ix+3)
        add a,3
        ld e,a
        push hl
        call mapaddr
        ld (hl),e
        pop hl
        call drawcellm
        ld b,30
        jp noise
pgclose: call closehole
        ld b,120
        jp noise
pgnew:  call freehole
        ret nc
        ld (ix+0),1
        ld (ix+1),c
        ld (ix+2),b
        ld (ix+3),1
        ld (ix+4),0
        ld (ix+5),HOLET
        ld (ix+7),0
        jr pgset

; ---------------------------------------------------------------------
;  Agujeros
; ---------------------------------------------------------------------
; B = fila, C = columna -> IX agujero, A = numero; acarreo si lo hay
findhole: ld ix,HOLES
        ld e,0
fh1:    ld a,(ix+0)
        or a
        jr z,fh2
        ld a,(ix+1)
        cp c
        jr nz,fh2
        ld a,(ix+2)
        cp b
        jr nz,fh2
        ld a,e
        scf
        ret
fh2:    push de
        ld de,8
        add ix,de
        pop de
        inc e
        ld a,e
        cp NHOLE
        jr nz,fh1
        or a
        ret

freehole: ld ix,HOLES
        ld e,NHOLE
fr1:    ld a,(ix+0)
        or a
        scf
        ret z
        push de
        ld de,8
        add ix,de
        pop de
        dec e
        jr nz,fr1
        or a
        ret

holeptr: ld ix,HOLES
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        add ix,de
        ret

enemyptr: ld ix,ENEM
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        add ix,de
        ret

; Cierra el agujero IX; si tiene un enemigo dentro, cae
closehole: ld (ix+0),0
        ld b,(ix+2)
        ld c,(ix+1)
        push hl
        call mapaddr
        ld (hl),1
        pop hl
        call drawcellm
        ld a,(ix+7)
        or a
        ret z
        ld (ix+7),0
        dec a
        push ix
        call enemyptr
        ld (ix+0),4             ; cae desde el piso del agujero
        ld (ix+14),0            ; enemigos aplastados en la caida
        ld a,(ix+3)
        sub 4
        rrca
        rrca
        and $3F
        ld (ix+12),a
        pop ix
        ret

; ---------------------------------------------------------------------
;  Enemigos
; ---------------------------------------------------------------------
enemiesupd: ld ix,ENEM
        xor a
        ld (curidx),a
eu1:    call enone
        ld de,16
        add ix,de
        ld hl,curidx
        inc (hl)
        ld a,(hl)
        cp NEN
        jr nz,eu1
        ret

enone:  ld a,(ix+0)
        or a
        ret z
        cp 6
        jr z,ewait
        cp 5
        jr z,edie
        cp 4
        jp z,efall
        cp 3
        jp z,etrapped
        dec (ix+6)              ; anda o sube: a su ritmo
        ret nz
        ld a,(ix+15)
        ld (ix+6),a
        ld a,(ix+7)
        xor 1
        ld (ix+7),a
        ld a,(ix+0)
        cp 2
        jp z,climbstep
        jp walkstep

ewait:  dec (ix+8)
        ret nz
        ld (ix+0),1
        ret

edie:   dec (ix+8)
        ret nz
        ld (ix+0),0
        ld hl,killed
        inc (hl)
        ret

; Anda por el piso; en las escaleras decide si sube o baja
walkstep: ld c,(ix+2)
        ld a,(ix+3)
        add a,2
        ld b,a
        call cellat
        cp 7
        jp z,etrap
        ld (eunder),a
        ld a,(ix+14)
        or a
        jr z,ws1
        dec (ix+14)
        jr wshor
ws1:    dec b
        call cellat             ; escalera hacia arriba
        call isladder
        ld a,0
        rla
        ld (ecan),a
        ld a,(eunder)           ; escalera hacia abajo
        call isladder
        jr nc,ws2
        ld hl,ecan
        set 1,(hl)
ws2:    ld a,(ecan)
        or a
        jr z,wshor
        ld a,(py)               ; piso del astronauta y del enemigo
        sub 3
        rrca
        rrca
        and $3F
        ld d,a
        ld a,(ix+3)
        sub 3
        rrca
        rrca
        and $3F
        ld e,a
        call rnd
        ld hl,aggr
        cp (hl)
        jr nc,ws4
        ld a,d
        cp e
        jr z,ws4
        jr c,ws3
        ld a,(ecan)             ; el astronauta esta mas abajo
        bit 1,a
        jr z,ws4
        ld a,1
        jr eclimb
ws3:    ld a,(ecan)             ; el astronauta esta mas arriba
        bit 0,a
        jr z,ws4
        ld a,255
        jr eclimb
ws4:    call rnd
        cp 50
        jr nc,wshor
        ld a,(ecan)
        cp 3
        jr nz,ws5
        call rnd
        and 1
        inc a
ws5:    cp 1
        ld a,255
        jr z,eclimb
        ld a,1
eclimb: ld (ix+5),a
        ld (ix+0),2
        jp climbstep

wshor:  ld a,(py)               ; en el mismo piso suele ir a por el
        cp (ix+3)
        jr nz,wh1
        call rnd
        ld hl,aggr
        cp (hl)
        jr nc,wh1
        ld a,(px)
        cp (ix+2)
        jr z,wh1
        ld a,0
        jr nc,wh0
        ld a,1
wh0:    ld (ix+4),a
        jr wh2
wh1:    call rnd
        cp 6
        jr nc,wh2
        ld a,(ix+4)
        xor 1
        ld (ix+4),a
wh2:    ld a,(ix+2)
        bit 0,(ix+4)
        jr z,wh3
        dec a
        jr wh4
wh3:    inc a
wh4:    cp 32
        jr nc,wrev
        ld c,a
        ld a,(ix+3)
        add a,2
        ld b,a
        call cellat
        call isfloor
        jr c,wmove
        cp 4
        jr c,wrev
        cp 8
        jr nc,wrev
        ld (tmpv),a             ; agujero: si ya hay alguien dentro, se da la vuelta
        push ix
        call findhole
        jr nc,whbad
        ld a,(ix+7)
        or a
        jr nz,whbad
        ld a,(tmpv)
        cp 7
        call nz,closehole       ; pisa un agujero a medio cavar y lo cierra
        pop ix
        ld (ix+2),c
        ld a,(tmpv)
        cp 7
        ret nz
        jr etrap
whbad:  pop ix
wrev:   ld a,(ix+4)
        xor 1
        ld (ix+4),a
        ret
wmove:  ld (ix+2),c
        ret

climbstep: ld a,(ix+3)
        add a,(ix+5)
        ld (ix+3),a
        add a,2
        ld b,a
        ld c,(ix+2)
        call cellat
        call isfloor
        ret nc
        ld (ix+0),1             ; llega a un piso: anda un poco antes de otra escalera
        ld (ix+14),3
        ret

; Cae en el agujero abierto de B, C
etrap:  push ix
        call findhole
        jr nc,et1
        ld e,a
        ld a,(ix+7)
        or a
        jr nz,et1
        ld a,(curidx)
        inc a
        ld (ix+7),a
        pop ix
        ld (ix+13),e
        inc (ix+3)
        ld (ix+0),3
        ld a,(ix+1)
        ld hl,esct
        call tabidx
        ld (ix+8),a
        ld bc,6*256+80
        ld e,-10
        jp sweep
et1:    pop ix
        ret

; Atrapado: si nadie lo tapa a tiempo, sale y el agujero se cierra
etrapped: dec (ix+8)
        jr z,et2
        ld a,(ix+8)             ; aviso: un chasquido cada 8 pasos
        cp WARNT
        ret nc
        and 7
        ret nz
        ld bc,3*256+40
        jp tone
et2:
        ld a,(ix+13)
        push ix
        call holeptr
        ld (ix+7),0
        call closehole
        pop ix
        dec (ix+3)
        ld (ix+0),1
        ld a,(ix+4)
        xor 1
        ld (ix+4),a
        ld (ix+14),2
        ld a,(fase)             ; desde la fase 3, el que se escapa sube de
        cp 2                    ; rango: la larva pasa a sargento y el
        jr c,es1                ; sargento a capitan
        ld a,(ix+1)
        cp 2
        jr nc,es1
        inc a
        ld (ix+1),a
        ld hl,spdt
        call tabidx
        ld (ix+15),a
        ld bc,4*256+60
        ld e,-8
        call sweep
es1:    ld a,(ix+15)
        ld (ix+6),a
        ret

; Cae una fila por paso; sigue por los agujeros abiertos de debajo
efall:  inc (ix+3)
        call crushchk
        ld a,(ix+3)
        add a,2
        ld b,a
        sub 5
        and 3
        ret nz
        ld c,(ix+2)
        call cellat
        cp 7
        ret z
        ld a,b                  ; pisos que ha caido
        sub 5
        rrca
        rrca
        and $3F
        sub (ix+12)
        ld e,a                  ; pisos que ha caido (1-4)
        sub (ix+1)              ; hacen falta tipo + 1
        jr z,ef0
        jr nc,ef1
ef0:    ld a,(ix+14)            ; no basta, salvo que haya aplastado a otro:
        or a                    ; entonces mueren todos
        jr z,esurv
ef1:    ld a,(ix+1)             ; puntos de la tabla segun tipo y pisos,
        add a,a                 ; por (aplastados + 1)
        add a,a
        add a,e
        dec a
        ld hl,fallpts
        call tabidx
        ld c,a
        ld b,0
        ld a,(ix+14)
        inc a
        ld d,a
        ld hl,0
ef2:    add hl,bc
        dec d
        jr nz,ef2
        ld a,(ix+14)            ; si ha aplastado a otros, sus puntos una fila
        or a                    ; mas abajo para que se vean todos
        jr z,ekill
        inc (ix+3)
        jr ekill
esurv:  ld (ix+0),1             ; no basta: se levanta aturdido
        ld (ix+14),2
        ld a,(ix+15)
        add a,a
        ld (ix+6),a
        ld bc,10*256+120
        jp tone

; Muere el enemigo IX y da HL x 10 puntos, que se ven donde estaba
ekill:  ld a,(ix+0)
        cp 3
        jr nz,ek1
        ld a,(ix+13)            ; deja libre su agujero
        push ix
        push hl
        call holeptr
        ld (ix+7),0
        pop hl
        pop ix
ek1:    ld (ix+0),5
        ld (ix+8),24
        push hl
        call popadd
        pop de
        call addde
        ld bc,10*256+20
        ld e,12
        jp sweep

; Lo que cae aplasta a los enemigos que encuentra: el doble de sus puntos
crushchk: ld hl,ENEM
        ld b,NEN
cc1:    push bc
        push hl
        push ix
        pop de
        or a
        sbc hl,de
        add hl,de
        jr z,cc2
        ld a,(hl)
        or a
        jr z,cc2
        cp 4
        jr nc,cc2
        inc hl
        inc hl
        ld a,(hl)
        cp (ix+2)
        jr nz,cc2
        inc hl
        ld a,(hl)
        sub (ix+3)
        call absa
        cp 2
        jr nc,cc2
        dec hl
        dec hl
        dec hl
        push ix
        push hl
        pop ix
        ld a,(ix+1)
        ld hl,basept
        call tabidx
        ld l,a
        ld h,0
        add hl,hl
        call ekill
        pop ix
        inc (ix+14)
cc2:    pop hl
        ld de,16
        add hl,de
        pop bc
        djnz cc1
        ret

; ---------------------------------------------------------------------
;  Bombona de oxigeno: desde la fase 3, con menos de un tercio de aire,
;  aparece sobre un piso. Recogerla llena el aire y da 500 puntos; si no
;  se recoge, al rato desaparece (parpadea antes)
; ---------------------------------------------------------------------
tankupd: ld a,(tankon)
        or a
        jr nz,tk3
        ld a,(tankused)         ; como mucho una por fase
        or a
        ret nz
        ld a,(fase)
        cp 2
        ret c
        ld a,(air)
        cp AIRMAX/3
        ret nc
        call rnd                ; no sale en seguida
        cp 4
        ret nc
        call rnd                ; piso al azar (0-4)
        and 7
        cp 5
        ret nc
        add a,a
        add a,a
        add a,5
        ld b,a
        call rnd                ; columna al azar
        and 31
        ld c,a
        call cellat             ; encima de un piso...
        call isfloor
        ret nc
        dec b
        call cellat             ; ...y no en una escalera
        or a
        ret nz
        ld a,(px)               ; ni encima del astronauta
        cp c
        ret z
        ld a,b
        ld (tankr),a
        ld a,c
        ld (tankc),a
        ld a,200
        ld (tankt),a
        ld a,1
        ld (tankon),a
        ld bc,20*256+30
        jp tone
tk3:    ld a,(pfall)            ; la recoge si tiene los pies en su celda
        or a
        jr nz,tk4
        ld a,(px)
        ld hl,tankc
        cp (hl)
        jr nz,tk4
        ld a,(py)
        inc a
        ld hl,tankr
        cp (hl)
        jr nz,tk4
        call tankoff
        ld a,1
        ld (tankused),a
        ld a,AIRMAX
        ld (air),a
        call drawair
        ld a,(tankr)
        ld b,a
        ld a,(tankc)
        ld c,a
        ld hl,50
        push hl
        call popbc
        pop de
        call addde
        ld bc,8*256+60
        ld e,-6
        jp sweep
tk4:    ld a,(tick)
        and 1
        ret nz
        ld hl,tankt
        dec (hl)
        ret nz
tankoff: xor a
        ld (tankon),a
        ld a,(tankr)
        ld b,a
        ld a,(tankc)
        ld c,a
        jp drawcellm

; Se dibuja tras borrar a los personajes y antes de dibujarlos
drawtank: ld a,(tankon)
        or a
        ret z
        ld a,(tankr)
        ld b,a
        ld a,(tankc)
        ld c,a
        ld hl,tankgfx
        ld a,(tankt)
        cp 50
        ld a,$45
        jp nc,putglyph
        ld a,(tick)
        and 4
        ld a,$45
        jp z,putglyph
        ld a,$47
        jp putglyph

; ---------------------------------------------------------------------
;  Puntos que se ven un rato donde muere un enemigo
; ---------------------------------------------------------------------
; IX = enemigo, HL = puntos / 10
popadd: ld b,(ix+3)
        ld c,(ix+2)
popbc:  push ix                 ; B, C = fila y columna
        push bc
        push hl
        ld ix,POPS
        ld b,NPOP
pa_1:   ld a,(ix+0)
        or a
        jr z,pa_2
        ld de,12
        add ix,de
        djnz pa_1
        ld ix,POPS
pa_2:   pop hl
        push ix
        pop de
        inc de
        inc de
        inc de
        inc de
        call numtxt
        ld (ix+3),a
        ld (ix+0),40
        pop bc
        ld (ix+1),b
        ld a,c                  ; centrado sobre el enemigo, dentro de la pantalla
        or a
        jr z,pa_3
        dec a
pa_3:   ld c,a
        add a,(ix+3)
        cp 33
        jr c,pa_4
        ld a,32
        sub (ix+3)
        ld c,a
pa_4:   ld (ix+2),c
        pop ix
        ret

; Se escriben despues de dibujar a todos; al acabar se repone el mapa
popupd: ld ix,POPS
        ld b,NPOP
pp1:    push bc
        ld a,(ix+0)
        or a
        jr z,pp4
        dec (ix+0)
        ld b,(ix+1)
        ld c,(ix+2)
        ld e,(ix+3)
        jr z,pp3
        push ix
        pop hl
        inc hl
        inc hl
        inc hl
        inc hl
        push bc
pp2:    ld a,(hl)
        call printat
        inc hl
        dec e
        jr nz,pp2
        pop bc
        ld e,(ix+3)
        ld a,(tick)
        and 4
        ld a,$46
        jr z,pp5
        ld a,$47
pp5:    call fillattr
        jr pp4
pp3:    call drawcellm
        inc c
        dec e
        jr nz,pp3
pp4:    ld de,12
        add ix,de
        pop bc
        djnz pp1
        ret

; HL = puntos / 10 -> cifras en DE sin ceros a la izquierda y un 0 detras; A = largo
numtxt: ld (ntdst),de
        xor a
        ld (ntlen),a
        ld (ntst),a
        ld de,10000
        call ntdig
        ld de,1000
        call ntdig
        ld de,100
        call ntdig
        ld de,10
        call ntdig
        ld a,1
        ld (ntst),a
        ld de,1
        call ntdig
        ld a,'0'
        call ntput
        ld a,(ntlen)
        ret
ntdig:  ld a,'0'
nd1:    or a
        sbc hl,de
        jr c,nd2
        inc a
        jr nd1
nd2:    add hl,de
        cp '0'
        jr nz,nd3
        ld b,a
        ld a,(ntst)
        or a
        ld a,b
        ret z
nd3:    push af
        ld a,1
        ld (ntst),a
        pop af
ntput:  push hl
        ld hl,(ntdst)
        ld (hl),a
        inc hl
        ld (ntdst),hl
        pop hl
        ld a,(ntlen)
        inc a
        ld (ntlen),a
        ret

; Un enemigo que anda o sube y toca al astronauta lo mata
collide: ld ix,ENEM
        ld b,NEN
co1:    ld a,(ix+0)
        cp 1
        jr z,co2
        cp 2
        jr nz,co3
co2:    ld a,(px)
        cp (ix+2)
        jr nz,co3
        ld a,(py)
        sub (ix+3)
        call absa
        cp 2
        jr nc,co3
        ld a,1
        ld (pdead),a
        ret
co3:    ld de,16
        add ix,de
        djnz co1
        ret

; ---------------------------------------------------------------------
;  Presentacion: enemigos junto a la tabla de puntos
; ---------------------------------------------------------------------
titlegfx: call clrmap
        xor a
        ld (mirr),a
        ld bc,6*256+5
        ld hl,enspr
        ld a,$43
        call drawact
        ld bc,9*256+5
        ld hl,enspr+32
        ld a,$44
        call drawact
        ld bc,12*256+5
        ld hl,enspr+64
        ld a,$46
        jp drawact

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
; Escaleras de cada fase: hueco (0-3, entre el piso n y el n+1), columna
laytab: dw lay0,lay1,lay2,lay3
lay0:   db 0,3, 0,14, 0,27, 1,7, 1,20, 2,2, 2,16, 2,29, 3,9, 3,22, 255
lay1:   db 0,6, 0,25, 1,1, 1,13, 1,18, 1,30, 2,8, 2,23, 3,4, 3,15, 3,27, 255
lay2:   db 0,10, 0,21, 1,3, 1,16, 1,28, 2,6, 2,12, 2,19, 2,26, 3,1, 3,14, 3,30, 255
lay3:   db 0,2, 0,15, 0,29, 1,8, 1,24, 2,4, 2,16, 2,27, 3,10, 3,21, 255

; Enemigos de cada fase (0 larva, 1 sargento, 2 capitan), 7 bytes por fase
comptab: db 0,0,0,255,255,255,255
        db 0,0,0,1,255,255,255
        db 0,0,1,1,255,255,255
        db 0,0,1,2,255,255,255
        db 0,1,1,2,255,255,255
        db 0,0,1,1,2,255,255
        db 0,1,1,2,2,255,255
        db 0,1,1,1,2,2,255

spawnt: db 15,45,75,105,135,165 ; pasos hasta que entra cada enemigo
spawnc: db 4,27,15,9,22,1       ; columna por la que entra
escbase: db 250,200,160         ; pasos que tarda en escapar (10, 8 y 6,4 s)
spdbase: db 6,5,7               ; pasos entre movimientos
basept: db 10,30,80             ; puntos / 10 de cada tipo (aplastado, el doble)
fallpts: db 10,30,50,80          ; larva: puntos / 10 por caer 1, 2, 3 o 4 pisos
        db 30,30,80,120         ; sargento (1 piso: solo si aplasta a otro)
        db 80,80,80,200         ; capitan (1 o 2 pisos: solo si aplasta)
encol:  db $43,$44,$46
partab: db 0,$80,$C0,$E0,$F0,$F8,$FC,$FE
jingle: db 80,60,50,40,0

txt1up: db "1UP",0
txtrec: db "REC",0
txtair: db "AIRE",0
txtfase: db "FASE ",0
txtlives: db "VIDAS ",0
txtdone: db " SUPERADA",0
txtpause: db "PAUSA",0
txtsp16: db "                ",0

; Celdas del mapa y su color
cellgfx: db 0,0,0,0,0,0,0,0
        db $FF,$C3,$A5,$99,$99,$A5,$C3,$FF      ; piso
        db $42,$7E,$42,$42,$42,$7E,$42,$42      ; escalera
        db $FF,$42,$7E,$42,$42,$7E,$42,$FF      ; escalera en el piso
        db $00,$00,$A5,$99,$99,$A5,$C3,$FF      ; agujero 1
        db $00,$00,$00,$00,$99,$A5,$C3,$FF      ; agujero 2
        db $00,$00,$00,$00,$00,$00,$C3,$FF      ; agujero 3
        db $00,$00,$00,$00,$00,$00,$00,$00      ; agujero abierto: hueco
cellattr: db $47,$42,$45,$45,$42,$42,$42,$42

; Astronauta (mirando a la derecha): anda 1, anda 2, escalera 1 y 2, cava, cae
astspr: db $00,$3C,$42,$4E,$4E,$3C,$18,$7C,$FE,$BC,$BC,$3C,$24,$24,$24,$36
        db $00,$3C,$42,$4E,$4E,$3C,$18,$7C,$FE,$BC,$BC,$3C,$24,$42,$42,$63
        db $00,$3C,$7E,$7E,$7E,$3C,$99,$FF,$3C,$3C,$3C,$3C,$24,$24,$24,$66
        db $00,$3C,$7E,$7E,$7E,$3C,$18,$7E,$BD,$BD,$3C,$3C,$24,$66,$42,$C3
        db $00,$3C,$42,$4E,$4E,$3C,$18,$7C,$7E,$3D,$3D,$3C,$25,$25,$27,$37
        db $00,$81,$99,$BD,$BD,$99,$5A,$3C,$3C,$3C,$3C,$3C,$24,$42,$81,$00
tankgfx: db $18,$3C,$7E,$42,$5A,$5A,$42,$7E

; Enemigos, dos dibujos cada uno: larva, sargento, capitan
enspr:  db $00,$00,$42,$24,$3C,$7E,$DB,$DB,$FF,$7E,$3C,$7E,$FF,$BD,$A5,$24
        db $00,$81,$42,$24,$3C,$7E,$DB,$DB,$FF,$7E,$3C,$7E,$FF,$BD,$24,$66
        db $00,$00,$00,$18,$3C,$7E,$5A,$7E,$BD,$99,$7E,$BD,$3C,$42,$81,$81
        db $00,$00,$00,$18,$3C,$7E,$5A,$7E,$3C,$5A,$FF,$3C,$5A,$81,$42,$42
        db $3C,$7E,$DB,$FF,$C3,$7E,$3C,$FF,$FF,$BD,$BD,$FF,$66,$66,$66,$E7
        db $3C,$7E,$FF,$FF,$C3,$7E,$3C,$FF,$FF,$BD,$BD,$FF,$66,$66,$C3,$C3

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
fase:   db 0
fc:     db 0
air:    db 0
airt:   db 0
airk:   db 0
airat:  db 0
aggr:   db 0
esct:   db 0,0,0
spdt:   db 0,0,0
nenem:  db 0
killed: db 0
curidx: db 0
eunder: db 0
ecan:   db 0
tmpv:   db 0
mirr:   db 0
aattr:  db 0
px:     db 0
py:     db 0
pfeet:  db 0
punder: db 0
pface:  db 0
pframe: db 0
pmovt:  db 0
pdigt:  db 0
diglatch: db 0
pfall:  db 0
tankon: db 0
tankused: db 0
tankr:  db 0
tankc:  db 0
tankt:  db 0
pdead:  db 0
pattr:  db 0
pdrawn: db 0
pdx:    db 0
pdy:    db 0
ntdst:  dw 0
ntlen:  db 0
ntst:   db 0

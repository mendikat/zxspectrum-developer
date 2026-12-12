; =====================================================================
;  MONACO SPRINT - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde MONACO.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara la tabla de lineas, los coches girados y los GDU A-J
;    49155  juega una partida completa; devuelve en BC los puntos / 5
;    49158  record / 5 (2 bytes, lo escribe BASIC antes de jugar)
;
;  El circuito son cuatro carriles rectangulares, uno dentro de otro.
;  Los muros se cortan en cruz por el centro: una franja horizontal a
;  media altura y una vertical a media anchura son las zonas de los
;  huecos (sin puntos). A cada lado, entre el borde y el circuito, hay
;  un pasillo lateral: dos carriles unidos arriba y abajo por una
;  horquilla, sin ninguna otra salida que la zona de los huecos.
;
;  Los coches avanzan siempre por su carril: siguen recto y giran solos
;  en las esquinas; nunca dan marcha atras ni eligen camino. Lo unico
;  que se puede hacer es cambiar de carril, y solo en la zona de los
;  huecos: al entrar en ella, con una direccion de lado respecto a la
;  marcha el coche se pasa en diagonal al carril de al lado (16 pixeles
;  de lado mientras avanza 8) y sigue en el mismo sentido. La tecla se
;  recuerda unos instantes, para no tener que acertar el momento justo.
;  Tu coche empieza en sentido contrario a las agujas del reloj y los
;  rivales a favor: el choque es de frente. La horquilla de un pasillo
;  lateral da la vuelta al coche: es la unica manera de cambiar de
;  sentido.
;
;  Los rivales, en la zona de los huecos, se pasan hacia tu carril con
;  una probabilidad que sube con la ronda: miran a que "profundidad"
;  (0 el carril de fuera del pasillo lateral ... 5 el de dentro del
;  circuito) les llevaria cada lado y toman el que les acerca a la tuya.
;  A veces cambian de carril al azar.
;
;  Cada punto vale 5 por el numero de ronda (5, 10, 15...). De vez en
;  cuando un rival deja una fila de 5 rombos huecos en su carril: cada
;  uno vale 25 por ronda (25, 50, 75...); cada rival deja como mucho
;  20 por ronda. Durante la ronda los rivales
;  van cada vez mas deprisa: cada 10 segundos, un cuarto de pixel mas
;  por fotograma, hasta 2. Al limpiar el circuito hay una bonificacion
;  de 100 por ronda. Hay un rival en la ronda 1 y uno mas en cada ronda,
;  hasta 5, cada uno saliendo de un lado. Los rivales se atraviesan
;  entre ellos: solo chocan contigo.
;  Dos veces por ronda sale un premio en un carril, y se queda hasta
;  que te lo comes: llave inglesa 1000 (rondas 1 y 2), lata de gasolina
;  2000 (2 y 3), llave 3000 (3 y 4) y desde la ronda 5 solo banderas a
;  cuadros, 5000. Al comerlo, sus puntos se ven un momento escritos
;  encima. Vida extra a los 10000.
;
;  Pantalla en celdas: fila 0 marcador, filas 1-22 el circuito, fila 23
;  vidas. En la isla del centro, la ronda y los mensajes. Los coches son
;  de 8x8 pixeles, se dibujan con XOR y se mueven pixel a pixel; en los
;  carriles siempre estan alineados con las celdas en un eje.
; =====================================================================

MAP     EQU $E000       ; 24 x 32 celdas: 0 nada, 1 carril con punto,
                        ; 2 zona de los huecos (sin punto), 3 muro,
                        ; 4 carril sin punto
LTLO    EQU $F000       ; byte bajo de la direccion de cada linea (y = 0-191)
LTHI    EQU $F100       ; y el alto
SPR     EQU $F200       ; coches: 2 tipos x 4 sentidos x 8 bytes
UDG     EQU 65368

ROADAT  EQU $46         ; carriles: puntos amarillos sobre negro
WALLAT  EQU $45         ; muros cian
HUDAT   EQU $47
PLAT    EQU $47         ; tu coche, blanco
EN1AT   EQU $42         ; rival rojo
EN2AT   EQU $43         ; otros rivales magenta y verde
EN3AT   EQU $44
NUMAT   EQU $46

; Coche (IX): +0 activo, +1 x, +2 y, +3 sentido (0 derecha, 1 abajo,
; 2 izquierda, 3 arriba), +4 sentido en que sigue tras cambiar de
; carril, +5 pixeles que le quedan para cambiar de carril (0 no cambia),
; +6 velocidad (octavos de pixel por fotograma), +7 resto, +8 dibujo
; (0 tu coche, 1 rival), +9 atributo, +10 dibujado, +11/+12/+13 x, y y
; sentido con que se dibujo, +14 0 tu coche / 1 rival, +15 cambios de
; carril en esta pasada por la zona de los huecos
CARS    EQU $F240       ; NCARS coches x 16 bytes: el tuyo y los rivales
NCARS   EQU 6
SPDT    EQU 500         ; cada 10 segundos los rivales van mas deprisa
ESPMAX  EQU 16          ; hasta 2 pixeles por fotograma
BIGN    EQU 5           ; rombos seguidos que deja un rival
IT1     EQU 750         ; el primer premio sale a los 15 segundos
IT2     EQU 2000        ; el segundo a los 40
TXTDUR  EQU 50          ; los puntos del premio comido se ven 1 s
BIGMAX  EQU 20          ; rombos como mucho por rival y ronda

        ORG 49152
        jp setup
        jp game
hiscore: dw 0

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
        ld hl,SPR               ; coches girados
        ld de,SPR+1
        ld bc,63
        ld (hl),0
        ldir
        ld hl,gcar
        ld de,SPR
        call mkrot
        ld hl,gtruck
        ld de,SPR+32
        call mkrot
        ld hl,SPR               ; GDU: A tu coche a la derecha, B a la
        ld de,UDG               ; izquierda, C rival a la derecha,
        ld bc,8                 ; D a la izquierda, E un punto, F un rombo
        ldir
        ld hl,SPR+16
        ld bc,8
        ldir
        ld hl,SPR+32
        ld bc,8
        ldir
        ld hl,SPR+48
        ld bc,8
        ldir
        ld hl,gdot
        ld bc,8
        ldir
        ld hl,gbig
        ld bc,8
        ldir
        ld hl,gwrench           ; G-J los premios
        ld bc,32
        ldir
        ret

; HL = dibujo mirando a la derecha, DE = destino de los 4 sentidos
mkrot:  push de
        ld bc,8
        ldir
        pop hl
        ld b,3
mr1:    push bc
        ld d,h
        ld e,l
        ld a,e
        add a,8
        ld e,a
        push de
        call rot90
        pop hl
        pop bc
        djnz mr1
        ret

; Gira 90 grados a la derecha los 8 bytes de HL en DE (a cero)
rot90:  ld c,1
rt1:    push de
        ld a,(hl)
        ld b,8
rt2:    rlca
        jr nc,rt3
        push af
        ld a,(de)
        or c
        ld (de),a
        pop af
rt3:    inc de
        djnz rt2
        pop de
        inc hl
        sla c
        jr nc,rt1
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

absa:   or a
        ret p
        neg
        ret

div8:   rrca
        rrca
        rrca
        and 31
        ret

; B = fila, C = columna -> HL en la pantalla, en los atributos o en el mapa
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
        or $E0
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
;  Teclado: bit 0 izquierda (O 5), 1 derecha (P 8), 2 arriba (Q 7),
;  3 abajo (A 6), 4 acelera (ESPACIO M 0), 6 BREAK (CAPS+ESPACIO),
;  7 pausa (ENTER)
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
rk4:    ld a,$F7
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
        jr c,rk7
        set 1,c
rk7:    rra
        jr c,rk8
        set 2,c
rk8:    rra
        jr c,rk9
        set 3,c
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

; ---------------------------------------------------------------------
;  Marcador
; ---------------------------------------------------------------------
; Los puntos se guardan divididos entre 5
drawscore: ld hl,(score)
        call mul5
        ld bc,7
        jp pnum6
drawhi: ld hl,(hiscore)
        call mul5
        ld bc,26
        jp pnum6

; A:HL = HL * 5
mul5:   ld d,h
        ld e,l
        xor a
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,de
        adc a,0
        ret

; A:HL = valor de 24 bits: 6 cifras en B, C
pnum6:  ld (n24),hl
        ld (n24h),a
        ld hl,p10t
        ld a,6
pn0:    ld (ndig),a
        ld e,(hl)               ; DE y pw = potencia de 10
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld (pw),a
        push hl
        ld a,'0'
        ld (digit),a
pn1:    ld hl,(n24)             ; resta mientras se pueda
        or a
        sbc hl,de
        ld a,(n24h)
        push hl
        ld hl,pw
        sbc a,(hl)
        pop hl
        jr c,pn2
        ld (n24),hl
        ld (n24h),a
        ld hl,digit
        inc (hl)
        jr pn1
pn2:    ld a,(digit)
        call printat
        pop hl
        ld a,(ndig)
        dec a
        jr nz,pn0
        ret

; A = puntos / 5
addscore: ld e,a
        ld d,0
addde:  ld hl,(score)           ; DE = puntos / 5
        add hl,de
        ld (score),hl
        call drawscore
        ld hl,(score)           ; una vida extra a los 10000
        ld de,(nextx)
        or a
        sbc hl,de
        jr c,as1
        ld hl,$FFFF             ; y ya no hay mas
        ld (nextx),hl
        ld a,(lives)
        cp 8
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

drawlives: ld bc,23*256
        ld e,32
        ld a,HUDAT
        call fillattr
        ld b,23
        ld c,0
dl0:    ld a,' '                ; borra la fila
        call printat
        ld a,c
        cp 20
        jr nz,dl0
        ld a,(lives)
        or a
        ret z
        ld c,1
dl1:    push af
        ld hl,SPR
        ld a,PLAT
        call putglyph
        inc c
        inc c
        pop af
        dec a
        jr nz,dl1
        ret

drawhud: ld b,0
        ld c,0
        ld hl,txtpts
        call prints
        ld c,19
        ld hl,txtrec
        call prints
        call drawscore
        call drawhi
        ld bc,7
        ld e,6
        ld a,NUMAT
        call fillattr
        ld bc,26
        ld e,6
        ld a,NUMAT
        call fillattr
        call drawlives
drawisle: ld bc,10*256+13        ; la ronda, en la isla
        ld hl,txtronda
        call prints
        ld bc,11*256+15
        ld a,(round)
        inc a
        cp 100
        jr c,dh1
        ld a,99
dh1:    jp print2

; HL = mensaje de 6 letras en la isla
imsg:   ld bc,13*256+13
        jp prints
iclear: ld hl,txtblank
        jr imsg

; ---------------------------------------------------------------------
;  Circuito
; ---------------------------------------------------------------------
; Construye el mapa con los rectangulos de mapdat: tipo (0 borde, 1
; lleno), fila y columna de arriba a la izquierda, de abajo a la
; derecha y valor. Cuenta los puntos.
buildmap: ld hl,MAP
        ld de,MAP+1
        ld bc,767
        ld (hl),0
        ldir
        ld hl,mapdat
bm1:    ld a,(hl)
        cp 255
        jr z,bm2
        ld de,bkind
        ld bc,6
        ldir
        push hl
        call bmrect
        pop hl
        jr bm1
bm2:    ld hl,MAP               ; cuenta los puntos
        ld de,0
        ld bc,768
bm3:    ld a,(hl)
        cp 1
        jr nz,bm4
        inc de
bm4:    inc hl
        dec bc
        ld a,b
        or c
        jr nz,bm3
        ld (dotsleft),de
        ret

bmrect: ld a,(br1)
        ld b,a
bmr1:   ld a,(bc1)
        ld c,a
bmr2:   ld a,(bkind)
        or a
        jr nz,bmset
        ld a,(br1)
        cp b
        jr z,bmset
        ld a,(br2)
        cp b
        jr z,bmset
        ld a,(bc1)
        cp c
        jr z,bmset
        ld a,(bc2)
        cp c
        jr nz,bmnx
bmset:  call mapaddr
        ld a,(bval)
        ld (hl),a
bmnx:   ld a,(bc2)
        cp c
        jr z,bmr3
        inc c
        jr bmr2
bmr3:   ld a,(br2)
        cp b
        ret z
        inc b
        jr bmr1

; Dibuja el circuito: puntos y muros (lineas finas por el centro de la
; celda, unidas con los muros vecinos)
drawmaze: ld hl,$4000
        ld de,$4001
        ld bc,6143
        ld (hl),0
        ldir
        ld hl,$5800
        ld de,$5801
        ld bc,767
        ld (hl),HUDAT
        ldir
        ld b,0
dm1:    ld c,0
dm2:    call drawcell
        inc c
        ld a,c
        cp 32
        jr nz,dm2
        inc b
        ld a,b
        cp 24
        jr nz,dm1
        ret

; Dibuja la celda B, C segun el mapa (conserva B, C)
drawcell: call mapaddr
        ld a,(hl)
        cp 1
        jr z,dcdot
        cp 3
        jr z,dcwall
        cp 5
        jr z,dcbig
        cp 6
        jr nc,dcitem
        or a
        ld a,HUDAT              ; 0: fuera del circuito
        jr z,dc1
        ld a,ROADAT             ; 2, 4: carril vacio
dc1:    ld hl,gempty
        jp putglyph
dcdot:  ld hl,gdot
        ld a,ROADAT
        jp putglyph
dcbig:  ld hl,gbig
        ld a,ROADAT
        jp putglyph
dcwall: call wallg
        ld hl,gbuf
        ld a,WALLAT
        jp putglyph
dcitem: sub 6                   ; 6-9: premio
        call iteminfo
        push hl
        ld a,6
        call tabidx             ; color
        pop hl
        push af
        ld e,(hl)               ; dibujo
        inc hl
        ld d,(hl)
        ex de,hl
        pop af
        jp putglyph

; A = premio (0-3) -> HL en su entrada de itemi
iteminfo: add a,a
        add a,a
        add a,a
        ld hl,itemi
        add a,l
        ld l,a
        ret nc
        inc h
        ret

wallg:  ld hl,gbuf
        ld e,8
wg0:    ld (hl),0
        inc hl
        dec e
        jr nz,wg0
        ld a,$18
        ld (gbuf+3),a
        ld (gbuf+4),a
        dec b                   ; arriba
        call iswall
        inc b
        jr nc,wg1
        ld a,$18
        ld (gbuf),a
        ld (gbuf+1),a
        ld (gbuf+2),a
wg1:    inc b                   ; abajo
        call iswall
        dec b
        jr nc,wg2
        ld a,$18
        ld (gbuf+5),a
        ld (gbuf+6),a
        ld (gbuf+7),a
wg2:    dec c                   ; izquierda
        call iswall
        inc c
        jr nc,wg3
        ld a,(gbuf+3)
        or $F0
        ld (gbuf+3),a
        ld (gbuf+4),a
wg3:    inc c                   ; derecha
        call iswall
        dec c
        ret nc
        ld a,(gbuf+3)
        or $0F
        ld (gbuf+3),a
        ld (gbuf+4),a
        ret

; Acarreo si B, C es muro
iswall: ld a,b
        cp 24
        jr nc,iw0
        ld a,c
        cp 32
        jr nc,iw0
        push hl
        call mapaddr
        ld a,(hl)
        pop hl
        cp 3
        jr nz,iw0
        scf
        ret
iw0:    or a
        ret

; Acarreo si A es una celda por la que se puede pasar (1, 2, 4)
isroad: or a
        ret z
        cp 3
        jr z,ir0
        scf
        ret
ir0:    or a
        ret

; A = profundidad de B, C (0 carril de fuera ... 3 de dentro, 4 la isla)
depth:  ld a,b
        cp 24
        jr nc,dp0
        ld a,c
        cp 32
        jr nc,dp0
        push hl
        push de
        ld hl,vring
        ld a,b
        call tabidx
        ld d,a
        ld hl,hring
        ld a,c
        call tabidx
        cp d
        jr c,dp1
        ld a,d
dp1:    pop de
        pop hl
        ret
dp0:    xor a
        ret

; A = sentido: B, C a un paso (nbpos) o a dos (nbpos2) de crow, ccol
nbpos:  push de
        push hl
        ld e,a
        ld d,0
        ld hl,dyt
        add hl,de
        ld a,(crow)
        add a,(hl)
        ld b,a
        ld hl,dxt
        add hl,de
        ld a,(ccol)
        add a,(hl)
        ld c,a
        pop hl
        pop de
        ret
nbpos2: push de
        push hl
        ld e,a
        ld d,0
        ld hl,dyt
        add hl,de
        ld a,(hl)
        add a,a
        ld b,a
        ld a,(crow)
        add a,b
        ld b,a
        ld hl,dxt
        add hl,de
        ld a,(hl)
        add a,a
        ld c,a
        ld a,(ccol)
        add a,c
        ld c,a
        pop hl
        pop de
        ret

; ---------------------------------------------------------------------
;  Coches
; ---------------------------------------------------------------------
; Dibuja con XOR 8 bytes de (sptr) en x = A, y = (spy)
sprite: ld c,a
        call div8
        ld (scol),a
        ld a,c
        and 7
        ld c,a
        ld b,8
sp1:    push bc
        ld a,(spy)
        ld l,a
        ld h,LTLO/256
        ld a,(scol)
        add a,(hl)
        ld e,a
        inc h
        ld d,(hl)
        ld hl,(sptr)
        ld a,(hl)
        inc hl
        ld (sptr),hl
        ld h,a
        ld l,0
        ld a,c
        or a
        jr z,sp3
sp2:    srl h
        rr l
        dec a
        jr nz,sp2
sp3:    ld a,(de)
        xor h
        ld (de),a
        inc e
        ld a,(de)
        xor l
        ld (de),a
        ld hl,spy
        inc (hl)
        pop bc
        djnz sp1
        ret

; Dibujo del coche IX con lo guardado en +11, +12, +13
carspr: ld a,(ix+8)
        add a,a
        add a,a
        add a,(ix+13)
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,SPR/256
        ld (sptr),hl
csp:    ld a,(ix+12)
        ld (spy),a
        ld a,(ix+11)
        jp sprite

; A = atributo para las celdas que tapa el coche IX (en +11, +12)
carattr: ld (cattr),a
        ld a,(ix+12)
        call div8
        ld (ar0),a
        ld a,(ix+12)
        add a,7
        call div8
        ld (ar1),a
        ld a,(ix+11)
        call div8
        ld (ac0),a
        ld a,(ix+11)
        add a,7
        call div8
        ld (ac1),a
        ld a,(ar0)
        ld b,a
cat1:   ld a,(ac0)
        ld c,a
cat2:   call attraddr
        ld a,(cattr)
        cp ROADAT               ; al borrar, la celda de un premio
        jr nz,cat2a             ; recupera su color
        push hl
        call mapaddr
        ld a,(hl)
        cp 6
        jr c,cat2b
        sub 6
        call iteminfo
        ld a,6
        call tabidx
        pop hl
        jr cat2a
cat2b:  pop hl
        ld a,ROADAT
cat2a:  ld (hl),a
        ld a,(ac1)
        cp c
        jr z,cat3
        inc c
        jr cat2
cat3:   ld a,(ar1)
        cp b
        ret z
        inc b
        jr cat1

drawcar: ld a,(ix+0)
        or a
        ret z
        ld a,(ix+1)
        ld (ix+11),a
        ld a,(ix+2)
        ld (ix+12),a
        ld a,(ix+3)
        ld (ix+13),a
        ld (ix+10),1
        call carspr
        ld a,(ix+9)
        jp carattr

erasecar: ld a,(ix+10)
        or a
        ret z
        ld (ix+10),0
        call carspr
        ld a,ROADAT
        jp carattr

drawall: ld ix,CARS
        ld b,NCARS
da1:    push bc
        call drawcar
        ld de,16
        add ix,de
        pop bc
        djnz da1
        ret
eraseall: ld ix,CARS
        ld b,NCARS
ea0:    push bc
        call erasecar
        ld de,16
        add ix,de
        pop bc
        djnz ea0
        ret

; Avanza el coche IX lo que le toca en este fotograma, pixel a pixel
movecar: ld a,(ix+0)
        or a
        ret z
        ld a,(ix+7)
        add a,(ix+6)
        ld b,a
        and 7
        ld (ix+7),a
        ld a,b
        call div8
        or a
        ret z
        ld b,a
mc1:    push bc
        call step1
        pop bc
        djnz mc1
        ret

; Mueve el coche IX un paso de un pixel en el sentido A
movedir: or a
        jr nz,md1
        inc (ix+1)
        ret
md1:    dec a
        jr nz,md2
        inc (ix+2)
        ret
md2:    dec a
        jr nz,md3
        dec (ix+1)
        ret
md3:    dec (ix+2)
        ret

step1:  ld a,(ix+5)
        or a
        jr z,s1n
        ld a,(ix+4)             ; cambiando de carril: en diagonal, dos
        call movedir            ; pixeles de lado por cada uno adelante,
        dec (ix+5)              ; siempre mirando hacia delante
        bit 0,(ix+5)
        jr nz,s1x
        ld a,(ix+3)
        call movedir
s1x:    ld a,(ix+5)
        or a
        ret nz
        jr s1h
s1n:    ld a,(ix+3)
        call movedir
s1h:    ld a,(ix+1)
        or (ix+2)
        and 7
        ret nz
        ld a,(ix+2)             ; en una celda
        call div8
        ld (crow),a
        ld b,a
        ld a,(ix+1)
        call div8
        ld (ccol),a
        ld c,a
        call mapaddr
        ld a,(hl)
        ld (ccell),a
        ld a,(ix+14)
        or a
        jr nz,s1d
        ld a,(hl)               ; tu coche se come el punto
        cp 1
        jr nz,s1m
        ld (hl),4
        call eatdot
        jr s1f
s1m:    cp 5                    ; o el rombo
        jr nz,s1r
        ld (hl),4
        call eatbig
        jr s1f
s1r:    cp 6                    ; o el premio (6-9)
        jr c,s1f
        ld (hl),4
        sub 6
        call eatitem
        jr s1f
s1d:    ld a,(bigreq)           ; cuando toca, un rival deja una fila de
        or a                    ; rombos en las celdas por las que pasa
        jr z,s1f
        push ix
        pop de                  ; E = este rival
        ld a,(bigcar)
        or a
        jr z,s1p
        cp e                    ; los deja todos el mismo
        jr nz,s1f
s1p:    push hl
        ld a,e                  ; cada rival deja como mucho BIGMAX por
        rrca                    ; ronda (E: $50, $60... -> 0, 1...)
        rrca
        rrca
        rrca
        and 15
        sub 5
        ld hl,ndrop
        call tabidx
        ld (dropp),hl
        pop hl
        cp BIGMAX
        jr c,s1s
        ld a,(bigcar)           ; ya no le quedan: otro sigue la fila
        cp e
        jr nz,s1f
        xor a
        ld (bigcar),a
        jr s1f
s1s:    ld a,(hl)
        cp 4
        jr z,s1o
        cp 1
        jr nz,s1f
        push hl                 ; en lugar de un punto normal: ese ya
        ld hl,(dotsleft)        ; no cuenta para acabar la ronda
        dec hl
        ld (dotsleft),hl
        pop hl
s1o:    ld (hl),5
        ld hl,(dropp)
        inc (hl)
        ld a,e
        ld (bigcar),a
        ld hl,bigreq
        dec (hl)
        jr nz,s1q
        xor a
        ld (bigcar),a
s1q:    ld hl,gbig
        ld a,ROADAT
        call putglyph
s1f:    ld a,(ccell)
        cp 2
        jr z,s1l
        ld (ix+15),0            ; fuera de la zona: cuenta de cambios a 0
        jr s1g
s1l:    ld a,(ix+15)            ; como mucho dos cambios por pasada
        cp 2
        jr nc,s1g
        ld a,(ix+3)             ; la celda de delante tambien es zona: el
        call nbpos              ; cambio avanza una celda y acaba dentro
        call mapaddr
        ld a,(hl)
        cp 2
        jr nz,s1g
        ld a,(ix+14)            ; cambia de carril?
        or a
        jr nz,s1i
        call pwant
        jr s1j
s1i:    call ewant
s1j:    cp 255
        jr z,s1g
        call canshift
        jr nc,s1g
        ld (ix+4),a             ; se pasa 16 pixeles de lado
        ld (ix+5),16
        inc (ix+15)
        ret
s1g:    ld a,(ix+3)             ; sigue el carril
        call open1
        ret c
        inc a                   ; esquina u horquilla: gira hacia el
        and 3                   ; unico lado abierto
        call open1
        jr c,s1k
        add a,2
        and 3
        call open1
        jr c,s1k
        ld a,(ix+3)             ; (no pasa) sin salida
        xor 2
s1k:    ld (ix+3),a
        ret

; Acarreo si se puede avanzar una celda en el sentido A (lo conserva)
open1:  push af
        call nbpos
        call mapaddr
        ld a,(hl)
        call isroad
        jr nc,op0
        pop af
        scf
        ret
op0:    pop af
        or a
        ret

; Acarreo si se puede pasar al carril de al lado en el sentido A: las
; dos celdas de ese lado estan abiertas (conserva A)
canshift: push af
        call nbpos
        call mapaddr
        ld a,(hl)
        call isroad
        jr nc,cs0
        pop af
        push af
        call nbpos2
        ld a,b
        cp 24
        jr nc,cs0
        ld a,c
        cp 32
        jr nc,cs0
        call mapaddr
        ld a,(hl)
        call isroad
        jr nc,cs0
        pop af
        scf
        ret
cs0:    pop af
        or a
        ret

; Hacia donde quieres cambiar de carril (255 nada): la tecla pulsada
; hace poco, si es de lado respecto a la marcha. Se gasta al usarla.
pwant:  ld a,(wish)
        cp 255
        ret z
        xor (ix+3)
        and 1
        jr z,pw0
        ld a,(wish)
        ld b,a
        ld a,255
        ld (wish),a
        ld a,b
        ret
pw0:    ld a,255
        ret

; Cada fotograma: recuerda unos instantes la tecla de lado pulsada
updwish: ld a,(CARS+3)
        and 1
        ld a,(keys)
        jr nz,uw1
        bit 2,a                 ; vas en horizontal: arriba o abajo
        ld b,3
        jr nz,uw3
        bit 3,a
        ld b,1
        jr nz,uw3
        jr uw2
uw1:    bit 0,a                 ; en vertical: izquierda o derecha
        ld b,2
        jr nz,uw3
        bit 1,a
        ld b,0
        jr nz,uw3
uw2:    ld hl,wisht
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ret nz
        ld a,255
        ld (wish),a
        ret
uw3:    ld a,b
        ld (wish),a
        ld a,12
        ld (wisht),a
        ret

; El rival en la zona de los huecos: con una probabilidad que sube con
; la ronda cambia hacia tu carril (mira a que profundidad le llevaria
; cada lado); a veces cambia al azar
ewant:  call rnd
        ld b,a
        ld a,(chase)
        cp b
        jr c,ew3
        ld a,(crow)
        ld b,a
        ld a,(ccol)
        ld c,a
        call depth
        ld (cdep),a
        ld hl,pdepth
        cp (hl)
        jr z,ew3
        ld a,(ix+3)
        inc a
        and 3
        call ewtry
        ret c
        ld a,(ix+3)
        dec a
        and 3
        call ewtry
        ret c
ew3:    call rnd
        and 15
        jr nz,ew4
        call rnd
        and 2
        ld b,a
        ld a,(ix+3)
        inc a
        add a,b
        and 3
        ret
ew4:    ld a,255
        ret

; Acarreo si cambiar de carril hacia A acerca al rival a tu profundidad
ewtry:  call canshift
        ret nc
        push af
        call nbpos2
        call depth
        ld e,a
        ld a,(pdepth)
        ld hl,cdep
        cp (hl)
        ld a,e
        jr c,et1
        cp (hl)                 ; estas mas dentro
        jr z,et0
        jr c,et0
        jr et2
et1:    cp (hl)                 ; estas mas fuera
        jr nc,et0
et2:    pop af
        scf
        ret
et0:    pop af
        or a
        ret

; Tu coche se come el punto de B, C
eatdot: call scraddr
        inc h
        inc h
        inc h
        ld (hl),0
        inc h
        ld (hl),0
        ld hl,(dotsleft)
        dec hl
        ld (dotsleft),hl
        ld bc,3*256+50
        call tone
        ld a,(dotval)
        jp addscore

; Tu coche se come el punto gordo de B, C
eatbig: call scraddr
        ld e,7
eb1:    ld (hl),0
        inc h
        dec e
        jr nz,eb1
        ld bc,20*256+25
        call tone
        ld bc,20*256+18
        call tone
        ld a,(bigval)
        jp addscore

; ---------------------------------------------------------------------
;  Premios: dos veces por ronda sale uno en un carril (llave inglesa,
;  lata de gasolina, llave o bandera a cuadros) y se queda hasta que te
;  lo comes. En el mapa son 6-9 (6 + el numero del premio).
; ---------------------------------------------------------------------
itemupd: ld hl,(rtime)          ; tiempo de ronda
        inc hl
        ld (rtime),hl
        ld a,(itemk)            ; ya han salido los dos?
        cp 2
        jr nc,iu5
        ld de,IT1
        or a
        jr z,iu1
        ld de,IT2
iu1:    or a
        sbc hl,de
        call nc,placeitem
iu5:    ld a,(txton)            ; quita los puntos del premio comido
        or a
        ret z
        ld hl,txtt
        dec (hl)
        ret nz
        jp untext

; Busca al azar una celda de carril lejos de tu coche y pone el premio
placeitem: ld a,40
        ld (tries),a
pi1:    call rnd                ; columna 1-30
        and 31
        jp z,pi2
        cp 31
        jp z,pi2
        ld c,a
        call rnd                ; fila 2-21
        and 31
        cp 2
        jp c,pi2
        cp 22
        jp nc,pi2
        ld b,a
        call mapaddr
        ld a,(hl)
        cp 4
        jr z,pi3
        cp 1
        jp nz,pi2
pi3:    ld a,(CARS+2)           ; lejos de tu coche
        call div8
        sub b
        call absa
        cp 6
        jr nc,pi4
        ld a,(CARS+1)
        call div8
        sub c
        call absa
        cp 6
        jp c,pi2
pi4:    ld a,(hl)
        cp 1
        jr nz,pi5
        push hl                 ; tapa un punto: ese ya no cuenta
        ld hl,(dotsleft)
        dec hl
        ld (dotsleft),hl
        pop hl
pi5:    push hl
        ld a,(round)            ; que premio: por ronda y por vez
        cp 4
        jr c,pi6
        ld a,4
pi6:    add a,a
        ld hl,itemk
        add a,(hl)
        inc (hl)
        ld hl,itemtab
        call tabidx
        pop hl
        add a,6
        ld (hl),a
        call drawcell
        ld bc,10*256+20
        jp tone
pi2:    ld hl,tries
        dec (hl)
        jp nz,pi1
        ret                     ; no hay sitio: lo intenta en el siguiente

; Tu coche se come el premio A (0-3) en B, C: sus puntos se ven un
; momento escritos encima
eatitem: push af
        call untext             ; si quedaban otros puntos, fuera
        ld a,b
        ld (txtr),a
        ld a,c                  ; 4 cifras: de la columna de antes a
        dec a                   ; dos despues
        cp 29
        jr c,ei0
        ld a,28
ei0:    ld (txtc),a
        pop af
        call iteminfo
        inc hl
        inc hl
        ld e,(hl)               ; puntos / 5
        inc hl
        ld d,(hl)
        inc hl
        ld (itemv),de
        ld e,(hl)               ; texto
        inc hl
        ld d,(hl)
        ex de,hl
        ld a,(txtr)
        ld b,a
        ld a,(txtc)
        ld c,a
        push bc
        call prints
        pop bc
        ld e,4
        ld a,$47
        call fillattr
        ld a,1
        ld (txton),a
        ld a,TXTDUR
        ld (txtt),a
        ld c,40
        ld b,5
ei1:    push bc
        ld b,12
        call tone
        pop bc
        ld a,c
        sub 6
        ld c,a
        djnz ei1
        ld de,(itemv)
        jp addde

; Borra los puntos escritos y rehace esas celdas segun el mapa
untext: ld a,(txton)
        or a
        ret z
        xor a
        ld (txton),a
        push bc
        ld a,(txtr)
        ld b,a
        ld a,(txtc)
        ld c,a
        ld e,4
ut1:    push de
        call drawcell
        pop de
        inc c
        dec e
        jr nz,ut1
        ld a,b                  ; si tapaba la isla, la ronda otra vez
        cp 9
        jr c,ut2
        cp 15
        call c,drawisle
ut2:    pop bc
        ret

; Cada fotograma: cuando toca, pide un punto gordo a los rivales y los
; hace ir mas deprisa
timers: call itemupd
        ld hl,(bigtim)
        dec hl
        ld (bigtim),hl
        ld a,h
        or l
        jr nz,tm1
        ld a,BIGN
        ld (bigreq),a
        call newbig
tm1:    ld hl,(spdtim)
        dec hl
        ld (spdtim),hl
        ld a,h
        or l
        ret nz
        ld hl,SPDT
        ld (spdtim),hl
        ld a,(espd)
        cp ESPMAX
        ret nc
        add a,2
        ld (espd),a
        ld hl,CARS+16+6
        ld de,16
        ld b,NCARS-1
tm2:    ld (hl),a
        add hl,de
        djnz tm2
        ret
; Tiempo hasta el proximo punto gordo: de 6 a 11 segundos
newbig: call rnd
        and 255
        ld l,a
        ld h,0
        ld de,300
        add hl,de
        ld (bigtim),hl
        ret

; Profundidad de tu coche (por su centro)
calcpd: ld a,(CARS+2)
        add a,4
        call div8
        ld b,a
        ld a,(CARS+1)
        add a,4
        call div8
        ld c,a
        call depth
        ld (pdepth),a
        ret

; Acarreo si un rival toca tu coche
collide: ld ix,CARS+16
        ld b,NCARS-1
cl1:    push bc
        call col1
        pop bc
        ret c
        ld de,16
        add ix,de
        djnz cl1
        or a
        ret
col1:   ld a,(ix+0)
        or a
        ret z
        ld a,(CARS+1)
        sub (ix+1)
        call absa
        cp 7
        ret nc
        ld a,(CARS+2)
        sub (ix+2)
        call absa
        cp 7
        ret

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   ld hl,0
        ld (score),hl
        ld hl,2000              ; vida extra a los 10000 puntos
        ld (nextx),hl
        ld a,3
        ld (lives),a
        xor a
        ld (round),a
gm1:    call setround
        call playround
        or a
        jr nz,gend
        call roundclr
        ld hl,round
        inc (hl)
        jr gm1
gend:   xor a
        out ($FE),a
ge1:    ld a,$7F                ; espera a que se suelte ESPACIO: si no,
        in a,($FE)              ; BASIC lo tomaria por BREAK
        rra
        jr nc,ge1
        ld bc,(score)
        ret

setround: call buildmap
        call drawmaze
        call drawhud
        ld a,(round)
        cp 7
        jr c,sr1
        ld a,7
sr1:    ld (rix),a
        ld e,a
        ld d,0
        ld hl,espdt
        add hl,de
        ld a,(hl)
        ld (espd),a
        ld hl,chaset
        add hl,de
        ld a,(hl)
        ld (chase),a
        ld a,(round)            ; un rival en la ronda 1, uno mas en cada
        inc a                   ; ronda, como mucho NCARS-1
        cp NCARS
        jr c,sr2
        ld a,NCARS-1
sr2:    ld (nenem),a
        ld a,(round)            ; el punto vale 5 por ronda y el gordo 25
        inc a
        cp 52
        jr c,sr3
        ld a,51
sr3:    ld (dotval),a
        ld b,a
        add a,a
        add a,a
        add a,b
        ld (bigval),a
        xor a
        ld (bigreq),a
        ld (bigcar),a
        call newbig
        ld hl,0                 ; premios: ninguno todavia
        ld (rtime),hl
        xor a
        ld (itemk),a
        ld (txton),a
        ld hl,ndrop             ; ningun rombo dejado aun
        ld b,5
sr4:    ld (hl),a
        inc hl
        djnz sr4
        ld hl,SPDT
        ld (spdtim),hl
        jp resetcars

resetcars: ld a,255
        ld (wish),a
        xor a
        ld (wisht),a
        ld hl,cartpl
        ld de,CARS
        ld bc,NCARS*16
        ldir
        ld a,(nenem)
        ld c,a
        ld ix,CARS+16
        ld b,NCARS-1
rs1:    ld a,(espd)
        ld (ix+6),a
        ld a,c
        or a
        jr nz,rs2
        ld (ix+0),0             ; los que sobran en esta ronda, fuera
        jr rs3
rs2:    dec c
rs3:    ld de,16
        add ix,de
        djnz rs1
        ret

; Coches en la salida y un momento para prepararse
ready:  call drawall
        ld hl,txtready
        call imsg
        ld b,60
        call waitn
        jp iclear

; Devuelve A = 0 si limpia el circuito, 1 si se acaban las vidas,
; 2 si se abandona
playround: call ready
pr1:    halt
        call eraseall
        call readkeys
        bit 6,a
        jr z,pr2
        ld a,2
        ret
pr2:    bit 7,a
        call nz,pause
        ld a,(keys)
        and 16
        ld a,8
        jr z,pr3
        ld a,16
pr3:    ld (CARS+6),a
        call updwish
        call timers
        ld ix,CARS
        call movecar
        call calcpd
        ld ix,CARS+16
        ld b,NCARS-1
pm1:    push bc
        call movecar
        ld de,16
        add ix,de
        pop bc
        djnz pm1
        call drawall
        call collide
        jr nc,pr4
        call crash
        or a
        ret nz
        jr pr1
pr4:    ld hl,(dotsleft)
        ld a,h
        or l
        jr nz,pr1
        ret

pause:  call drawall
        ld hl,txtpause
        call imsg
pz1:    call readkeys
        bit 7,a
        jr nz,pz1
pz2:    call readkeys
        bit 7,a
        jr z,pz2
pz3:    call readkeys
        bit 7,a
        jr nz,pz3
        call iclear
        jp eraseall

; Choque: explosion, una vida menos y otra vez a la salida
crash:  ld ix,CARS
        ld b,24
cr1:    push bc
        ld hl,gexpl
        ld (sptr),hl
        call csp
        pop bc
        push bc
        ld a,b
        and 1
        ld a,$42
        jr z,cr2
        ld a,$46
cr2:    call carattr
        pop bc
        push bc
        ld a,b
        and 7
        out ($FE),a
        ld b,60
        call noise
        halt
        halt
        pop bc
        djnz cr1
        xor a
        out ($FE),a
        call eraseall
        ld ix,CARS
        ld a,ROADAT
        call carattr
        ld hl,lives
        dec (hl)
        call drawlives
        ld a,(lives)
        or a
        ld a,1
        ret z
        call resetcars
        call ready
        xor a
        ret

; Circuito limpio: los muros parpadean y la bonificacion
roundclr: call eraseall
        ld b,8
rc1:    push bc
        ld a,b
        and 1
        ld a,WALLAT
        ld e,$47
        jr z,rc2
        ld a,$47
        ld e,WALLAT
rc2:    call swapat
        ld bc,30*256+40
        call tone
        ld b,6
        call waitn
        pop bc
        djnz rc1
        ld hl,txtbonus
        call imsg
        ld a,(round)
        inc a
        cp 26
        jr c,rc3
        ld a,25
rc3:    ld b,a
rc4:    push bc
        ld a,20
        call addscore
        ld bc,8*256+30
        call tone
        ld b,2
        call waitn
        pop bc
        djnz rc4
        ld b,50
        jp waitn

; Cambia en el circuito los atributos A por E
swapat: ld hl,$5820
        ld bc,704
sw1:    cp (hl)
        jr nz,sw2
        ld (hl),e
sw2:    inc hl
        dec bc
        push af
        ld a,b
        or c
        jr z,sw3
        pop af
        jr sw1
sw3:    pop af
        ret

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
; Circuito: tipo (0 borde, 1 lleno), fila1, col1, fila2, col2, valor
mapdat: db 0,1,0,22,31,3        ; muros: el de fuera
        db 0,3,6,20,25,3        ; entre los carriles
        db 0,5,8,18,23,3
        db 0,7,10,16,21,3
        db 0,9,12,14,19,3       ; la isla
        db 1,3,2,20,2,3         ; dentro de cada pasillo lateral (deja
        db 1,3,29,20,29,3       ; arriba y abajo la horquilla)
        db 1,1,4,22,4,3         ; entre el pasillo lateral y el circuito
        db 1,1,27,22,27,3
        db 0,2,5,21,26,1        ; carriles con puntos
        db 0,4,7,19,24,1
        db 0,6,9,17,22,1
        db 0,8,11,15,20,1
        db 0,2,1,21,3,1         ; pasillos laterales: dos carriles unidos
        db 0,2,28,21,30,1       ; arriba y abajo por una horquilla
        db 1,10,1,13,11,2       ; zonas de los huecos: sin puntos y sin
        db 1,10,20,13,30,2      ; muros; solo ahi se cambia de carril
        db 1,2,14,8,17,2
        db 1,15,14,21,17,2
        db 255

; Profundidad por columna y por fila (la de una celda es la menor): 0 el
; carril de fuera del pasillo lateral, 1 el de dentro, 2 el de fuera del
; circuito ... 5 el de dentro
hring:  db 0,0,0,1,1,2,2,3,3,4,4,5,6,6,6,6,6,6,6,6,5,4,4,3,3,2,2,1,1,0,0,0
vring:  db 2,2,2,2,3,3,4,4,5,6,6,6,6,6,6,5,4,4,3,3,2,2,2,2

; Potencias de 10 para pnum6 (3 bytes cada una)
p10t:   db $A0,$86,$01,$10,$27,0,$E8,$03,0,$64,0,0,$0A,0,0,$01,0,0

dxt:    db 1,0,255,0
dyt:    db 0,1,0,255
bitt:   db 1,2,4,8

; Por ronda: velocidad de los rivales (8 = un pixel por fotograma; 12
; alterna 1 y 2) y ganas de perseguirte (de 256)
espdt:  db 8,8,8,8,8,12,12,16
chaset: db 96,128,160,176,192,208,224,240

; Coches en la salida (ver la descripcion de IX): el tuyo abajo; los
; rivales, en el orden en que van saliendo por rondas, arriba, abajo, a
; la izquierda, a la derecha y en el carril de dentro
cartpl: db 1,96,168,0,0,0,8,0,0,PLAT,0,0,0,0,0,0
        db 1,72,16,0,0,0,8,0,1,EN1AT,0,0,0,0,1,0
        db 1,56,48,3,0,0,8,0,1,EN2AT,0,0,0,0,1,0
        db 1,72,112,3,0,0,8,0,1,EN3AT,0,0,0,0,1,0
        db 1,192,48,1,0,0,8,0,1,EN1AT,0,0,0,0,1,0
        db 1,104,64,0,0,0,8,0,1,EN2AT,0,0,0,0,1,0

; Dibujos mirando a la derecha
gcar:   db $00,$66,$FE,$DB,$DB,$FE,$66,$00
gtruck: db $66,$FF,$8D,$8F,$8F,$8D,$FF,$66
gexpl:  db $89,$4A,$2C,$D3,$CB,$34,$52,$91
gdot:   db 0,0,0,$18,$18,0,0,0
gbig:   db $10,$28,$44,$82,$44,$28,$10,0   ; rombo hueco
gempty: db 0,0,0,0,0,0,0,0
gwrench: db $44,$44,$7C,$38,$10,$10,$38,$38     ; llave inglesa
gfuel:  db $0E,$7E,$42,$66,$5A,$66,$42,$7E      ; lata de gasolina
gkey:   db $38,$44,$44,$38,$10,$1C,$10,$1C      ; llave
gflag:  db $D5,$AA,$D5,$AA,$80,$80,$80,$80      ; bandera a cuadros

; Premio que sale cada vez (2 por ronda) en las rondas 1, 2, 3, 4 y 5+:
; 0 llave inglesa, 1 lata de gasolina, 2 llave, 3 bandera
itemtab: db 0,0,0,1,1,2,2,2,3,3
; Por premio: dibujo, puntos / 5, texto que se ve al comerlo, color,
; (libre)
itemi:  dw gwrench,200,txti1
        db $47,0
        dw gfuel,400,txti2
        db $44,0
        dw gkey,600,txti3
        db $46,0
        dw gflag,1000,txti4
        db $47,0
txti1:  db "1000",0
txti2:  db "2000",0
txti3:  db "3000",0
txti4:  db "5000",0

txtpts:   db "PUNTOS",0
txtrec:   db "RECORD",0
txtronda: db "RONDA",0
txtready: db "LISTO!",0
txtpause: db "PAUSA ",0
txtbonus: db "BONUS ",0
txtblank: db "      ",0

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
vars:
rseed:  dw 1
score:  dw 0
nextx:  dw 0
lives:  db 0
round:  db 0
rix:    db 0
nenem:  db 0
espd:   db 0
chase:  db 0
keys:   db 0
dotsleft: dw 0
pdepth: db 0
cdep:   db 0
crow:   db 0
ccol:   db 0
ccell:  db 0
wish:   db 255
wisht:  db 0
scol:   db 0
spy:    db 0
sptr:   dw 0
cattr:  db 0
ar0:    db 0
ar1:    db 0
ac0:    db 0
ac1:    db 0
bkind:  db 0
br1:    db 0
bc1:    db 0
br2:    db 0
bc2:    db 0
bval:   db 0
gbuf:   ds 8
n24:    dw 0
n24h:   db 0
pw:     db 0
digit:  db 0
ndig:   db 0
dotval: db 0
bigval: db 0
bigreq: db 0
bigcar: db 0
bigtim: dw 0
spdtim: dw 0
rtime:  dw 0
txton:  db 0
txtt:   db 0
txtr:   db 0
txtc:   db 0
dropp:  dw 0
ndrop:  ds 5
itemk:  db 0
itemv:  dw 0
tries:  db 0
codeend:

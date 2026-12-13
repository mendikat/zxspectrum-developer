; =====================================================================
;  HUERTIX - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde HUERTIX.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 49152 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    49152  prepara los dibujos y el generador de numeros al azar
;    49155  juega una partida completa; devuelve en BC los puntos / 10
;    49158  dibuja las figuras de la presentacion (lista segun 49161)
;    49161  0 figuras de las instrucciones, 1 las del titulo
;    49162  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;
;  Un huerto cercado con cuatro bancales de verduras separados por
;  pasillos. El ladronzuelo entra por la puerta de arriba a la derecha y
;  tiene que coger todas las verduras. El anda por cualquier sitio y al
;  pisar una verdura la coge; el hortelano solo puede ir por donde no
;  hay verduras, asi que cada una que falta le abre camino. Le ayudan
;  uno o dos perros: corren mas que el, pero tampoco pisan las verduras,
;  no se ponen los dos en el mismo sitio y a ratos se paran a olfatear.
;  Niveles (tabla levels): 1 el hortelano; 2 el hortelano tira piedras;
;  3 sin piedras, con un perro; 4 con piedras y un perro; 5 y los demas,
;  con piedras y dos perros.
;  En el pasillo de arriba hay un espantapajaros que tambien les corta
;  el paso: si el ladronzuelo lo rompe gana 500 puntos.
;  La puerta se abre de vez en cuando unos segundos. Si el ladronzuelo
;  sale por ella se cierra detras de el: esta a salvo y el hortelano se
;  vuelve a su casa. Esconderse da 1000 puntos, una vez cada vez que se
;  abre. Al rato se abre otra vez y, cuando entra, la
;  persecucion sigue.
;
;  Al coger la ultima verdura se abre la puerta, los que persiguen se
;  vuelven y el ladronzuelo sale solo: 1000 puntos mas el bonus del
;  nivel, y baila en el refugio al son de la musica.
;
;  Cuando el hortelano tira piedras, si tiene al ladronzuelo a la vista
;  en linea recta, se para un momento y lanza. La piedra va
;  recta y muy deprisa, pero las verduras la paran.
;
;  COMO SE MUEVEN
;  El huerto es una rejilla de casillas de 16 x 16 pixeles: 15 columnas
;  y las filas 1 a 9; en la fila 0 solo hay dos casillas, la puerta de la
;  casa y el refugio, a 24 pixeles de la fila 1 (por la valla). Numero de
;  casilla = fila * 16 + columna; la columna 15 es siempre valla.
;  Cada uno va de casilla en casilla. Los que persiguen siguen un mapa de
;  distancias hasta el ladronzuelo (o hasta su casa, si se ha escondido)
;  que se rehace sin parar, un poco en cada fotograma. El ultimo perro
;  en llegar no le sigue: con otro mapa va a esperarle a la casilla libre
;  que tiene por delante (al otro lado del bancal, por ejemplo), y solo
;  le persigue cuando esta cerca.
;
;  COMO SE DIBUJA
;  En $E000 hay una copia de la pantalla sin los personajes (el fondo) y
;  en $A000 otra con ellos. En cada fotograma se borran de la segunda
;  trayendo su hueco del fondo, se dibujan con mascara en su sitio nuevo
;  y, tras la interrupcion, se pasan a la pantalla solo los rectangulos
;  que han cambiado: no parpadean ni se mezclan con el fondo.
;
;  Pantalla en celdas: filas 0-3 la casa, el marcador y el refugio;
;  fila 4 la valla con la puerta; filas 5-22 el huerto; fila 23 valla.
; =====================================================================

SHD     EQU $A0         ; de la pantalla al fondo: sumar a la parte alta
WRK     EQU $60         ; y a la copia con los personajes
SPR     EQU $D800       ; dibujos: 8 por personaje x 16 lineas x 4 bytes
                        ; (2 de dibujo y 2 de mascara)
MAPH    EQU $FB         ; mapa de casillas (256 bytes):
                        ; 0 hierba, 1 valla, 2 puerta de la casa,
                        ; 3 refugio, 4-8 verduras, 9 espantapajaros
DISH    EQU $FC         ; mapa de distancias al ladronzuelo: el acabado y
                        ; el que se rehace ($FC00 y $FD00)
AMBH    EQU $BC         ; y otros dos hasta la emboscada ($BC00 y $BD00)
QUEH    EQU $FE         ; cola para calcularlos

HOME    EQU 2           ; casilla de la puerta de la casa
REFUGE  EQU 13          ; casilla del refugio
SCARE   EQU 23          ; casilla del espantapajaros

GRASS   EQU $20         ; tinta negra sobre verde
WOOD    EQU $06
DOORAT  EQU $46
HUDAT   EQU $47
NUMAT   EQU $46
THIAT   EQU $20         ; ladronzuelo, negro
GARAT   EQU $21         ; hortelano, azul
HOMEAT  EQU $45         ; y en la puerta de su casa
DOG1AT  EQU $22         ; perros, rojo y magenta
DOG2AT  EQU $23

THISPD  EQU 20          ; velocidades en 1/16 de pixel por fotograma
EXITSPD EQU 32          ; al salir del huerto, terminado el nivel
THISLOW EQU 12          ; al arrancar una verdura
SLOWT   EQU 8           ; fotogramas que tarda en arrancarla
GARSPD  EQU 14          ; hortelano en el nivel 1
GARMAX  EQU 19
DOGSPD  EQU 15          ; perros: 1 mas por nivel, hasta DOGMAX
DOGMAX  EQU 21
AHEAD   EQU 7           ; casillas que mira por delante la emboscada
NEAR    EQU 5           ; mas cerca que esto, ya no espera: persigue
SNIFFT  EQU 45          ; fotogramas que se paran a olfatear (1 de cada
                        ; 32 casillas, y solo en los niveles 3 y 4)
WINDT   EQU 14          ; fotogramas que se para antes de tirar la piedra
STONEV  EQU 4           ; pixeles por fotograma de la piedra
HIDEPT  EQU 100         ; puntos / 10 por esconderse
POPHID  EQU 75          ; fotogramas que se ve el 1000
POPT    EQU 60          ; fotogramas que se ve el 500
CLOSET  EQU 800         ; la puerta esta cerrada de 16 a 21 segundos,
OPENT   EQU 175         ; abierta 3 y medio
HIDET   EQU 300         ; y 6 con el ladronzuelo escondido
NVEG    EQU 72
XLIFE   EQU 2000        ; vida extra a los 20000 puntos

; Personaje (IX)
PX      EQU 0           ; pixeles
PY      EQU 1
TILE    EQU 2           ; casilla en la que esta
NEXT    EQU 3           ; casilla a la que va
FROM    EQU 4           ; casilla de la que viene
DIR     EQU 5           ; 0 derecha, 1 abajo, 2 izquierda, 3 arriba
REMA    EQU 6           ; pixeles que le quedan para llegar (0 parado)
TOT     EQU 7           ; pixeles del paso entero (16 o 24)
SPD     EQU 8
ACC     EQU 9
KIND    EQU 10          ; 0 ladronzuelo, 1 hortelano, 2 perro
TINT    EQU 11
OX      EQU 12          ; donde esta dibujado
OY      EQU 13
DRAWN   EQU 14
MATE    EQU 15          ; perros: bit 0, 0 el primero y 1 el segundo; lo
                        ; demas, fotogramas que sigue olfateando
ASIZE   EQU 16
MAXACT  EQU 4
DOG1    EQU actors+ASIZE+ASIZE
DOG2    EQU DOG1+ASIZE

        ORG 49152
        jp setup
        jp game
        jp figures
figsel: db 0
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
        ld hl,rawthi
        ld ix,SPR
        call mkchar
        ld hl,rawgar
        call mkchar
        ld hl,rawdog
        ; sigue en mkchar

; HL = 4 dibujos de 32 bytes (derecha 1 y 2, de frente, de espaldas),
; IX = destino: los 8 (2 por sentido), con los que faltan en espejo
mkchar: ld (rawp),hl
        ld hl,frames
        ld b,8
mc1:    push bc
        ld a,(hl)
        inc hl
        push hl
        ld c,a
        and 3
        rrca                    ; x 32
        rrca
        rrca
        ld e,a
        ld d,0
        ld hl,(rawp)
        add hl,de
        push ix
        ld b,16
mc2:    ld d,(hl)
        inc hl
        ld e,(hl)
        inc hl
        bit 7,c
        jr z,mc3
        ld a,d                  ; espejo
        call rev
        ld d,e
        ld e,a
        ld a,d
        call rev
        ld d,a
mc3:    ld (ix+0),d
        ld (ix+1),e
        call ix4
        djnz mc2
        pop ix
        call mkmask
        pop hl
        pop bc
        djnz mc1
        ret
frames: db 0,1,2,$82,$80,$81,3,$83

ix4:    inc ix
        inc ix
        inc ix
        inc ix
        ret

; A = A con los bits al reves
rev:    push bc
        ld b,8
rv1:    rrca
        rl c
        djnz rv1
        ld a,c
        pop bc
        ret

; Mascara del dibujo IX: el dibujo engordado un pixel; avanza IX
mkmask: ld b,16
mm1:    ld h,(ix+0)
        ld l,(ix+1)
        ld a,b
        cp 16
        jr z,mm2
        ld a,(ix-4)
        or h
        ld h,a
        ld a,(ix-3)
        or l
        ld l,a
mm2:    ld a,b
        dec a
        jr z,mm3
        ld a,(ix+4)
        or h
        ld h,a
        ld a,(ix+5)
        or l
        ld l,a
mm3:    ld d,h
        ld e,l
        srl d
        rr e
        ld a,d
        or h
        ld d,a
        ld a,e
        or l
        ld e,a
        add hl,hl
        ld a,d
        or h
        ld (ix+2),a
        ld a,e
        or l
        ld (ix+3),a
        call ix4
        djnz mm1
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

absa:   or a
        ret p
        neg
        ret

waitn:  halt
        djnz waitn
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

; HL = una linea de pixeles mas abajo
down:   inc h
        ld a,h
        and 7
        ret nz
down8:  ld a,l
        add a,32
        ld l,a
        ret c
        ld a,h
        sub 8
        ld h,a
        ret

; A = caracter en B, C (fila, columna) de la pantalla; avanza C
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

; HL = numero: 5 cifras y un cero en B, C
pnum0:  ld de,10000
        call pdig
        ld de,1000
        call pdig
        ld de,100
        call pdig
        ld de,10
        call pdig
        ld a,l
        add a,'0'
        call printat
        ld a,'0'
        jp printat
pdig:   ld a,'0'-1
pd1:    inc a
        or a
        sbc hl,de
        jr nc,pd1
        add hl,de
        jp printat

; B = fila, C = columna, E = celdas, A = atributo, en la pantalla
fillattr: push af
        call attraddr
        pop af
fa1:    ld (hl),a
        inc hl
        dec e
        jr nz,fa1
        ret

; ---------------------------------------------------------------------
;  Dibujos de celda y de casilla. Van a la pantalla o a su copia segun
;  la variable base (0 o SHD)
; ---------------------------------------------------------------------
; HL = 8 bytes: una celda en B, C con el atributo A (conserva BC, DE, HL)
putglyph: push bc
        push de
        push hl
        push af
        ex de,hl
        call scraddr
        ld a,(base)
        add a,h
        ld h,a
        push bc
        ld b,8
pg1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pg1
        pop bc
        call attraddr
        ld a,(base)
        add a,h
        ld h,a
        pop af
        ld (hl),a
        pop hl
        pop de
        pop bc
        ret

; E celdas iguales seguidas hacia la derecha o hacia abajo
hrow:   push af
        call putglyph
        inc c
        pop af
        dec e
        jr nz,hrow
        ret
vcol:   push af
        call putglyph
        inc b
        pop af
        dec e
        jr nz,vcol
        ret

; HL = 32 bytes (16 x 16) en las celdas B, C con los atributos D (las de
; arriba) y E (las de abajo)
put16:  push de
        ex de,hl
        push bc
        call scraddr
        ld a,(base)
        add a,h
        ld h,a
        ld b,16
p16a:   ld a,(de)
        ld (hl),a
        inc de
        inc l
        ld a,(de)
        ld (hl),a
        inc de
        dec l
        call down
        djnz p16a
        pop bc
        call attraddr
        ld a,(base)
        add a,h
        ld h,a
        pop de
        ld (hl),d
        inc hl
        ld (hl),d
        ld bc,31
        add hl,bc
        ld (hl),e
        inc hl
        ld (hl),e
        ret

; A = 0-7 ladronzuelo, 8-15 hortelano, 16-23 perro (sentido * 2 + paso),
; en B, C con el atributo D
putspr: push bc
        push de
        rrca                    ; x 64
        rrca
        ld l,a
        and $3F
        add a,SPR/256
        ld h,a
        ld a,l
        and $C0
        ld l,a
        ld de,sbuf              ; quita la mascara
        ld b,16
ps1:    ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(hl)
        ld (de),a
        inc hl
        inc hl
        inc hl
        inc de
        djnz ps1
        pop de
        pop bc
        ld e,d
        ld hl,sbuf
        jr put16

; A = verdura (0-4) o espantapajaros (5) en B, C
putveg: push bc
        add a,a
        ld c,a
        add a,a
        add a,a
        add a,a
        add a,a                 ; x 32
        ld l,a
        ld h,0
        ld b,h
        ld de,gveg
        add hl,de
        push hl
        ld hl,vegat
        add hl,bc
        ld d,(hl)
        inc hl
        ld e,(hl)
        pop hl
        pop bc
        jr put16

; A = casilla -> B, C (fila y columna de su primera celda)
tilecell: ld b,a
        and 15
        add a,a
        inc a
        ld c,a
        ld a,b
        rrca
        rrca
        rrca
        and $1E                 ; 2 x fila
        add a,3
        cp 3
        jr nz,tc1
        dec a
tc1:    ld b,a
        ret

; Dibuja la casilla L del mapa en la copia de la pantalla
drawtile: ld a,l
        call tilecell
        ld h,MAPH
        ld a,(hl)
        sub 4
        jp nc,putveg
        ld hl,ggrass
        ld de,GRASS*257
        jp put16

; ---------------------------------------------------------------------
;  Teclado: bits 0-3 derecha (P 8), abajo (A 6), izquierda (O 5) y
;  arriba (Q 7), como los sentidos; 6 BREAK (CAPS+ESPACIO), 7 ENTER
; ---------------------------------------------------------------------
readkeys: ld c,0
        ld a,$DF
        in a,($FE)
        rra
        jr c,rk1
        set 0,c
rk1:    rra
        jr c,rk2
        set 2,c
rk2:    ld a,$FB
        in a,($FE)
        rra
        jr c,rk3
        set 3,c
rk3:    ld a,$FD
        in a,($FE)
        rra
        jr c,rk4
        set 1,c
rk4:    ld a,$F7
        in a,($FE)
        bit 4,a
        jr nz,rk5
        set 2,c
rk5:    ld a,$EF
        in a,($FE)
        rra
        rra
        rra
        jr c,rk6
        set 0,c
rk6:    rra
        jr c,rk7
        set 3,c
rk7:    rra
        jr c,rk8
        set 1,c
rk8:    ld a,$FE
        in a,($FE)
        rra
        jr c,rk9
        ld a,$7F
        in a,($FE)
        rra
        jr c,rk9
        set 6,c
rk9:    ld a,$BF
        in a,($FE)
        rra
        jr c,rk10
        set 7,c
rk10:   ld a,(keys)             ; una pulsacion nueva se recuerda unos
        cpl                     ; instantes, hasta llegar a la casilla
        and c
        and 15
        jr z,rk11
        ld (kbuf),a
        ld a,10
        ld (kbuft),a
rk11:   ld hl,kbuft
        ld a,(hl)
        or a
        jr z,rk12
        dec (hl)
rk12:   ld a,c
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

; Efecto de varios fotogramas: H = cuantos, L = tono, A = cambio
setsnd: ld (sndd),a
        ld (sndc),hl
        ret
sound:  ld hl,sndt
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ld hl,sndc
        ld c,(hl)
        ld a,(sndd)
        add a,c
        ld (hl),a
        ld b,3
        jr tone

; HL = melodia: pares (ciclos, semiperiodo), 0 al final
tune:   ld b,(hl)
        inc hl
        ld a,b
        or a
        ret z
        ld c,(hl)
        inc hl
        push hl
        call tone
        ld b,2
        call waitn
        pop hl
        jr tune

; ---------------------------------------------------------------------
;  Marcador
; ---------------------------------------------------------------------
drawscore: ld hl,(score)
        ld bc,18
        jp pnum0
drawhi: ld hl,(hiscore)
        ld bc,256+18
        jp pnum0

; DE = puntos / 10
addscore: ld hl,(score)
        add hl,de
        jr nc,as0
        ld hl,$FFFF             ; el marcador se para en 655350
as0:    ld (score),hl
        call drawscore
        ld hl,(score)
        ld de,(nextx)
        ld a,d
        inc a
        jr z,as1
        or a
        sbc hl,de
        jr c,as1
        ld hl,$FFFF             ; solo hay una vida extra
        ld (nextx),hl
        ld hl,lives
        inc (hl)
        call drawlives
        ld hl,tunlife
        call tune
as1:    ld hl,(hiscore)
        ld de,(score)
        or a
        sbc hl,de
        ret nc
        ld (hiscore),de
        ld a,1                  ; se escribe en el fotograma siguiente
        ld (newhi),a
        ret

; Escribe el record si ha cambiado
flushhi: ld hl,newhi
        ld a,(hl)
        or a
        ret z
        ld (hl),0
        jp drawhi

; Las vidas que quedan aparte de la que se esta jugando
drawlives: xor a
        ld (base),a
        ld bc,2*256+11
        ld e,5
dl1:    push bc
        push de
        ld a,(lives)
        dec a
        ld l,a
        ld a,5
        sub e                   ; 0-4
        cp l
        jr nc,dl2
        ld a,2
        ld d,HUDAT
        call putspr
        jr dl3
dl2:    ld hl,gempty
        ld de,HUDAT*257
        call put16
dl3:    pop de
        pop bc
        inc c
        inc c
        dec e
        jr nz,dl1
        ret

drawhud: ld bc,11
        ld hl,txtpts
        call prints
        ld bc,256+11
        ld hl,txtrec
        call prints
        ld bc,25
        ld hl,txtniv
        call prints
        ld a,(round)
        inc a
        cp 100
        jr c,dh1
        ld a,99
dh1:    ld h,'0'-1
dh2:    inc h
        sub 10
        jr nc,dh2
        add a,10+'0'
        ld l,a
        ld a,h
        cp '0'                  ; sin cero delante
        jr nz,dh3
        ld a,' '
dh3:    call printat
        ld a,l
        call printat
        ld bc,18
        ld e,6
        ld a,NUMAT
        call fillattr
        ld bc,256+18
        ld e,6
        ld a,NUMAT
        call fillattr
        call drawscore
        call drawhi
        jp drawlives

; ---------------------------------------------------------------------
;  El huerto
; ---------------------------------------------------------------------
; Mapa: pasillos en las filas 1, 5 y 9 y en las columnas 0, 7 y 14;
; entre ellos, cuatro bancales de 6 x 3, cada uno de una verdura y con
; una calabaza en un sitio al azar
mkmap:  ld hl,MAPH*256
mk1:    ld (hl),1
        inc l
        jr nz,mk1
        ld l,16
mk2:    ld a,l
        and 15
        cp 15
        jr z,mk3
        ld (hl),0
mk3:    inc l
        ld a,l
        cp 160
        jr nz,mk2
        ld l,SCARE
        ld (hl),9
        ld l,HOME
        ld (hl),2
        ld l,REFUGE
        ld (hl),3
        ld de,$2104             ; D = primera casilla, E = verdura
        call bed
        ld de,$2805
        call bed
        ld de,$6106
        call bed
        ld de,$6807
bed:    ld l,d
        ld b,3
bd1:    ld c,6
bd2:    ld (hl),e
        inc l
        dec c
        jr nz,bd2
        ld a,l
        add a,10
        ld l,a
        djnz bd1
bd3:    call rnd                ; la calabaza: columna 0-5, fila 0-2
        and 7
        cp 6
        jr nc,bd3
        ld c,a
bd4:    call rnd
        and $30
        cp $30
        jr z,bd4
        add a,c
        add a,d
        ld l,a
        ld (hl),8
        ret

; Dibuja el nivel en el fondo y lo pasa a la otra copia y a la pantalla
drawlevel: ld hl,$E000
        ld de,$E001
        ld bc,6143
        ld (hl),0
        ldir
        ld hl,$F800
        ld de,$F801
        ld bc,767
        ld (hl),HUDAT
        ldir
        ld a,SHD
        ld (base),a
        ld hl,gfence            ; la valla
        ld bc,4*256
        ld e,32
        ld a,WOOD
        call hrow
        ld bc,23*256
        ld e,32
        ld a,WOOD
        call hrow
        ld bc,5*256
        ld e,18
        ld a,WOOD
        call vcol
        ld bc,5*256+31
        ld e,18
        ld a,WOOD
        call vcol
        ld bc,256+26            ; y la del refugio
        ld e,4
        ld a,WOOD
        call hrow
        ld bc,2*256+26
        ld e,2
        ld a,WOOD
        call vcol
        ld bc,2*256+29
        ld e,2
        ld a,WOOD
        call vcol
        ld l,16                 ; las casillas
dv1:    push hl
        ld a,l
        and 15
        cp 15
        call nz,drawtile
        pop hl
        inc l
        ld a,l
        cp 160
        jr nz,dv1
        ld l,REFUGE
        call drawtile
        ld hl,gempty            ; el paso de la casa al huerto
        ld bc,4*256+5
        ld e,2
        ld a,GRASS
        call hrow
        ld hl,house             ; la casa: dibujo y atributo por celda
        ld bc,1
dv2:    ld e,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        ld l,e
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ghouse
        add hl,de
        call putglyph
        pop hl
        inc c
        ld a,c
        cp 11
        jr nz,dv2
        ld c,1
        inc b
        ld a,b
        cp 4
        jr nz,dv2
        ld hl,$E000
        ld de,$4000
        ld bc,6912
        ldir
        ld hl,$E000
        ld de,$A000
        ld bc,6912
        ldir
        ret

; Puerta abierta (A = 0) o cerrada, en las copias y en la pantalla
setdoor: ld (shut),a
        ld hl,gempty
        ld e,GRASS
        or a
        jr z,sd1
        ld hl,gdoor
        ld e,DOORAT
sd1:    ld a,SHD
        call sd2
        ld a,WRK
        call sd2
        xor a
sd2:    ld (base),a
        push de
        ld bc,4*256+27
        ld a,e
        ld e,2
        call hrow
        pop de
        ret

; ---------------------------------------------------------------------
;  Dibujo de los personajes
; ---------------------------------------------------------------------
; B = y, C = x en pixeles -> HL
pixaddr: ld a,b
        rrca
        rrca
        rrca
        and $18
        or $40
        ld h,a
        ld a,b
        and 7
        or h
        ld h,a
        ld a,b
        rlca
        rlca
        and $E0
        ld l,a
        ld a,c
        rrca
        rrca
        rrca
        and $1F
        or l
        ld l,a
        ret

; B = y, C = x -> HL = atributo de su celda
cellattr: ld a,b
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
        jp attraddr

; Copia un rectangulo con sus atributos de una a otra de las tres
; pantallas: B = y, C = x (pixeles), D = alto en pixeles, E = ancho en
; celdas (1-4); rsrc y rdst, lo que se suma a la parte alta (0, WRK, SHD)
copyrect: push bc
        push de
        push ix
        ld a,d
        ld ixh,a                ; IXH = lineas que faltan
        ld a,b
        and 7
        neg
        add a,8
        ld ixl,a                ; IXL = las de esta fila de celdas
        ld a,4                  ; salta los LDI que sobran
        sub e
        add a,a
        ld (cr1+1),a
        call pixaddr
        ld e,l
        ld a,(rdst)
        add a,h
        ld d,a
        ld a,(rsrc)
        add a,h
        ld h,a
cr0:    ld a,ixh
        sub ixl
        jr nc,crn
        ld a,ixh
        ld ixl,a
        xor a
crn:    ld ixh,a
        ld a,l
cr1:    jr cr2
cr2:    ldi
        ldi
        ldi
        ldi
        ld l,a
        ld e,a
        inc h
        inc d
        dec ixl
        jp nz,cr1
        ld a,ixh
        or a
        jr z,cr4
        ld ixl,8
        ld a,l
        add a,32
        ld l,a
        ld e,a
        jr c,cr0
        ld a,h
        sub 8
        ld h,a
        ld a,d
        sub 8
        ld d,a
        jr cr0
cr4:    pop ix
        pop de                  ; y los atributos
        pop bc
        ld a,b
        and 7
        add a,d
        add a,7
        rrca
        rrca
        rrca
        and 31                  ; filas de celdas
        push af
        push de
        call cellattr
        pop bc                  ; C = ancho
        ld a,(rdst)
        add a,h
        ld d,a
        ld e,l
        ld a,(rsrc)
        add a,h
        ld h,a
        pop af
        ld b,0
cr5:    push bc
        push hl
        push de
        ldir
        pop hl
        ld c,32
        add hl,bc
        ex de,hl
        pop hl
        add hl,bc
        pop bc
        dec a
        jr nz,cr5
        ret

; C = x, A = ultimo pixel -> E = ancho en celdas
cellsw: and $F8
        ld e,a
        ld a,c
        and $F8
        ld d,a
        ld a,e
        sub d
        rrca
        rrca
        rrca
        inc a
        ld e,a
        ret

; Borra el personaje IX de la copia
eraseact: ld a,(ix+DRAWN)
        or a
        ret z
        ld hl,SHD*256+WRK       ; rdst y rsrc
        ld (rdst),hl
        ld b,(ix+OY)
        ld c,(ix+OX)
        ld a,c
        add a,15
        call cellsw
        ld d,16
        jp copyrect

; Pasa a la pantalla el hueco donde estaba y donde esta IX
showact: ld hl,WRK*256
        ld (rdst),hl
        ld a,(ix+DRAWN)
        or a
        jr nz,sh1
        call samepos
        ld (ix+DRAWN),1
sh1:    ld a,(ix+OX)
        ld c,(ix+PX)
        cp c
        jr nc,sh2               ; C = la x menor, A = la mayor
        ld b,a
        ld a,c
        ld c,b
sh2:    add a,15
        call cellsw
        ld a,(ix+OY)
        ld b,(ix+PY)
        cp b
        jr nc,sh3
        ld d,a
        ld a,b
        ld b,d
sh3:    sub b
        add a,16
        ld d,a
        call copyrect
samepos: ld a,(ix+PX)
        ld (ix+OX),a
        ld a,(ix+PY)
        ld (ix+OY),a
        ret

; Copia la casilla que ha cambiado; HL = rdst y rsrc
copydirty: ld (rdst),hl
        ld a,(dirty)
        or a
        ret z
        call tilecell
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
        ld de,16*256+2
        jp copyrect

; Dibuja el personaje IX en la copia
drawact: ld c,(ix+PX)
        ld b,(ix+PY)
        call pixaddr
        ld a,h
        add a,WRK
        ld h,a
        ld a,b                  ; el paso cambia cada 4 pixeles
        xor c
        rrca
        rrca
        and 1
        ld e,a
        ld a,(ix+DIR)
        add a,a
        add a,e
        rrca                    ; x 64
        rrca
        ld e,a
        and 1
        add a,(ix+KIND)
        add a,(ix+KIND)
        add a,SPR/256
        ld d,a
        ld a,e
        and $C0
        ld e,a
        ld a,c
        and 7
        jr z,da8
        dec a                   ; hay que desplazarlo 8 - (x & 7) veces a
        add a,a                 ; la izquierda: salta las que sobran
        ld (da2+1),a
        ld (da4+1),a
        push hl
        exx                     ; HL' = pantalla, B' = lineas
        pop hl
        ld b,16
        exx
da1:    ld a,(de)               ; dibujo -> C y pila
        ld h,a
        inc de
        ld a,(de)
        ld l,a
        inc de
        xor a
da2:    jr da3
da3:    add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        ld c,a
        push hl
        ld a,(de)               ; mascara -> A, H, L
        ld h,a
        inc de
        ld a,(de)
        ld l,a
        inc de
        xor a
da4:    jr da5
da5:    add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        add hl,hl
        rla
        cpl
        exx
        and (hl)
        exx
        or c
        exx
        ld (hl),a
        inc l
        exx
        pop bc
        ld a,h
        cpl
        exx
        and (hl)
        exx
        or b
        exx
        ld (hl),a
        inc l
        exx
        ld a,l
        cpl
        exx
        and (hl)
        exx
        or c
        exx
        ld (hl),a
        dec l
        dec l
        inc h
        ld a,h
        and 7
        call z,down8
        dec b
        exx
        jp nz,da1
        jr dacol

da8:    ld a,16                 ; en el borde de una celda: sin desplazar
da9:    ex af,af'
        ld a,(de)
        ld c,a
        inc de
        ld a,(de)
        ld b,a
        inc de
        ld a,(de)
        cpl
        and (hl)
        or c
        ld (hl),a
        inc l
        inc de
        ld a,(de)
        cpl
        and (hl)
        or b
        ld (hl),a
        dec l
        inc de
        call down
        ex af,af'
        dec a
        jr nz,da9

dacol:  ld b,(ix+PY)            ; color de las celdas que pisa
        ld c,(ix+PX)
        ld de,$0202
        ld a,b
        and 7
        jr z,dc1
        inc d
dc1:    ld a,c
        and 7
        jr z,dc2
        inc e
dc2:    push de
        call cellattr
        ld a,h
        add a,WRK
        ld h,a
        pop de
        ld c,(ix+TINT)
        ld a,(ix+KIND)          ; el hortelano, en la puerta de su casa,
        dec a                   ; sobre negro
        jr nz,dc3
        ld a,(ix+PY)
        cp 32
        jr nc,dc3
        ld c,HOMEAT
dc3:    ld a,c
        ld b,e
dc4:    ld (hl),a
        inc hl
        djnz dc4
        ld a,32
        sub e
        add a,l
        ld l,a
        jr nc,dc5
        inc h
dc5:    dec d
        jr nz,dc3
        ret

; ---------------------------------------------------------------------
;  Movimiento
; ---------------------------------------------------------------------
; L = casilla, A = sentido -> L la vecina (conserva A)
neigh:  push de
        push hl
        ld e,a
        ld d,0
        ld hl,deltas
        add hl,de
        ld d,(hl)
        pop hl
        ld a,l
        add a,d
        ld l,a
        ld a,e
        pop de
        ret
deltas: db 1,16,255,240

; El personaje IX empieza un paso hacia A
startmove: ld (ix+DIR),a
        ld l,(ix+TILE)
        ld (ix+FROM),l
        call neigh
        ld (ix+NEXT),l
        ld a,16
        ld h,(ix+TILE)
        cp h
        jr z,sm0
        jr nc,sm1
sm0:    cp l
        jr z,sm2
        jr c,sm2
sm1:    ld a,24                 ; para cruzar la valla
sm2:    ld (ix+TOT),a
        ld (ix+REMA),a
        ret

; Da media vuelta a mitad de un paso
turnback: ld a,(ix+DIR)
        xor 2
        ld (ix+DIR),a
        ld a,(ix+NEXT)
        ld b,(ix+FROM)
        ld (ix+FROM),a
        ld (ix+NEXT),b
        ld a,(ix+TOT)
        sub (ix+REMA)
        ld (ix+REMA),a
        ret

; Avanza un pixel. Cuando le faltan 8 ya se cuenta en la otra casilla
onepix: ld a,(ix+DIR)
        ld b,1
        bit 1,a
        jr z,op1
        ld b,255
op1:    rra
        jr c,op2
        ld a,(ix+PX)
        add a,b
        ld (ix+PX),a
        jr op3
op2:    ld a,(ix+PY)
        add a,b
        ld (ix+PY),a
op3:    dec (ix+REMA)
        ld a,(ix+REMA)
        cp 9
        ret nc
        ld a,(ix+NEXT)
        ld (ix+TILE),a
        ret

; A = pixeles que avanza en este fotograma, segun su velocidad
howmany: ld a,(ix+ACC)
        add a,(ix+SPD)
        ld b,a
        and 15
        ld (ix+ACC),a
        ld a,b
        rrca
        rrca
        rrca
        rrca
        and 15
        ret

; ----- El ladronzuelo -----
thief:  ld ix,actors
        ld b,THISPD
        ld hl,slow
        ld a,(hl)
        or a
        jr z,th1
        dec (hl)
        ld b,THISLOW
th1:    ld (ix+SPD),b
        call howmany
th2:    or a
        ret z
        push af
        call thstep
        pop af
        dec a
        jr th2

thstep: ld a,(ix+REMA)
        or a
        jr z,ts2
        ld a,(ix+TOT)           ; cruzando la puerta no se da la vuelta
        cp 24                   ; (ni al entrar solo al principio)
        jr z,ts3
        ld a,(ix+DIR)           ; media vuelta: se pulsa el sentido
        xor 2                   ; contrario y no el que lleva
        call keybit
        jr z,ts3
        ld a,(ix+DIR)
        call keybit
        jr nz,ts3
        ld a,(ix+REMA)
        cp (ix+TOT)
        jr z,ts3
        call turnback
        jr ts3
ts2:    call thchoose
        ret nc
        call startmove
        xor a
        ld (kbuft),a
ts3:    call onepix
        ld l,(ix+TILE)          ; hay verdura?
        ld h,MAPH
        ld a,(hl)
        sub 4
        ret c
        ld (hl),0
        push af
        ld a,SHD
        ld (base),a
        ld a,l
        ld (dirty),a
        cp SCARE
        jr z,broken
        call drawtile
        ld a,SLOWT
        ld (slow),a
        ld hl,5*256+60
        ld a,247                ; cada vez mas agudo
        call setsnd
        ld hl,left
        dec (hl)
ts5:    pop af
        ld e,a
        ld d,0
        ld hl,vegpts
        add hl,de
        ld e,(hl)
        jp addscore

broken: call tilecell           ; espantapajaros roto: se ve el 500
        ld hl,g500
        ld de,GRASS*257
        call put16
        ld a,POPT
        ld (popn),a
        ld hl,12*256+110
        ld a,247
        call setsnd
        jr ts5

; Quita el 500 pasado un rato (si no hay otra casilla por copiar)
popup:  ld hl,popn
        ld a,(hl)
        or a
        ret z
        cp 1
        jr nz,po1
        ld a,(dirty)
        or a
        ret nz
        ld a,SHD
        ld (base),a
        ld a,SCARE
        ld (dirty),a
        push hl
        ld l,a
        call drawtile
        pop hl
po1:    dec (hl)
        ret

; Nivel terminado: anda solo, y deprisa, hasta el refugio
thexit: ld ix,actors
        ld (ix+SPD),EXITSPD
        call howmany
tx1:    or a
        ret z
        push af
        call txstep
        pop af
        dec a
        jr tx1
txstep: ld a,(ix+REMA)
        or a
        jr nz,tx4
        ld a,(ix+TILE)
        cp REFUGE
        ret z
        and 15                  ; a la columna de la puerta y arriba
        cp REFUGE
        ld a,3
        jr z,tx3
        dec a                   ; (2, izquierda)
        jr nc,tx3
        xor a                   ; (nunca empieza en la fila 1, la del
                                ; espantapajaros)
tx3:    call startmove
tx4:    jp onepix

; NZ si esta pulsada la tecla del sentido A
keybit: ld b,a
        inc b
        ld a,(keys)
kb1:    rrca
        djnz kb1
        and $80
        ret

; Elige el sentido en una casilla: primero los de lado respecto a la
; marcha, luego los demas. CY y A = sentido, o NC si no se mueve
thchoose: ld a,(kbuft)
        or a
        jr z,tq1
        ld a,(kbuf)
tq1:    ld c,a
        ld a,(keys)
        or c
        and 15
        ret z
        ld c,a
        ld b,$0A
        bit 0,(ix+DIR)
        jr z,tq2
        ld b,$05
tq2:    ld a,c
        and b
        push bc
        call tryset
        pop bc
        ret c
        ld a,b
        cpl
        and c
        ; sigue en tryset

; A = sentidos posibles (bits 0-3): CY y A = el primero por el que se puede
tryset: ld c,a
        ld b,0
ty1:    srl c
        jr nc,ty2
        ld a,b
        call thpass
        jr nc,ty2
        ld a,b
        ret                     ; con CY
ty2:    inc b
        ld a,b
        cp 4
        jr nz,ty1
        or a
        ret

; CY si el ladronzuelo puede ir hacia A
thpass: ld l,(ix+TILE)
        ld e,l
        call neigh
        ld h,MAPH
        ld a,(hl)
        dec a
        cp 2
        ccf
        ret nc                  ; valla o casa
        ld a,e                  ; por la puerta, solo si esta abierta
        cp 16
        jr c,tp1
        ld a,l
        cp 16
        ccf
        ret c
tp1:    ld a,(shut)
        cp 1
        ret

; ----- Los que persiguen -----
enemy:  ld a,(ix+KIND)          ; el hortelano se para para lanzar
        dec a
        jr nz,en8
        ld a,(swind)
        or a
        ret nz
en8:    ld a,(ix+MATE)          ; olfateando?
        sub 2
        jr c,en0
        ld (ix+MATE),a
        ret
en0:    call howmany
en1:    or a
        ret z
        push af
        call enstep
        pop af
        dec a
        jr en1
enstep: ld a,(ix+MATE)
        cp 2
        ret nc
        ld a,(ix+REMA)
        or a
        jr nz,en4
        ld a,(ix+KIND)
        cp 2
        jr nz,en6
        ld a,(round)
        cp 4
        jr nc,en6
        call rnd
        and 31
        jr nz,en6
        ld a,(ix+MATE)
        add a,SNIFFT*2
        ld (ix+MATE),a
        ret
en6:    ld a,(dcur)             ; a la vecina mas cercana al objetivo
        ld d,a
        ld e,(ix+TILE)
        ld a,(de)
        ld c,a
        cp NEAR
        jr c,en7
        call isamb              ; lejos: el ultimo perro va a la emboscada
        jr nz,en7
        ld a,(acur)
        ld h,a
        ld l,e
        ld a,(hl)
        cp 255
        jr z,en7
        ld c,a
        ld d,h
en7:    ld b,255
        xor a
en2:    ld l,(ix+TILE)
        call neigh
        ld e,a
        ld h,MAPH
        ld a,(hl)
        and $FD
        jr nz,en3
        ld a,(ix+KIND)
        cp 2
        call z,dogat
        jr z,en3
        ld h,d
        ld a,(hl)
        cp c
        jr nc,en3
        ld c,a
        ld b,e
en3:    ld a,e
        inc a
        cp 4
        jr nz,en2
        ld a,b
        inc a
        ret z                   ; ya esta alli
        dec a
        call startmove
en4:    jp onepix

; Z si IX es el ultimo perro
isamb:  ld a,(ix+KIND)
        cp 2
        ret nz
        ld a,(ix+MATE)
        and 1
        add a,3
        ld hl,nact
        cp (hl)
        ret

; Un perro quiere ir a L: Z si no puede (la casa, o esta el otro perro)
dogat:  ld a,l
        cp HOME
        ret z
        ld a,(nact)
        cp MAXACT
        ret nz
        push hl
        ld hl,(DOG1+TILE)       ; L = TILE, H = NEXT
        bit 0,(ix+MATE)
        jr nz,dg1
        ld hl,(DOG2+TILE)
dg1:    ex (sp),hl              ; pila = el otro, L = casilla
        ld a,l
        ex (sp),hl
        cp l
        jr z,dg2
        cp h
dg2:    pop hl
        ret

; Casilla de la emboscada: la ultima libre que tiene por delante el
; ladronzuelo, o la suya si no hay ninguna
ambush: ld a,(actors+TILE)
        ld l,a
        ld c,a
        ld h,MAPH
        ld b,AHEAD
am1:    ld a,(actors+DIR)
        call neigh
        ld a,(hl)
        or a
        jr nz,am2
        ld c,l
        jr am3
am2:    cp 4
        jr c,am4                ; valla, casa o refugio
am3:    djnz am1
am4:    ld a,c
        ret

; Mapas de distancias: un trozo en cada fotograma; al acabar uno se
; empieza el otro (el de la emboscada, solo si hay perros)
bfs:    ld a,(bfson)
        or a
        jr nz,bf1
        ld a,(nact)
        cp 3
        ld a,0
        jr c,bt0
        ld a,(btype)
        xor 1
bt0:    ld (btype),a
        or a
        ld a,(dcur)
        jr z,bt2
        ld a,(acur)
bt2:    xor 1                   ; mapa que se rehace: el que no se usa
        ld (dbld),a
        ld h,a
        ld l,0
        ld bc,40*256+255        ; las 160 casillas, de 4 en 4
bf0:    ld (hl),c
        inc l
        ld (hl),c
        inc l
        ld (hl),c
        inc l
        ld (hl),c
        inc l
        djnz bf0
        ld a,(exitf)            ; el nivel ha terminado o esta
        or a                    ; escondido: todos a casa
        ld a,HOME
        jr nz,bf00
        ld a,(actors+TILE)
        cp 16
        ld a,HOME
        jr c,bf00
        ld a,(btype)
        or a
        ld a,(actors+TILE)
        jr z,bf00
        push hl
        call ambush
        pop hl
bf00:   ld l,a
        ld (hl),0
        ld (QUEH*256),a
        ld hl,$0100
        ld (qhead),hl           ; qhead = 0, qtail = 1
        ld a,1
        ld (bfson),a
        ret
bf1:    ld b,14
        ld a,(sndt)             ; menos cuando hay sonido, que tarda
        or a
        jr nz,bt3
        ld a,(nact)             ; o cuando estan todos
        cp MAXACT
        jr nz,bf2
        ld b,9
        jr bf2
bt3:    ld b,3
bf2:    ld hl,(qhead)
        ld a,l
        cp h
        jr z,bf3
        inc a
        ld (qhead),a
        ld h,QUEH
        ld e,(hl)
        ld a,(dbld)
        ld d,a
        ld a,(de)
        inc a
        ld c,a
        ld a,e
        inc a
        call bfn
        ld a,e
        dec a
        call bfn
        ld a,e
        add a,16
        call bfn
        ld a,e
        sub 16
        call bfn
        djnz bf2
        ld a,(nact)             ; basta con que llegue a todos los que
        dec a                   ; persiguen
        ld b,a
        ld hl,actors+ASIZE+TILE
        ld a,(dbld)
        ld d,a
bf4:    ld e,(hl)               ; TILE y NEXT
        ld a,(de)
        inc a
        ret z
        inc hl
        ld e,(hl)
        ld a,(de)
        inc a
        ret z
        ld c,ASIZE-1
        push bc
        ld b,0
        add hl,bc
        pop bc
        djnz bf4
bf3:    ld a,(btype)
        or a
        ld a,(dbld)
        jr z,bf5
        ld (acur),a
        jr bf6
bf5:    ld (dcur),a
bf6:    xor a
        ld (bfson),a
        ret
bfn:    ld l,a
        ld h,MAPH
        ld a,(hl)
        and $FD                 ; solo por la hierba y la puerta de casa
        ret nz
        ld h,d
        ld a,(hl)
        inc a
        ret nz
        ld (hl),c
        ld a,l
        ld hl,(qhead)
        ld l,h
        ld h,QUEH
        ld (hl),a
        ld hl,qtail
        inc (hl)
        ret

; ---------------------------------------------------------------------
;  La puerta: 0 cerrada, 1 abierta, 2 cerrada con el ladronzuelo fuera,
;  3 abierta esperando a que entre
; ---------------------------------------------------------------------
door:   ld ix,actors
        ld hl,(doort)
        ld a,h
        or l
        jr z,do1
        dec hl
        ld (doort),hl
do1:    ld a,(doorst)
        or a
        jr z,do0
        dec a
        jr z,doopen
        dec a
        jr z,do2
        ld a,(ix+TILE)          ; 3: ha entrado ya?
        cp 16
        ret c
        ld a,(ix+REMA)
        or a
        ret nz
        ld hl,40
        ld a,1
        jr dostate
do0:    ld a,h
        or l
        ret nz
        inc a                   ; al abrirse se puede ganar el 1000
        ld (hidok),a
        ld hl,OPENT
        ld a,1
        jr doop
do2:    ld a,h
        or l
        ret nz
        ld a,3
doop:   call dostate
        ld hl,8*256+90
        ld a,250
        call setsnd
        xor a
        jp setdoor
doopen: ld a,(ix+REMA)
        or a
        jr z,do4
        ld a,(ix+FROM)          ; esta cruzando: no se cierra
        cp 16
        ret c
        ld a,(ix+NEXT)
        cp 16
        ret c
do5:    ld a,h
        or l
        ret nz
        call rnd
        ld l,a
        ld h,0
        ld de,CLOSET
        add hl,de
        xor a
        jr do6
do4:    ld a,(ix+TILE)
        cp 16
        jr nc,do5
        call award
        ld hl,HIDET             ; a salvo
        ld a,2
do6:    call dostate
        ld hl,6*256+60
        ld a,14
        call setsnd
        ld a,1
        jp setdoor
dostate: ld (doorst),a
        ld (doort),hl
        ret

; Escondido: 1000 puntos, que se ven un momento junto al refugio
award:  ld hl,hidok
        ld a,(hl)
        or a
        ret z
        ld (hl),0
        ld a,POPHID
        ld (hidt),a
        ld bc,3*256+22
        ld e,4
        ld a,NUMAT
        call fillattr
        ld hl,txt1000
        call hidtext
        ld de,HIDEPT
        jp addscore
; Lo borra pasado su tiempo
hidpop: ld hl,hidt
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ret nz
        ld hl,txtend
        call hidtext
        ld a,' '
        jp printat
hidtext: ld bc,3*256+22
        jp prints

; ---------------------------------------------------------------------
;  La piedra: se dibuja en un cuadro de 8 x 8 en el centro de la casilla
; ---------------------------------------------------------------------
stone:  ld a,(sta)
        or a
        jp nz,stfly
        ld a,(throws)           ; en este nivel hay piedras?
        or a
        ret z
        ld hl,swind
        ld a,(hl)
        or a
        jr nz,stwind
        ld hl,scool
        ld a,(hl)
        or a
        jr z,staim
        dec (hl)
        ret
staim:  ld a,(actors+ASIZE+REMA)
        or a
        ret nz
        ld a,(actors+TILE)      ; lo tiene a la vista?
        cp 16
        ret c
        ld e,a
        xor a
sa1:    ld c,0                  ; A = sentido, C = casillas
        ld hl,(actors+ASIZE+TILE)
        ld h,MAPH
sa2:    call neigh
        ld d,a
        ld a,(hl)
        or a
        jr nz,sa3
        inc c
        ld a,l
        cp e
        ld a,d
        jr nz,sa2
        ld a,c                  ; si esta al lado no hace falta
        cp 2
        ret c
        ld a,d
        ld (stdir),a
        ld (actors+ASIZE+DIR),a
        ld a,WINDT
        ld (swind),a
        ld hl,4*256+40
        ld a,10
        jp setsnd
sa3:    ld a,d
        inc a
        cp 4
        jr nz,sa1
        ret

stwind: dec (hl)
        ret nz
        ld a,(actors+ASIZE+PX)  ; la lanza
        add a,4
        ld (stx),a
        ld a,(actors+ASIZE+PY)
        add a,4
        ld (sty),a
        ld a,(actors+ASIZE+TILE)
        ld (stt),a
        xor a
        ld (stph),a
        inc a
        ld (sta),a
        ld a,(round)            ; y la siguiente: antes en cada nivel
        cp 6
        jr c,sw1
        ld a,5
sw1:    ld b,a
        ld a,160
sw2:    sub 20
        djnz sw2
        ld (scool),a
        ld hl,6*256+25
        ld a,12
        call setsnd
stfly:  ld hl,stph
        ld a,(hl)
        or a
        jr nz,sf1
        ld a,(stt)              ; en el centro de una casilla: sigue si la
        ld l,a                  ; de delante es hierba
        ld h,MAPH
        ld a,(stdir)
        call neigh
        ld a,(hl)
        or a
        jr nz,stend
        ld a,l
        ld (stt),a
        ld hl,stph
        ld (hl),16/STONEV
sf1:    dec (hl)
        ld a,(stdir)
        ld hl,stx
        rra
        jr nc,sf2
        ld hl,sty
sf2:    ld b,STONEV
        rra
        jr nc,sf3
        ld b,0-STONEV
sf3:    ld a,(hl)
        add a,b
        ld (hl),a
        ld a,(actors+PX)        ; le ha dado?
        add a,4
        ld hl,stx
        sub (hl)
        jr nc,sf4
        neg
sf4:    cp 9
        ret nc
        ld a,(actors+PY)
        add a,4
        ld hl,sty
        sub (hl)
        jr nc,sf5
        neg
sf5:    cp 9
        ret nc
        ld a,1
        ld (caught),a
        ret
stend:  xor a
        ld (sta),a
        ret

; La borra de la copia
stoneers: ld a,(sdrawn)
        or a
        ret z
        ld hl,SHD*256+WRK
stcopy: ld (rdst),hl
        ld bc,(sox)             ; C = x, B = y
        ld de,8*256+2
        jp copyrect
; La dibuja en la copia
stonedrw: ld a,(sta)
        or a
        ret z
        ld bc,(stx)
        call pixaddr
        ld a,h
        add a,WRK
        ld h,a
        ld de,gstone
        ld b,8
sd5:    push bc
        ld a,(de)
        ld b,a
        ld c,0
        ld a,(stx)
        and 4
        jr z,sd6
        ld a,b                  ; 4 pixeles a la derecha
        rrca
        rrca
        rrca
        rrca
        ld c,a
        and $0F
        ld b,a
        ld a,c
        and $F0
        ld c,a
sd6:    ld a,(hl)
        or b
        ld (hl),a
        inc l
        ld a,(hl)
        or c
        ld (hl),a
        dec l
        inc de
        call down
        pop bc
        djnz sd5
        ret
; La pasa a la pantalla: donde estaba y donde esta
stoneshw: ld hl,WRK*256
        ld a,(sdrawn)
        or a
        call nz,stcopy
        xor a
        ld (sdrawn),a
        ld a,(sta)
        or a
        ret z
        ld (sdrawn),a
        ld hl,(stx)
        ld (sox),hl
        ld hl,WRK*256
        jr stcopy

; ---------------------------------------------------------------------
;  La partida
; ---------------------------------------------------------------------
game:   ld hl,(23672)           ; el azar depende de cuando se empieza
        ld de,(rseed)
        add hl,de
        ld a,h
        or l
        jr z,ga1
        ld (rseed),hl
ga1:    xor a
        out ($FE),a
        ld (round),a
        ld (sndt),a
        ld hl,0
        ld (score),hl
        ld hl,XLIFE
        ld (nextx),hl
        ld a,3
        ld (lives),a
        exx                     ; BASIC necesita su HL'
        push hl
        exx
newlev: ld a,(round)            ; quien sale en este nivel
        cp NLEV
        jr c,ne1
        ld a,NLEV-1
ne1:    add a,a
        ld e,a
        ld d,0
        ld hl,levels
        add hl,de
        ld a,(hl)
        add a,2                 ; los perros, el ladronzuelo y el hortelano
        ld (nact),a
        inc hl
        ld a,(hl)
        ld (throws),a
        xor a
        ld (popn),a
        ld (hidt),a
        call mkmap
        ld a,NVEG
        ld (left),a
        call drawlevel
        call drawhud
newlife: ld hl,actini
        ld de,actors
        ld bc,ASIZE*MAXACT
        ldir
        xor a
        ld (kbuft),a
        ld (exitf),a
        ld (slow),a
        ld (bfson),a
        ld (dirty),a
        ld (hidok),a
        ld (sta),a
        ld (swind),a
        ld (sdrawn),a
        ld a,150
        ld (scool),a
        ld a,DISH
        ld (dcur),a
        ld a,AMBH
        ld (acur),a
        xor a
        ld (btype),a
        ld hl,AMBH*256
        ld de,AMBH*256+1
        ld bc,511
        ld (hl),0
        ldir
        ld hl,DISH*256          ; sin distancias todavia: quieto
        ld de,DISH*256+1
        ld bc,511
        ld (hl),0
        ldir
        ld hl,40
        ld a,1
        call dostate
        xor a
        call setdoor
        call refresh
        ld b,40
        call waitn
        ld ix,actors            ; el ladronzuelo entra solo
        ld a,1
        call startmove

loop:   call refresh
        call flushhi
        call sound
        call readkeys
        bit 6,a
        jp nz,over
        bit 7,a
        call nz,pause
        call thief
        call popup
        call hidpop
        call door
        call setspeed
        ld hl,enemy
        call others
        call bfs
        xor a
        ld (caught),a
        call stone
        ld hl,touch
        call others
        ld a,(caught)
        or a
        jp nz,dead
        ld a,(left)
        or a
        jp nz,loop

        inc a                   ; nivel terminado: se abre la puerta, los
        ld (exitf),a            ; que persiguen se vuelven y el sale solo
        xor a
        ld (sta),a
        ld (swind),a
        call setdoor
        ld hl,8*256+90
        ld a,250
        call setsnd
leave:  call refresh
        call flushhi
        call sound
        call readkeys
        bit 6,a
        jp nz,over
        bit 7,a
        call nz,pause
        call thexit
        call popup
        call hidpop
        call setspeed
        ld hl,enemy
        call others
        call bfs
        ld hl,(actors+REMA)     ; hasta que llega al refugio
        ld a,(actors+TILE)
        sub REFUGE
        or l
        jr nz,leave
        call refresh
        inc a
        ld (hidok),a
        call award              ; 1000 por salir
        ld bc,13*256+7
        ld e,18
        ld a,NUMAT
        call fillattr
        ld bc,13*256+7
        ld hl,txtwin
        call prints
        ld bc,14*256+7
        ld e,18
        ld a,HUDAT
        call fillattr
        ld bc,14*256+7
        ld hl,txtout
        call prints
        ld bc,15*256+7
        ld e,18
        ld a,HUDAT
        call fillattr
        ld bc,15*256+7
        ld hl,txtbon
        call prints
        ld a,(round)            ; 1000, 2000, 4000... hasta 64000
        cp 7
        jr c,nl1
        ld a,6
nl1:    ld b,a
        add a,a                 ; x 6
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,txtnum
        add hl,de
        push bc
        ld bc,15*256+17
        call prints
        ld bc,15*256+22
        ld hl,txtend
        call prints
        pop bc
        ld hl,100
        inc b
nl2:    dec b
        jr z,nl3
        add hl,hl
        jr nl2
nl3:    ex de,hl
        call addscore
        call flushhi
        call dance
        ld b,40
        call waitn
        ld hl,round
        inc (hl)
        jp newlev

; El ladronzuelo baila en el refugio: en cada nota gira y salta
dance:  ld hl,tundan
dn1:    ld c,(hl)               ; C = fotogramas, B = ciclos,
        inc hl                  ; E = semiperiodo
        ld a,c
        or a
        ret z
        ld b,(hl)
        inc hl
        ld e,(hl)
        inc hl
        push hl
        push bc
        push de
        ld ix,actors
        call eraseact
        ld a,(ix+PY)
        xor 4
        ld (ix+PY),a
        ld a,(ix+DIR)
        inc a
        and 3
        ld (ix+DIR),a
        call drawact
        halt
        call showact
        pop de
        pop bc
        ld a,(23672)            ; el compas lo lleva FRAMES
        add a,c
        push af
        ld c,e
        ld a,b
        or a
        call nz,tone
        pop bc
        ld hl,23672
dn2:    ld a,b
        sub (hl)
        jr z,dn3
        jp p,dn2
dn3:    pop hl
        jr dn1

dead:   call refresh
        ld hl,tundead
        call tune
        ld b,40
        call waitn
        call eraseall
        xor a
        ld (sta),a
        call showall
        ld hl,lives
        dec (hl)
        jr z,over
        call drawlives
        jp newlife

over:   call flushhi
        exx
        pop hl
        exx
        ld bc,(score)
        ret

; Redibuja los personajes en la copia, espera al fotograma y los pasa a
; la pantalla
refresh: call eraseall
        ld hl,drawact           ; el ladronzuelo, el ultimo: encima
        call others
        ld ix,actors
        call drawact
        call stonedrw
showall: halt
        ld ix,actors
        call showact
        ld hl,showact
        call others
        call stoneshw
        ld hl,WRK*256
        call copydirty
        xor a
        ld (dirty),a
        ret
eraseall: ld ix,actors
        call eraseact
        ld hl,eraseact
        call others
        call stoneers
        ld hl,SHD*256+WRK
        jp copydirty

; Llama a HL con IX = cada uno de los que persiguen
others: ld (ot2+1),hl
        ld a,(nact)
        dec a
        ld b,a
        ld ix,actors+ASIZE
ot1:    push bc
ot2:    call 0
        ld bc,ASIZE
        add ix,bc
        pop bc
        djnz ot1
        ret

; El hortelano corre mas en cada nivel y con cada 24 verduras que faltan
setspeed: ld a,(left)
        ld b,GARSPD+3
ss1:    sub 24
        jr c,ss2
        dec b
        jr ss1
ss2:    ld a,(round)
        cp GARMAX
        jr nc,ss3
        add a,b
        cp GARMAX
        jr c,ss4
ss3:    ld a,GARMAX
ss4:    ld (actors+ASIZE+SPD),a
        ld a,(round)
        cp DOGMAX-DOGSPD
        jr c,ss5
        ld a,DOGMAX-DOGSPD
ss5:    add a,DOGSPD
        ld (DOG1+SPD),a
        ld (DOG2+SPD),a
        ret

; Apunta en caught si el que persigue (IX) toca al ladronzuelo
touch:  ld a,(actors+PX)
        sub (ix+PX)
        jr nc,to1
        neg
to1:    cp 10
        ret nc
        ld a,(actors+PY)
        sub (ix+PY)
        jr nc,to2
        neg
to2:    cp 10
        ret nc
        ld a,1
        ld (caught),a
        ret

pause:  call keyup
pu1:    halt
        call readkeys
        bit 7,a
        jr z,pu1
keyup:  halt
        call readkeys
        bit 7,a
        jr nz,keyup
        ret

; ---------------------------------------------------------------------
;  Figuras de la presentacion: fila, columna, dibujo (0-4 verdura,
;  128+n personaje)
; ---------------------------------------------------------------------
figures: xor a
        ld (base),a
        ld hl,figins
        ld a,(figsel)
        or a
        jr z,fg1
        ld hl,figtit
fg1:    ld a,(hl)
        cp 255
        ret z
        ld b,a
        inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        bit 7,a
        jr z,fg2
        and 31
        ld d,HUDAT
        cp 8
        jr c,fg3
        ld d,$45
        cp 16
        jr c,fg3
        ld d,$42
fg3:    call putspr
        jr fg4
fg2:    call putveg
fg4:    pop hl
        jr fg1

figtit: db 14,2,0, 14,5,1, 14,8,2, 14,11,3, 14,14,4
        db 14,19,$91, 14,23,$89, 14,28,$81, 255
figins: db 8,1,1, 8,6,0, 8,11,2, 8,16,3, 8,21,4, 8,27,5, 255

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
;          x   y   casilla               sentido  vel       dib color
actini: db 216,16, REFUGE,REFUGE,REFUGE, 1,0,24, THISPD,0, 0, THIAT, 0,0,0,0
        db 40, 16, HOME,HOME,HOME,       1,0,24, GARSPD,0, 1, GARAT, 0,0,0,0
        db 8,  40, 16,16,16,             0,0,16, DOGSPD,0, 2, DOG1AT,0,0,0,0
        db 72, 40, 20,20,20,             2,0,16, DOGSPD,0, 2, DOG2AT,0,0,0,1

; Niveles: perros y si hay piedras; el ultimo vale para los siguientes
levels: db 0,0, 0,1, 1,0, 1,1, 2,1
NLEV    EQU 5

; Verduras: tomate, zanahoria, lechuga, berenjena y calabaza; y el
; espantapajaros
vegpts: db 2,1,3,5,10,50        ; puntos / 10
vegat:  db $44,$42, $44,$06, $44,$44, $44,$43, $46,$46, $20,$22

txtpts: db "PUNTOS",0
txtrec: db "RECORD",0
txtniv: db "NIVEL",0
txtwin: db " NIVEL COMPLETADO ",0
txtout: db "   SALIDA 1000    ",0
txtbon: db "   BONUS  ",0
txtnum: db "1000 ",0, "2000 ",0, "4000 ",0, "8000 ",0, "16000",0
        db "32000",0, "64000",0
txtend: db "   ",0
txt1000: db "1000",0
; La musica al salir: fotogramas de la nota menos 1, ciclos (0 silencio)
; y semiperiodo
tundan: db 6,47,208, 6,59,165, 6,71,138, 6,59,165, 6,94,103, 6,71,138, 6,59,165, 6,47,208
        db 6,53,185, 6,56,174, 6,59,165, 6,63,155, 6,67,146, 13,149,138, 6,0,0
        db 13,199,103, 6,71,138, 6,71,138, 13,167,123, 13,149,138
        db 13,0,0, 13,188,109, 13,199,103
        db 0

tunlife: db 30,40, 30,30, 40,20, 0
tundead: db 30,50, 26,65, 22,85, 18,110, 14,150, 10,200, 0

; La casa, 10 x 4 celdas: dibujo y atributo
house:  db 0,0, 1,$42, 2,$50, 2,$50, 2,$50, 2,$50, 2,$50, 2,$50, 3,$42, 0,0
        db 1,$42, 2,$50, 2,$50, 2,$50, 2,$50, 2,$50, 2,$50, 2,$50, 2,$50, 3,$42
        db 0,0, 0,$78, 4,$79, 0,$78, 5,$47, 6,$47, 0,$78, 4,$79, 0,$78, 0,0
        db 0,0, 0,$78, 0,$78, 0,$78, 7,$47, 7,$47, 0,$78, 0,$78, 0,$78, 0,0

; Dibujos de los personajes: hacia la derecha (dos pasos), de frente y de
; espaldas; los demas se hacen en espejo al arrancar
rawthi:
        ; ladronzuelo
        db %00000111,%11000000
        db %00001111,%11100000
        db %00011111,%11110000
        db %00001000,%00110000
        db %00001101,%10100000
        db %00001111,%11110000
        db %00000100,%01000000
        db %00110011,%11000000
        db %01111011,%11110000
        db %11111101,%11101100
        db %11111101,%10111100
        db %01111011,%11110000
        db %00110011,%11100000
        db %00000111,%01100000
        db %00001110,%00110000
        db %00001111,%00111000
        ; paso 2
        db %00000000,%00000000
        db %00000111,%11000000
        db %00001111,%11100000
        db %00011111,%11110000
        db %00001000,%00110000
        db %00001101,%10100000
        db %00001111,%11110000
        db %00110100,%01000000
        db %01111011,%11000000
        db %11111101,%11110000
        db %11111101,%11011100
        db %01111011,%11101100
        db %00110111,%11100000
        db %00000011,%11000000
        db %00000011,%10000000
        db %00000011,%11000000
        ; de frente
        db %00000111,%11100000
        db %00001111,%11110000
        db %00011111,%11111000
        db %00010000,%00001000
        db %00010110,%01101000
        db %00011111,%11111000
        db %00001001,%10010000
        db %00000100,%00100000
        db %00001111,%11110000
        db %00111101,%10111100
        db %00110111,%11101100
        db %00110110,%01101100
        db %00000111,%11100000
        db %00000110,%01100000
        db %00000110,%01110000
        db %00001110,%00000000
        ; de espaldas
        db %00000111,%11100000
        db %00001111,%11110000
        db %00011111,%11111000
        db %00011111,%11111000
        db %00011111,%11111000
        db %00001111,%11110000
        db %00001111,%11110000
        db %00000111,%11100000
        db %00001111,%11110000
        db %00110111,%11101100
        db %00101111,%11110100
        db %00101111,%11110100
        db %00001111,%11110000
        db %00000111,%11100000
        db %00000110,%01100000
        db %00001110,%00000000
rawgar:
        ; hortelano
        db %00000111,%11100000
        db %00000111,%11100000
        db %00011111,%11111000
        db %00001000,%01001010
        db %00001001,%01101010
        db %00001000,%00011111
        db %00001111,%11000010
        db %00000111,%10000010
        db %00001111,%11000010
        db %00011101,%11100010
        db %00011100,%11111100
        db %00001100,%00011010
        db %00001111,%11110010
        db %00001110,%11110010
        db %00011100,%00110010
        db %00011110,%00111000
        ; paso 2
        db %00000000,%00000000
        db %00000111,%11100000
        db %00000111,%11100000
        db %00011111,%11111010
        db %00001000,%01001010
        db %00001001,%01101111
        db %00001000,%00010010
        db %00001111,%11000010
        db %00000111,%10000010
        db %00001111,%11000010
        db %00011101,%11111100
        db %00001100,%00011010
        db %00001111,%11110010
        db %00000111,%11100010
        db %00000111,%11000010
        db %00000111,%11100000
        ; de frente
        db %00000111,%11100000
        db %00000111,%11100000
        db %00011111,%11111000
        db %01010100,%00101000
        db %01010101,%10100000
        db %11111010,%01000000
        db %00100111,%11100000
        db %00100011,%11000000
        db %00101111,%11110000
        db %00111111,%11101100
        db %00110111,%11101100
        db %00100110,%01101100
        db %00100111,%11100000
        db %00100111,%01100000
        db %00100110,%01110000
        db %00001110,%00000000
        ; de espaldas
        db %00000111,%11100000
        db %00000111,%11100000
        db %00011111,%11111000
        db %00001111,%11110101
        db %00001111,%11110101
        db %00000111,%11101111
        db %00000111,%11100010
        db %00000011,%11000010
        db %00001111,%11110010
        db %00110111,%11101110
        db %00110111,%11101110
        db %00110111,%11100010
        db %00000111,%11100010
        db %00000110,%11100010
        db %00000110,%01100010
        db %00001110,%00000000
rawdog:
        ; perro
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %10000000,%00110000
        db %11000000,%01111000
        db %01000000,%11011100
        db %01000000,%11111110
        db %00111111,%11110110
        db %00111111,%11100000
        db %00111111,%11100000
        db %00111111,%11100000
        db %00110000,%01100000
        db %01100000,%10110000
        db %11000001,%10011000
        db %10000001,%00001000
        db %00000000,%00000000
        ; paso 2
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00110000
        db %01100000,%01111000
        db %00100000,%11011100
        db %00100000,%11111110
        db %00111111,%11110110
        db %00111111,%11100000
        db %00111111,%11100000
        db %00111111,%11100000
        db %00011101,%11000000
        db %00001101,%10000000
        db %00001011,%10000000
        db %00001100,%10000000
        db %00000100,%11000000
        db %00000000,%00000000
        ; de frente
        db %00000000,%00000000
        db %00001000,%00010000
        db %00011101,%10111000
        db %00011111,%11111000
        db %00011011,%11011000
        db %00011011,%11011000
        db %00001111,%11110000
        db %00000111,%11100000
        db %00000110,%01100000
        db %00000111,%11100000
        db %00001111,%11110000
        db %00001111,%11110000
        db %00001111,%11110000
        db %00001101,%11000000
        db %00001100,%00000000
        db %00000000,%00000000
        ; de espaldas
        db %00000000,%00000000
        db %00000001,%10000000
        db %00000000,%11000000
        db %00000000,%10000000
        db %00000111,%11100000
        db %00001111,%11110000
        db %00001111,%11110000
        db %00001111,%11110000
        db %00001111,%11110000
        db %00000111,%11100000
        db %00001111,%11110000
        db %00011111,%11111000
        db %00011111,%11111000
        db %00001000,%00010000
        db %00001100,%00000000
        db %00000000,%00000000

gveg:
        ; tomate
        db %00000000,%00000000
        db %00000010,%00000000
        db %00001011,%01100000
        db %00011111,%11000000
        db %00000111,%10000000
        db %00001101,%01100000
        db %00010000,%00010000
        db %00100000,%00001000
        db %00111111,%11111000
        db %01111100,%11111100
        db %01111011,%11111100
        db %01111011,%11111100
        db %01111111,%11111100
        db %00111111,%11111000
        db %00011111,%11110000
        db %00000111,%11000000
        ; zanahoria
        db %00010010,%01000000
        db %00001010,%10100000
        db %00101010,%11000000
        db %00010111,%01000000
        db %00001111,%10000000
        db %00000111,%00000000
        db %00000010,%00000000
        db %00000000,%00000000
        db %00001111,%11100000
        db %00001110,%01100000
        db %00001111,%11100000
        db %00000110,%11000000
        db %00000111,%11000000
        db %00000010,%10000000
        db %00000011,%10000000
        db %00000001,%00000000
        ; lechuga
        db %00000000,%00000000
        db %00000110,%11100000
        db %00011101,%10111000
        db %00110110,%10101100
        db %00101010,%11010100
        db %01101101,%01011010
        db %01010101,%10101010
        db %01101101,%01011010
        db %01010101,%10101100
        db %01101101,%01010110
        db %00101011,%10101100
        db %00110110,%10110100
        db %00011011,%11101100
        db %00001111,%11110000
        db %00000011,%11000000
        db %00000000,%00000000
        ; berenjena
        db %00000000,%01100000
        db %00000000,%11000000
        db %00000001,%10000000
        db %00000111,%11000000
        db %00001111,%11100000
        db %00001101,%01100000
        db %00001000,%00100000
        db %00000000,%00000000
        db %00001111,%11100000
        db %00011111,%11110000
        db %00110111,%11111000
        db %00101111,%11111000
        db %00110111,%11111000
        db %00111111,%11111000
        db %00011111,%11110000
        db %00000111,%11000000
        ; calabaza
        db %00000000,%11000000
        db %00000001,%10000000
        db %00000001,%00000000
        db %00011011,%10110000
        db %00110101,%01011000
        db %01101101,%01101100
        db %01011011,%10110100
        db %01011011,%10110100
        db %01011011,%10110100
        db %01011011,%10110100
        db %01011011,%10110100
        db %01101011,%10101100
        db %00101101,%01101000
        db %00110101,%01011000
        db %00011111,%11100000
        db %00000000,%00000000
        ; espantapajaros
        db %00000011,%11000000
        db %00000011,%11000000
        db %00001111,%11110000
        db %00000101,%01000000
        db %00000111,%11000000
        db %01000011,%10000100
        db %11111111,%11111111
        db %01011111,%11111010
        db %00001111,%11100000
        db %00001011,%10100000
        db %00001111,%11100000
        db %00001101,%01100000
        db %00010001,%00010000
        db %00000001,%00000000
        db %00000001,%00000000
        db %00000011,%10000000
ggrass:
        ; hierba
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00001000,%00000000
        db %00000101,%00000000
        db %00000010,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00001000
        db %00000000,%00101000
        db %00000000,%00010000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
g500:
        ; los puntos del espantapajaros
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %11110011,%00011000
        db %11110111,%10111100
        db %10000100,%10100100
        db %11100100,%10100100
        db %11110100,%10100100
        db %00010100,%10100100
        db %00010100,%10100100
        db %11110111,%10111100
        db %11100011,%00011000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
        db %00000000,%00000000
gempty: ds 32
gfence:
        db %00110000
        db %00110000
        db %11111111
        db %11111111
        db %00110000
        db %00110000
        db %11111111
        db %00110000
gstone:
        db %00111100
        db %01111110
        db %11001111
        db %11011111
        db %11111111
        db %11111111
        db %01111110
        db %00111100
gdoor:
        db %11111111
        db %10000001
        db %11111111
        db %10100101
        db %10100101
        db %11111111
        db %10000001
        db %11111111
ghouse:
        ; 0 pared
        db %00000000
        db %00000000
        db %00000000
        db %00000000
        db %00000000
        db %00000000
        db %00000000
        db %00000000
        ; 1-3 tejado
        db %00000001
        db %00000011
        db %00000111
        db %00001111
        db %00011111
        db %00111111
        db %01111111
        db %11111111
        db %10001000
        db %10001000
        db %10001000
        db %11111111
        db %00100010
        db %00100010
        db %00100010
        db %11111111
        db %10000000
        db %11000000
        db %11100000
        db %11110000
        db %11111000
        db %11111100
        db %11111110
        db %11111111
        ; 4 ventana
        db %11111111
        db %10010001
        db %10010001
        db %11111111
        db %10010001
        db %10010001
        db %11111111
        db %00000000
        ; 5-7 puerta
        db %11111000
        db %11100000
        db %11000000
        db %10000000
        db %10000000
        db %10000000
        db %10000000
        db %10000000
        db %00011111
        db %00000111
        db %00000011
        db %00000001
        db %00000001
        db %00000001
        db %00000001
        db %00000001
        db %00000000
        db %00000000
        db %00000000
        db %00000000
        db %00000000
        db %00000000
        db %00000000
        db %00000000

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:  dw 1
rawp:   dw 0
base:   db 0
keys:   db 0
kbuf:   db 0
kbuft:  db 0
sndc:   db 0                    ; sndc y sndt, seguidas
sndt:   db 0
sndd:   db 0
score:  dw 0
nextx:  dw 0
lives:  db 0
round:  db 0
left:   db 0
slow:   db 0
dirty:  db 0
popn:   db 0
nact:   db 2
caught: db 0
rdst:   db 0                    ; seguidas
rsrc:   db 0
shut:   db 0
doorst: db 0
doort:  dw 0
dcur:   db 0
dbld:   db 0
acur:   db 0
btype:  db 0
qhead:  db 0                    ; qhead y qtail, seguidas
qtail:  db 0
bfson:  db 0
newhi:  db 0
hidok:  db 0                    ; 1 si esconderse da puntos
hidt:   db 0
exitf:  db 0                    ; 1 si el nivel ha terminado y esta saliendo
throws: db 0
sta:    db 0                    ; piedra: 1 si vuela
stx:    db 0                    ; seguidas
sty:    db 0
sox:    db 0                    ; seguidas
soy:    db 0
stt:    db 0
stdir:  db 0
stph:   db 0
sdrawn: db 0
swind:  db 0
scool:  db 0
sbuf:   ds 32
actors: ds ASIZE*MAXACT
endcode: db 0

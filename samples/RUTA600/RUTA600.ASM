; =====================================================================
;  RUTA 600 - motor del juego en codigo maquina (Z80)
;  (c) Javi Urrutia, 1985-2026
;  Se usa desde RUTA600.BAS, que lo guarda en hexadecimal en sus
;  lineas "REM >" y lo copia a 57344 al arrancar.
;
;  Entradas (RANDOMIZE USR / LET x=USR):
;    57344  prepara los dibujos desplazados y los GDU A-S
;    57347  juega una partida completa; devuelve en BC los puntos / 10
;    57350  record / 10 (2 bytes, lo escribe BASIC antes de jugar)
;
;  Un coche clasico visto desde arriba por una carretera que baja por la
;  pantalla, con trafico en tu mismo sentido, curvas, estrechamientos,
;  charcos y vallas de obras. Seis fases, cada una con su paisaje y mas
;  dificil que la anterior; al acabar la sexta se vuelve a la primera,
;  todavia peor.
;  Hay tres vidas y ninguna extra. Un accidente quita una y se sigue
;  desde el mismo sitio, parado; quedarse sin tiempo o sin gasolina
;  (baja siempre, las latas la reponen) quita otra y hay que repetir la
;  fase. En la meta, los segundos y la gasolina que sobran
;  se cambian por puntos.
;
;  COMO FUNCIONA EL SCROLL
;  La carretera se guarda linea a linea en un anillo de 256 lineas de
;  32 bytes (49152-57343); "top" es la linea del anillo que se ve arriba
;  del todo. Avanzar es restar a top y dibujar solo las lineas nuevas,
;  que se preparan 40 lineas antes de verse. Asi, la fila y de la
;  pantalla es la linea (top + y) del anillo y las filas 216-255 son las
;  que van a entrar por arriba: los coches y las cosas que aparecen o
;  desaparecen por los bordes no necesitan recortes.
;  Los coches se dibujan en el anillo guardando el fondo, se copia todo
;  a la pantalla de una vez (blit) y luego se quitan: no hay parpadeo.
;  Cada imagen dura dos interrupciones (25 por segundo).
;
;  COLOR
;  El asfalto son pixeles de tinta negra y todo lo demas es papel: la
;  cuneta es papel del color del paisaje y las rayas, papel blanco. Un
;  coche son pixeles borrados del asfalto: se ve del color del papel que
;  se ponga en sus celdas, sin mezclar colores con lo que lo rodea.
;
;  Pantalla en celdas: la carretera ocupa las filas 2-20 y las columnas
;  1-22; a la derecha, el salpicadero; abajo, lo que falta para la meta.
; =====================================================================

; Memoria de trabajo: LEFT y RIGHT detras del codigo, lo demas por
; debajo del anillo (BASIC hace CLEAR 44799)
LEFT    EQU $FD00       ; borde izquierdo de cada linea del anillo (x)
RIGHT   EQU $FE00       ; y el derecho
SHADOW  EQU $AF00       ; atributos de la carretera: 19 filas x 32
LSTR    EQU $B180       ; tira de atributos del lado izquierdo
RSTR    EQU $B1A0       ; y del derecho
LSTRL   EQU $8B         ; byte bajo de LSTR+11
RSTRL   EQU $B6         ; byte bajo de RSTR+22
SAVEBUF EQU $B200       ; fondo que tapan los coches (4 x 96 bytes)
sprtab  EQU $B380       ; donde empieza cada dibujo (64 bytes)
SPRBUF  EQU $B400       ; dibujos de los coches en 8 desplazamientos
RING    EQU $C000       ; el anillo: 256 lineas x 32 bytes
UDG     EQU 65368

digits  EQU $B3C0       ; cifras de los puntos (7 bytes)
numbuf  EQU $B3C8       ; texto de paso (8 bytes)

NROWS   EQU 19          ; filas de celdas de carretera
NCOLS   EQU 22          ; y columnas
FROW    EQU 2           ; primera fila y columna en la pantalla
FCOL    EQU 1
PROW    EQU 22          ; fila del avance hacia la meta
VIS     EQU 152         ; lineas visibles
NEWY    EQU 216         ; fila (antes de entrar) donde nacen las lineas
PY      EQU 104         ; fila de tu coche, fija
ROADAT  EQU $38         ; asfalto: tinta negra, papel blanco
PLAT    EQU $50         ; tu coche, rojo
HUDAT   EQU $47
MAXSPD  EQU 224         ; 168 km/h (no puede pasar de 224: con el
                        ; resto, hasta 31, tiene que caber en un byte)

; Coche (IX): +0 activo, +1 tipo (0 tu, 1 berlina, 2 cupe, 3 camion),
; +2 x, +3 y (fila del anillo respecto a top), +4 velocidad (1/32 de
; pixel por imagen), +5 resto, +6 distancia al borde izquierdo, +7 la
; que quiere tener, +8 atributo, +9 alto, +10 dibujado, +11/+12 donde,
; +13 tiempo para pensar en cambiar de carril, +14 alto dibujado,
; +15 velocidad de crucero
CSZ     EQU 16
NCARS   EQU 4

; Cosa fija en el suelo (IX): +0 activa, +1 columna, +2 y, +3 ancho en
; celdas, +4 alto, +5 atributo, +6 clase (0 paisaje, 1 lata, 2 charco,
; 3 valla)
OSZ     EQU 8
NOBJ    EQU 10

        ORG 57344
        jp setup
        jp game
hiscore: dw 0

; ---------------------------------------------------------------------
;  Preparacion
; ---------------------------------------------------------------------
setup:  ld de,SPRBUF
        ld hl,sprtab
        ld (tabp),hl
        ld b,8                  ; tu coche: silueta y mascara alternadas
        ld c,0
su2:    push bc
        call setptr
        push de
        ld hl,gplsil
        ld b,24
        ld a,c
        ld c,0
        call shift2
        pop de
        pop bc
        push bc
        push de
        inc de
        ld hl,gplay
        ld b,24
        ld a,c
        ld c,$FF
        call shift2
        pop de
        ld hl,144
        add hl,de
        ex de,hl
        pop bc
        inc c
        djnz su2
        ld hl,gsedan            ; los demas: solo mascara
        ld b,24
        call presh
        ld hl,gcoupe
        ld b,24
        call presh
        ld hl,gtruck
        ld b,32
        call presh
        ld de,UDG               ; GDU: A-F tu coche, G-J la lata, K-N el
        ld hl,gplay             ; charco, O-R la valla, S coche pequeno
        ld b,3
        call artudg
        ld hl,gcan
        ld b,2
        call artudg
        ld hl,gpuddle
        ld b,2
        call artudg
        ld hl,gbarr
        ld b,2
        call artudg
        ld hl,gmini
        ld bc,8
        ldir
        ret

; Apunta DE en la tabla de dibujos
setptr: ld hl,(tabp)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (tabp),hl
        ret

; HL = dibujo de 16 de ancho y B de alto: 8 mascaras seguidas en DE
presh:  ld c,0
ps1:    push bc
        push hl
        call setptr
        pop hl
        push hl
        ld a,c
        ld c,$FF
        call shift1
        pop hl
        pop bc
        inc c
        ld a,c
        cp 8
        jr nz,ps1
        ret

; Desplaza A pixeles a la derecha B lineas de HL y las deja en DE (3
; bytes por linea, con XOR C): shift1 seguidas, shift2 una si y otra no
shift1: ld (shn),a
        ld a,1
        jr sh0
shift2: ld (shn),a
        ld a,2
sh0:    ld (shstep),a
sh1:    push bc
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        push hl
        ld h,b
        ld l,c
        ld c,0
        ld a,(shn)
        or a
        jr z,sh3
sh2:    srl h
        rr l
        rr c
        dec a
        jr nz,sh2
sh3:    ld a,c
        pop ix                  ; IX = dibujo
        pop bc                  ; C = XOR
        push af
        ld a,h
        call shput
        ld a,l
        call shput
        pop af
        call shput
        push ix
        pop hl
        djnz sh1
        ret
shput:  xor c
        ld (de),a
        ld a,(shstep)
        add a,e
        ld e,a
        ret nc
        inc d
        ret

; HL = dibujo de 16 de ancho y B celdas de alto -> GDU en DE
artudg: push bc
        call au1
        inc hl
        call au1
        ld bc,15
        add hl,bc
        pop bc
        djnz artudg
        ret
au1:    push hl
        ld b,8
au2:    ld a,(hl)
        ld (de),a
        inc hl
        inc hl
        inc de
        djnz au2
        pop hl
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

; A = linea del anillo, C = columna -> HL
rowaddr: rrca
        rrca
        rrca
        ld l,a
        and $1F
        or RING/256
        ld h,a
        ld a,l
        and $E0
        or c
        ld l,a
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
        call chrptr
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

; A = caracter -> DE su dibujo en la ROM (128 en adelante: GDU)
chrptr: ld de,$3C00
        cp 128
        jr c,cp1
        sub 128
        ld de,UDG
cp1:    ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de
        ex de,hl
        ret

; Lo mismo con doble altura (filas B y B+1)
printdbl: push bc
        push hl
        call chrptr
        push bc
        call scraddr
        call pd1
        pop bc
        inc b
        call scraddr
        call pd1
        pop hl
        pop bc
        inc c
        ret
pd1:    ld b,4
pd2:    ld a,(de)
        ld (hl),a
        inc h
        ld (hl),a
        inc h
        inc de
        djnz pd2
        ret

prints: ld a,(hl)
        or a
        ret z
        call printat
        inc hl
        jr prints

; HL = numero: 5 cifras en DE
num5:   push de
        pop ix
        ld de,p10t
        ld b,5
n51:    push bc
        ld a,(de)
        ld c,a
        inc de
        ld a,(de)
        ld b,a
        inc de
        ld a,'0'
n52:    or a
        sbc hl,bc
        jr c,n53
        inc a
        jr n52
n53:    add hl,bc
        ld (ix+0),a
        inc ix
        pop bc
        djnz n51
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

; ---------------------------------------------------------------------
;  Teclado: bit 0 izquierda (O 5), 1 derecha (P 8), 2 acelera (Q 7
;  ESPACIO M 0), 3 frena (A 6), 6 BREAK (CAPS+ESPACIO), 7 pausa (ENTER)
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
        ld b,a
        bit 0,b
        jr nz,rk6
        set 2,c
rk6:    bit 2,b
        jr nz,rk7
        set 1,c
rk7:    bit 3,b
        jr nz,rk8
        set 2,c
rk8:    bit 4,b
        jr nz,rk9
        set 3,c
rk9:    ld a,$7F
        in a,($FE)
        ld b,a
        bit 2,b
        jr nz,rk10
        set 2,c
rk10:   bit 0,b
        jr nz,rk12
        set 2,c
        ld a,$FE
        in a,($FE)
        rra
        jr c,rk12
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
; HL = notas (semiperiodo, ciclos), 0 acaba
melody: ld a,(hl)
        or a
        ret z
        ld c,a
        inc hl
        ld b,(hl)
        inc hl
        push hl
        call tone
        pop hl
        jr melody

waitn:  halt
        djnz waitn
        ret

; ---------------------------------------------------------------------
;  Copia del anillo a la pantalla
; ---------------------------------------------------------------------
; Espera a que pasen dos interrupciones desde la imagen anterior
vsync:  ld a,(23672)
        ld hl,lastf
        sub (hl)
        cp 2
        jr nc,vs1
        halt
        jr vsync
vs1:    ld a,(23672)
        ld b,a
        sub (hl)
        ld (elaps),a            ; lo que ha durado, para el reloj
        ld (hl),b
        ret

; Copia 19 filas de 22 celdas, con sus atributos. El motor suena aqui:
; cada dos lineas se cuenta para cambiar el altavoz.
blit:   push ix
        ld a,(engper)
        ld ixh,a
        ld hl,SHADOW
        ld (atp),hl
        ld a,NROWS
        ld (blrows),a
        ld a,(top)
        ld c,0
        call rowaddr
        ld de,$4041             ; fila 2, columna 1
bl1:    ld a,e
        ld ixl,a
                                ; linea 1: 22 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        ld a,l
        add a,10
        ld l,a
        jr nc,bw1
        inc h
        res 5,h
bw1:
        inc d
        ld e,ixl
                                ; linea 2: 22 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        ld a,l
        add a,10
        ld l,a
        jr nc,bw2
        inc h
        res 5,h
bw2:
        dec ixh
        call z,engtog
        inc d
        ld e,ixl
                                ; linea 3: 22 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        ld a,l
        add a,10
        ld l,a
        jr nc,bw3
        inc h
        res 5,h
bw3:
        inc d
        ld e,ixl
                                ; linea 4: 22 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        ld a,l
        add a,10
        ld l,a
        jr nc,bw4
        inc h
        res 5,h
bw4:
        dec ixh
        call z,engtog
        inc d
        ld e,ixl
                                ; linea 5: 22 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        ld a,l
        add a,10
        ld l,a
        jr nc,bw5
        inc h
        res 5,h
bw5:
        inc d
        ld e,ixl
                                ; linea 6: 22 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        ld a,l
        add a,10
        ld l,a
        jr nc,bw6
        inc h
        res 5,h
bw6:
        dec ixh
        call z,engtog
        inc d
        ld e,ixl
                                ; linea 7: 22 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        ld a,l
        add a,10
        ld l,a
        jr nc,bw7
        inc h
        res 5,h
bw7:
        inc d
        ld e,ixl
                                ; linea 8: 22 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        ld a,l
        add a,10
        ld l,a
        jr nc,bw8
        inc h
        res 5,h
bw8:
        dec ixh
        call z,engtog
        push hl
        ld a,d                  ; atributos de la fila
        rrca
        rrca
        rrca
        and 3
        or $58
        ld b,d
        ld d,a
        ld a,b
        and $F8
        ld (bld),a
        ld e,ixl
        ld hl,(atp)
                                ; 22 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        ld bc,10
        add hl,bc
        ld (atp),hl
        pop hl
        ld a,(bld)              ; fila siguiente
        ld d,a
        ld a,ixl
        add a,32
        ld e,a
        jr nc,bl2
        ld a,d
        add a,8
        ld d,a
bl2:    ld a,(blrows)
        dec a
        ld (blrows),a
        jp nz,bl1
        pop ix
        ret

engtog: ld a,(engper)
        ld ixh,a
        ld a,(spk)
        xor $10
        ld (spk),a
        out ($FE),a
        ret

; ---------------------------------------------------------------------
;  Coches: dibujar en el anillo y quitarlos
; ---------------------------------------------------------------------
; IX = coche -> DE = su sitio en SAVEBUF
savptr: push ix
        pop hl
        ld de,CARS
        or a
        sbc hl,de               ; 16 por coche -> 96 por coche
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,SAVEBUF
        add hl,de
        ex de,hl
        ret

drawcar: ld a,(ix+0)
        or a
        ret z
        ld (ix+10),1
        ld a,(ix+9)
        ld (ix+14),a
        call savptr
        push de
        ld a,(ix+1)             ; dibujo: tipo y desplazamiento
        add a,a
        add a,a
        add a,a
        ld b,a
        ld a,(ix+2)
        and 7
        add a,b
        add a,a
        ld hl,sprtab
        call tabidx
        ld e,a
        inc hl
        ld d,(hl)
        ld a,(ix+2)
        call div8
        ld c,a
        ld a,(top)
        add a,(ix+3)
        call rowaddr
        ld (ix+11),l
        ld (ix+12),h
        pop bc                  ; BC = copia del fondo
        ld a,(ix+1)
        or a
        ld a,(ix+9)
        push ix
        ld ixl,a
        jr z,dp0
dc1:    ld a,(hl)               ; trafico: solo borra pixeles
        ld (bc),a
        inc bc
        ld a,(de)
        and (hl)
        ld (hl),a
        inc de
        inc l
        ld a,(hl)
        ld (bc),a
        inc bc
        ld a,(de)
        and (hl)
        ld (hl),a
        inc de
        inc l
        ld a,(hl)
        ld (bc),a
        inc bc
        ld a,(de)
        and (hl)
        ld (hl),a
        inc de
        ld a,l
        add a,30
        ld l,a
        jr nc,dc2
        inc h
        res 5,h
dc2:    dec ixl
        jp nz,dc1
        pop ix
        ret
dp0:    ld a,(edge)
        or a
        jr nz,dp1
dq1:    inc de                  ; tu coche, entero en el asfalto
        ld a,(hl)
        ld (bc),a
        inc bc
        ld a,(de)
        and (hl)
        ld (hl),a
        inc de
        inc de
        inc l
        ld a,(hl)
        ld (bc),a
        inc bc
        ld a,(de)
        and (hl)
        ld (hl),a
        inc de
        inc de
        inc l
        ld a,(hl)
        ld (bc),a
        inc bc
        ld a,(de)
        and (hl)
        ld (hl),a
        inc de
        ld a,l
        add a,30
        ld l,a
        jr nc,dq2
        inc h
        res 5,h
dq2:    dec ixl
        jp nz,dq1
        pop ix
        ret
dp1:    ld a,(hl)               ; tu coche en el borde: primero pone la silueta, para
        ld (bc),a               ; que se vea tambien fuera del asfalto
        inc bc
        ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        ld a,(de)
        and (hl)
        ld (hl),a
        inc de
        inc l
        ld a,(hl)
        ld (bc),a
        inc bc
        ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        ld a,(de)
        and (hl)
        ld (hl),a
        inc de
        inc l
        ld a,(hl)
        ld (bc),a
        inc bc
        ld a,(de)
        or (hl)
        ld (hl),a
        inc de
        ld a,(de)
        and (hl)
        ld (hl),a
        inc de
        ld a,l
        add a,30
        ld l,a
        jr nc,dp2
        inc h
        res 5,h
dp2:    dec ixl
        jp nz,dp1
        pop ix
        ret

restcar: ld a,(ix+10)
        or a
        ret z
        ld (ix+10),0
        call savptr
        ex de,hl
        ld e,(ix+11)
        ld d,(ix+12)
        ld a,(ix+14)
        push ix
        ld ixl,a
rc1:    ldi
        ldi
        ldi
        ld a,e
        add a,29
        ld e,a
        jr nc,rc2
        inc d
        res 5,d
rc2:    dec ixl
        jp nz,rc1
        pop ix
        ret

drawall: ld ix,CARS
        ld b,NCARS
da1:    push bc
        call drawcar
        ld de,CSZ
        add ix,de
        pop bc
        djnz da1
        ret

; Se quitan al reves, por si se tapan unos a otros
restall: ld ix,CARS+48
        ld b,NCARS
ra1:    push bc
        call restcar
        ld de,0-CSZ
        add ix,de
        pop bc
        djnz ra1
        ret

; ---------------------------------------------------------------------
;  Atributos de la carretera (en SHADOW)
; ---------------------------------------------------------------------
; Cada fila se monta con dos trozos: 11 celdas de la tira izquierda
; (cuneta, borde, asfalto) y 11 de la derecha, empezando mas adelante o
; mas atras segun por donde vaya la carretera en esa fila
attrs:  push ix
        ld a,(top)
        add a,4
        ld ixl,a
        ld ixh,NROWS
        ld de,SHADOW
at1:    ld h,LEFT/256
        ld a,ixl
        ld l,a
        ld a,(hl)
        sub 6
        rrca
        rrca
        rrca
        and 31
        neg
        add a,LSTRL
        ld h,LSTR/256
        ld l,a
                                ; 11 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0
        ld h,RIGHT/256
        ld a,ixl
        ld l,a
        ld a,(hl)
        sub 2
        rrca
        rrca
        rrca
        and 31
        neg
        add a,RSTRL
        ld h,RSTR/256
        ld l,a
                                ; 11 LDI
        db $ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0,$ED,$A0
        db $ED,$A0,$ED,$A0,$ED,$A0
        ld a,e
        add a,10
        ld e,a
        jr nc,at2
        inc d
at2:    ld a,ixl
        add a,8
        ld ixl,a
        dec ixh
        jp nz,at1
        ld a,ROADAT             ; coches: solo sobre el asfalto
        ld (oonly),a
        ld ix,CARS
        ld b,NCARS
at6:    push bc
        ld a,(ix+0)
        or a
        jr z,at7
        ld a,(ix+8)
        ld (oattr),a
        ld a,(ix+2)
        ld d,2
        ld e,a
        and 7
        jr z,at8
        inc d
at8:    ld a,e
        call div8
        ld e,a
        ld a,(ix+3)
        ld c,(ix+9)
        call paint
at7:    ld de,CSZ
        add ix,de
        pop bc
        djnz at6
        ld ix,OBJS              ; paisaje y cosas, sin tapar coches
        ld b,NOBJ
at3:    push bc
        ld a,(ix+0)
        or a
        jr z,at4
        ld a,(ix+5)
        ld (oattr),a
        ld a,(ix+6)
        or a
        jr z,at5
        ld a,ROADAT
at5:    ld (oonly),a            ; 0: pinta siempre
        ld e,(ix+1)
        ld d,(ix+3)
        ld a,(ix+2)
        ld c,(ix+4)
        call paint
at4:    ld de,OSZ
        add ix,de
        pop bc
        djnz at3
        pop ix
        ret

; A = y, C = alto, E = columna, D = ancho (2 o 3): pone oattr en sus
; celdas; si oonly no es 0, solo en las que son asfalto
paint:  add a,40                ; filas contadas desde 5 por encima
        ld b,a
        add a,c
        dec a
        rrca
        rrca
        rrca
        and 31
        cp NROWS+5
        jr c,pt1
        ld a,NROWS+4
pt1:    ld c,a                  ; C = ultima
        ld a,b
        rrca
        rrca
        rrca
        and 31
        cp 5
        jr nc,pt2
        ld a,5
pt2:    ld b,a                  ; B = primera
        ld a,c
        sub b
        ret c
        inc a
        ld c,a                  ; C = filas
        ld a,b
        sub 5
        rrca
        rrca
        rrca
        ld b,a
        and 3
        add a,SHADOW/256
        ld h,a
        ld a,b
        and $E0
        or e
        ld l,a
        ld b,c
        ld a,(oattr)
        ld c,a
        ld a,(oonly)
        or a
        jr nz,pt5
        ld a,d
        ld de,31
        cp 3
        jr z,pt4
pt3:    ld (hl),c
        inc l
        ld (hl),c
        add hl,de
        djnz pt3
        ret
pt4:    dec e
pt41:   ld (hl),c
        inc l
        ld (hl),c
        inc l
        ld (hl),c
        add hl,de
        djnz pt41
        ret
pt5:    ld a,d
        ld de,31
        cp 3
        ld a,ROADAT
        jr nz,pt6
        dec e
pt51:   cp (hl)
        jr nz,pt52
        ld (hl),c
pt52:   inc l
        cp (hl)
        jr nz,pt53
        ld (hl),c
pt53:   inc l
        cp (hl)
        jr nz,pt54
        ld (hl),c
pt54:   add hl,de
        djnz pt51
        ret
pt6:    cp (hl)
        jr nz,pt62
        ld (hl),c
pt62:   inc l
        cp (hl)
        jr nz,pt63
        ld (hl),c
pt63:   add hl,de
        djnz pt6
        ret

; ---------------------------------------------------------------------
;  La carretera: una linea nueva en la fila NEWY
; ---------------------------------------------------------------------
genline: ld hl,top
        dec (hl)
        ld a,(hl)
        add a,NEWY
        ld (gidx),a
        ld hl,(glines)          ; lineas que faltan para la meta
        ld a,h
        or l
        jr z,gl0
        dec hl
        ld (glines),hl
        ld a,h
        or l
        jr nz,gl0
        ld a,16                 ; aqui esta: banda a cuadros
        ld (finst),a
        ld (finon),a
        ld a,NEWY
        ld (finy),a
gl0:    ld hl,seglen            ; curvas: cada tramo pide una pendiente
        dec (hl)
        call z,newseg
        ld a,(roadw)            ; limites de la carretera
        ld b,a
        ld a,113
        sub b
        ld b,a
        ld a,(roadl+1)
        cp b
        jr nc,gl1
        ld a,(pcrv)
        add a,128
        ld (tgts),a
        jr gl2
gl1:    cp 64
        jr c,gl2
        ld a,(pcrv)
        ld b,a
        ld a,128
        sub b
        ld (tgts),a
gl2:    ld a,(tgts)             ; la pendiente cambia poco a poco
        ld hl,curs
        cp (hl)
        jr z,gl4
        ld a,(hl)
        jr c,gl3
        add a,4
        jr gl5
gl3:    sub 4
gl5:    ld (hl),a
gl4:    ld e,(hl)
        ld d,0
        ld hl,(roadl)
        add hl,de
        ld de,-128
        add hl,de
        ld (roadl),hl
        ld a,(gidx)             ; el ancho, un pixel cada 4 lineas
        and 3
        jr nz,gl7
        ld a,(tgtw)
        ld b,a
        ld a,(roadw)
        cp b
        jr z,gl7
        jr c,gl6
        ld c,a                  ; estrecha, si el borde derecho no queda
        add a,h                 ; demasiado a la izquierda
        cp 113
        jr c,gl7
        ld a,c
        dec a
        dec a
gl6:    inc a
        ld (roadw),a
gl7:    ld a,(gidx)             ; apunta los bordes
        ld l,a
        ld a,(roadl+1)
        ld h,LEFT/256
        ld (hl),a
        ld d,a
        ld a,(roadw)
        add a,d
        inc h
        ld (hl),a
        ld e,a
        ld a,(gidx)             ; con un bordillo dentado
        rrca
        rrca
        and 2
        ld b,a
        ld a,d
        sub b
        ld d,a                  ; D = izquierda
        ld a,e
        add a,b
        ld e,a                  ; E = derecha
        ld a,$FF
        ld (fillb),a
        ld a,(finst)            ; banda a cuadros?
        or a
        jr z,gl8
        dec a
        ld (finst),a
        and 4
        ld a,$F0
        jr z,gl9
        ld a,$0F
gl9:    ld (fillb),a
gl8:    ld a,(gidx)
        ld c,0
        call rowaddr
        ld (grow),hl
        ld a,d
        call div8
        ld b,a
        ld c,a
        xor a                   ; cuneta izquierda
gl10:   ld (hl),a
        inc l
        djnz gl10
        ld a,d                  ; borde
        call emask
        ld (hl),a
        inc l
        ld a,e                  ; asfalto
        call div8
        sub c
        dec a
        ld b,a
        ld a,(fillb)
gl11:   ld (hl),a
        inc l
        djnz gl11
        ld a,e                  ; borde derecho
        call emask
        cpl
        ld (hl),a
        inc l
        ld a,l                  ; cuneta derecha
        and 31
        sub NCOLS
        jr nc,gl13
        neg
        ld b,a
        xor a
gl12:   ld (hl),a
        inc l
        djnz gl12
gl13:   ld a,(gidx)             ; rayas
        and 16
        jr z,gl15
        ld a,(roadl+1)
        ld d,a
        ld a,(roadw)
        cp 88
        jr c,gl14
        ld a,d
        add a,64
        call dash
        ld a,32
        jr gl16
gl14:   srl a
gl16:   add a,d
        call dash
gl15:   ld a,(ptxp)             ; motas en el paisaje
        ld b,a
        call rnd
        cp b
        ret nc
        call rnd
        and 31
        cp NCOLS
        ret nc
        ld c,a
        ld hl,(grow)
        add a,l
        ld l,a
        ld a,(hl)
        or a
        ret nz
        ld a,c
        cp 11
        ld a,(ptxl)
        jr c,gl17
        ld a,(ptxr)
gl17:   ld (hl),a
        ret

; A = x: mascara de los pixeles de su byte desde x hacia la derecha
emask:  and 7
        push hl
        ld hl,emaskt
        call tabidx
        pop hl
        ret

; Raya blanca de dos pixeles en x = A de la linea grow
dash:   ld b,a
        and 7
        ld hl,dasht
        call tabidx
        ld c,a
        ld a,b
        call div8
        ld hl,(grow)
        add a,l
        ld l,a
        ld a,(hl)
        and c
        ld (hl),a
        ret

; Tramo nuevo: recto o curva a un lado, y a veces carretera estrecha
newseg: call rnd
        and 63
        add a,40
        ld (seglen),a
        ld a,(glines+1)         ; cerca de la meta, recto y ancho
        or a
        jr z,ns4
        call rnd
        and 3
        jr z,ns1
        ld c,a
        ld a,(pcrv)
        ld b,a
        call rnd
        and 1
        jr z,ns2
        srl b                   ; curva suave
        ld a,b
        and $FC
        ld b,a
ns2:    bit 0,c
        ld a,128
        jr z,ns3
        add a,b
        jr ns5
ns3:    sub b
        jr ns5
ns1:    ld a,128
ns5:    ld (tgts),a
        ld a,(pnar)
        ld b,a
        call rnd
        cp b
        ld a,96
        jr nc,ns6
        ld a,64
ns6:    ld (tgtw),a
        ret
ns4:    ld a,128
        ld (tgts),a
        ld a,96
        ld (tgtw),a
        ret

; Las lineas que toca avanzar en esta imagen
newlns: ld a,(scrol)
        or a
        ret z
        ld b,a
nl1:    push bc
        call genline
        pop bc
        djnz nl1
        ret

; ---------------------------------------------------------------------
;  Paisaje, latas, charcos y vallas
; ---------------------------------------------------------------------
; Todo lo fijo baja con la carretera
objmov: ld a,(scrol)
        ld c,a
        ld hl,OBJS+2
        ld de,OSZ
        ld b,NOBJ
om1:    ld a,(hl)
        add a,c
        ld (hl),a
        cp VIS                  ; fuera por abajo
        jr c,om2
        cp NEWY-4
        jr nc,om2
        dec hl
        dec hl
        ld (hl),0
        inc hl
        inc hl
om2:    add hl,de
        djnz om1
        ld a,(bary)             ; la ultima valla, para el trafico
        add a,c
        ld (bary),a
        cp VIS
        jr c,om3
        cp NEWY-4
        jr nc,om3
        xor a
        ld (baron),a
om3:    ld a,(finon)
        or a
        ret z
        ld a,(finy)
        add a,c
        ld (finy),a
        ret

; IX = una cosa libre; acarreo si no hay
freeobj: ld ix,OBJS
        ld de,OSZ
        ld b,NOBJ
fo1:    ld a,(ix+0)
        or a
        ret z
        add ix,de
        djnz fo1
        scf
        ret

; Pone la cosa A en la columna C, en las filas que van a entrar
spawnobj: ld (stype),a
        ld a,c
        ld (scolu),a
        call freeobj
        ret c
        ld a,(stype)
        add a,a
        add a,a
        add a,a
        ld hl,objt
        call tabidx
        ld (ix+3),a             ; ancho, alto, clase, atributo, dibujo
        inc hl
        ld a,(hl)
        ld (ix+4),a
        inc hl
        ld a,(hl)
        ld (ix+6),a
        inc hl
        ld a,(hl)
        ld (ix+5),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(scolu)
        ld (ix+1),a
        ld c,a
        ld (ix+2),NEWY
        ld (ix+0),1
        ld b,0                  ; B = XOR del dibujo
        ld a,(ix+6)
        or a
        jr z,so1
        dec b                   ; en el asfalto, al reves
        jr so2
so1:    ld a,(pink)             ; paisaje: tinta propia o la de la fase
        cp 255
        jr nz,so3
        ld a,(ix+5)
so3:    ld h,a
        ld a,c
        cp 11
        ld a,(pgl)
        jr c,so4
        ld a,(pgr)
so4:    and $F8
        or h
        ld (ix+5),a
so2:    ld a,(top)
        add a,NEWY
        call rowaddr
        ld c,(ix+4)
so5:    push hl
        push bc
        ld c,b
        ld b,(ix+3)
so6:    ld a,(de)
        xor c
        ld (hl),a
        inc de
        inc l
        djnz so6
        pop bc
        pop hl
        ld a,l
        add a,32
        ld l,a
        jr nc,so7
        inc h
        res 5,h
so7:    dec c
        jr nz,so5
        or a
        ret

; Quita del asfalto la cosa IX
eraseobj: ld (ix+0),0
        ld c,(ix+1)
        ld a,(top)
        add a,(ix+2)
        call rowaddr
        ld b,(ix+4)
eo1:    ld (hl),$FF
        inc l
        ld (hl),$FF
        ld a,l
        add a,31
        ld l,a
        jr nc,eo2
        inc h
        res 5,h
eo2:    djnz eo1
        ret

; A los dos lados de la carretera, si cabe
scenery: call rnd
        and 3
        ret z                   ; algun hueco
        rrca
        call c,scleft
        call rnd
        and 3
        ret z
        ld hl,pscr              ; a la derecha
        call pickobj
        ld h,RIGHT/256
        call edge3              ; D = el mayor de los bordes
        ld a,d
        add a,18
        call div8
        ld c,a                  ; primera columna que vale
        ld a,NCOLS
        sub b
        sub c
        ret c
        call rndto
        add a,c
        ld c,a
        ld a,(stype)
        jp spawnobj
scleft: ld hl,pscl
        call pickobj
        ld h,LEFT/256
        call edge3              ; E = el menor
        ld a,e
        sub 10
        ret c
        call div8
        sub b
        ret c
        call rndto
        ld c,a
        ld a,(stype)
        jp spawnobj
; HL = 4 tipos: elige uno en stype; B = su ancho
pickobj: call rnd
        and 3
        call tabidx
        ld (stype),a
        add a,a
        add a,a
        add a,a
        ld hl,objt
        call tabidx
        ld b,a
        ret
; H = tabla de bordes: E el menor y D el mayor en las 24 filas nuevas
edge3:  ld a,(top)
        add a,NEWY
        ld l,a
        ld d,(hl)
        ld e,d
        ld c,3
ed1:    ld a,l
        add a,8
        ld l,a
        ld a,(hl)
        cp d
        jr c,ed2
        ld d,a
ed2:    cp e
        jr nc,ed3
        ld e,a
ed3:    dec c
        jr nz,ed1
        ret
; A = al azar entre 0 y A
rndto:  inc a
        ld e,a
        call rnd
        and 15
rt1:    sub e
        jr nc,rt1
        add a,e
        ret

; Cada 16 lineas: puntos por distancia, paisaje, latas y peligros
tick:   ld a,(scrol)
        ld hl,acc16
        add a,(hl)
        ld (hl),a
        sub 16
        ret c
        ld (hl),a
        ld hl,scot              ; 10 puntos cada 64 lineas
        dec (hl)
        jr nz,tk1
        ld (hl),4
        ld hl,digits+4
        ld a,1
        call addsc
tk1:    ld hl,sctim
        dec (hl)
        jr nz,tk2
        ld (hl),2
        call scenery
tk2:    ld a,(finon)
        or a
        ret nz
        ld hl,cantim
        dec (hl)
        jr nz,tk3
        call rnd
        and 31
        add a,70
        ld (cantim),a
        ld a,OCAN
        jr onroad
tk3:    ld hl,haztim
        dec (hl)
        ret nz
        call rnd
        and 15
        ld c,a
        ld a,(phaz)
        add a,c
        ld (hl),a
        ld a,(phzk)
        ld c,a
        call rnd
        cp c
        ld a,OPUD
        jr c,onroad
        ld a,OBAR
; Cosa A en el centro de un carril al azar
onroad: push af
        call rndlane
        ld c,a
        ld a,(roadl+1)
        add a,c
        add a,4
        call div8
        ld c,a
        pop af
        push af
        call spawnobj
        pop bc
        ret c
        ld a,b
        cp OBAR
        ret nz
        ld a,(ix+1)             ; valla: el trafico la esquiva
        add a,a
        add a,a
        add a,a
        ld (barx),a
        ld a,NEWY
        ld (bary),a
        ld (baron),a
        ret

; A = distancia al borde de un carril al azar (10, 40 o 70)
rndlane: ld a,(roadw)
        cp 88
        jr c,rl2
rl1:    call rnd
        and 3
        jr z,rl1
        dec a
rl3:    ld b,a
        add a,a
        add a,a
        add a,a
        add a,a
        sub b
        add a,a                 ; x 30
        add a,10
        ret
rl2:    call rnd
        and 1
        jr rl3

; ---------------------------------------------------------------------
;  Tu coche
; ---------------------------------------------------------------------
player: ld a,(keys)
        ld c,a
        ld hl,(fuel)
        ld a,h
        or l
        jr nz,pl1
        res 2,c                 ; sin gasolina no se acelera
pl1:    ld a,(speed)
        bit 3,c
        jr nz,pl4
        bit 2,c
        jr z,pl3
        cp 110                  ; acelera, menos cuanto mas corre
        jr nc,pl2
        inc a
pl2:    inc a
        cp MAXSPD
        jr c,pl5
        ld a,MAXSPD
        jr pl5
pl3:    sub 2                   ; levanta el pie
        jr nc,pl5
        xor a
        jr pl5
pl4:    sub 6                   ; frena
        jr nc,pl5
        xor a
pl5:    ld (speed),a
        ld b,a
        ld a,(verge)            ; por la cuneta se pierde velocidad
        or a
        jr z,pl6
        ld a,b
        cp 70
        jr c,pl6
        sub 5
        ld (speed),a
        ld b,a
pl6:    ld a,(sfrac)            ; lineas que avanza en esta imagen
        add a,b
        ld d,a
        and 31
        ld (sfrac),a
        ld a,d
        rlca
        rlca
        rlca
        and 7
        ld (scrol),a
        ld hl,skid              ; patinando no obedece al volante
        ld a,(hl)
        or a
        jr z,pl7
        dec (hl)
        ld a,(skdir)
        ld (vx),a
        jr pl12
pl7:    ld e,0                  ; E = velocidad de lado que pides
        ld d,5
        ld a,b
        cp 200
        jr nc,pl8
        dec d
        cp 80
        jr nc,pl8
        ld d,2
        cp 12
        jr nc,pl8
        ld d,0
pl8:    bit 0,c
        jr z,pl9
        ld a,e
        sub d
        ld e,a
pl9:    bit 1,c
        jr z,pl10
        ld a,e
        add a,d
        ld e,a
pl10:   ld hl,vx                ; y el coche se va acercando a ella
        call vstep
        call vstep
pl12:   ld a,(vx)
        ld hl,CARS+2
        add a,(hl)
        ld (hl),a
        ret
vstep:  ld a,(hl)
        cp e
        ret z
        sub e
        jp m,vst1
        dec (hl)
        ret
vst1:   inc (hl)
        ret

; Con la carretera ya movida: cuneta, barrera y agua
verges: xor a
        ld (verge),a
        ld a,(top)
        add a,PY+12
        ld l,a
        ld h,LEFT/256
        ld b,(hl)               ; B, C = bordes a la altura del coche
        inc h
        ld c,(hl)
        ld hl,CARS+2
        ld a,(hl)               ; cerca de un borde? (para dibujarlo)
        sub 10
        cp b
        ld a,1
        jr c,vg0
        ld a,(hl)
        add a,26
        cp c
        ld a,0
        jr c,vg0
        inc a
vg0:    ld (edge),a
        ld a,(hl)
        cp b
        jr nc,vg1
        ld (verge),a
        ld a,b                  ; no deja salir mas de 10 pixeles, ni
        cp 20                   ; acercarse tanto a 0 que x de la vuelta
        jr nc,vg3
        ld a,20
vg3:    sub 10
        cp (hl)
        jr c,vg2
        ld (hl),a
        xor a
        ld (vx),a
        ret
vg1:    add a,16
        cp c
        ret c
        ret z
        ld (verge),a
        ld a,c
        sub 6
        cp (hl)
        jr nc,vg2
        ld (hl),a
        xor a
        ld (vx),a
        ld a,(pflg)             ; a la derecha hay agua: al mar
        or a
        ret z
        ld a,2
        ld (crashf),a
vg2:    ret

; ---------------------------------------------------------------------
;  Trafico
; ---------------------------------------------------------------------
trafic: ld ix,CARS+CSZ
        ld b,NCARS-1
tr1:    push bc
        ld a,(ix+0)
        or a
        call nz,trcar
        ld de,CSZ
        add ix,de
        pop bc
        djnz tr1
        ret

trcar:  ld a,(ix+5)             ; avanza lo suyo y baja lo tuyo
        add a,(ix+4)
        ld b,a
        and 31
        ld (ix+5),a
        ld a,b
        rlca
        rlca
        rlca
        and 7
        ld b,a
        ld a,(scrol)
        sub b
        add a,(ix+3)
        ld (ix+3),a
        cp VIS+4
        jr c,tc1
        cp NEWY-4
        jr nc,tc1
        ld (ix+0),0             ; se fue: si por abajo, adelantado
        cp 190
        ret nc
        ld hl,digits+4
        ld a,5
        jp addsc
tc1:    ld a,(ix+3)             ; D = su fila desde arriba del todo
        add a,40
        ld d,a
        ld e,(ix+15)            ; E = velocidad que quiere
        ld hl,CARS
        ld b,NCARS
tc2:    ld a,(hl)
        or a
        jr z,tc3
        push hl
        inc hl
        inc hl
        ld c,(hl)               ; x del otro
        inc hl
        ld a,(hl)
        add a,40
        sub d                   ; el otro va delante y cerca?
        neg
        jr z,tc4
        cp 44
        jr nc,tc4
        ld a,c
        sub (ix+2)
        call absa
        cp 18
        jr nc,tc4
        inc hl                  ; va detras de el, algo mas despacio
        ld a,(hl)
        sub 4
        jr nc,tc5
        xor a
tc5:    cp e
        jr nc,tc4
        ld e,a
tc4:    pop hl
tc3:    push de
        ld de,CSZ
        add hl,de
        pop de
        djnz tc2
        ld a,(ix+4)             ; frena o recupera
        cp e
        jr z,tc7
        jr c,tc6
        sub 4
        jr nc,tc8
        xor a
        jr tc8
tc6:    inc a
tc8:    ld (ix+4),a
tc7:    ld a,(baron)            ; valla delante: al otro carril
        or a
        jr z,tc9
        ld a,(bary)
        add a,40
        sub d
        neg
        cp 90
        jr nc,tc9
        ld a,(barx)
        sub (ix+2)
        call absa
        cp 22
        jr nc,tc9
        ld a,(ix+7)
        cp (ix+6)
        jr nz,tc9
        sub 30
        jr nc,tc10
        add a,60
tc10:   ld (ix+7),a
tc9:    dec (ix+13)             ; ganas de cambiar de carril
        call z,think
        ld a,(top)              ; sitio en la carretera a su altura
        add a,(ix+3)
        add a,12
        ld l,a
        ld h,LEFT/256
        ld b,(hl)
        inc h
        ld a,(hl)
        sub b
        sub 23
        ld c,a                  ; C = primera distancia que no cabe
        ld a,(ix+7)
        cp c
        jr c,tc11
        sub 30                  ; la carretera se estrecha
        jr c,tc11
        ld (ix+7),a
tc11:   ld a,(ix+6)
        cp (ix+7)
        jr z,tc13
        jr c,tc12
        dec a
        dec a
tc12:   inc a
tc13:   cp c
        jr c,tc14
        ld a,c
        dec a
tc14:   ld (ix+6),a
        add a,b
        ld (ix+2),a
        ret

; Cambia de carril? Los camiones no; los demas, segun la fase
think:  call rnd
        and 31
        add a,20
        ld (ix+13),a
        ld a,(ix+1)
        cp 3
        ret z
        ld a,(pagg)
        ld c,a
        call rnd
        cp c
        ret nc
        ld a,(ix+3)             ; nunca justo encima de ti
        add a,40
        cp PY+40-34
        jr c,th0
        cp PY+40+30
        ret c
th0:    call rnd
        rrca
        ld a,(ix+7)
        jr c,th1
        sub 30
        ret c
        jr th2
th1:    add a,30
        cp 80
        ret nc
th2:    ld c,a                  ; el otro carril tiene que estar libre
        ld hl,CARS+CSZ
        ld b,NCARS-1
th3:    push hl
        ld a,(hl)
        or a
        jr z,th4
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        sub (ix+3)
        call absa
        cp 40
        jr nc,th4
        inc hl
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        cp c
        jr nz,th4
        pop hl
        ret
th4:    pop hl
        ld de,CSZ
        add hl,de
        djnz th3
        ld (ix+7),c
        ret

; Un coche nuevo por arriba
spawntr: ld hl,trtim
        dec (hl)
        ret nz
        ld (hl),3               ; si ahora no puede, pronto otra vez
        ld a,(finon)
        or a
        ret nz
        ld a,(pmax)
        ld b,a
        ld c,0
        ld hl,CARS+CSZ
        ld de,CSZ
sp1:    ld a,(hl)
        or a
        jr nz,sp2
        ld (spslot),hl
        inc c
        jr sp3
sp2:    push hl                 ; deja sitio para pasar entre ellos
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        pop hl
        add a,40
        cp 64
        ret c
sp3:    add hl,de
        djnz sp1
        ld a,c
        or a
        ret z
        call rnd                ; velocidad, siempre menor que la tuya
        and 31
        ld c,a
        ld a,(ptsp)
        add a,c
        ld c,a
        ld a,(speed)
        sub 10
        ret c
        cp c
        ret c
        ld ix,(spslot)
        ld (ix+4),c
        ld (ix+15),c
        call rndlane
        ld (ix+6),a
        ld (ix+7),a
        ld (ix+3),NEWY
        ld (ix+5),0
        ld (ix+10),0
        ld (ix+13),30
        call rnd
        and 7
        ld hl,typet
        call tabidx
        ld (ix+1),a
        ld (ix+9),24
        cp 3
        jr nz,sp4
        ld (ix+9),32
sp4:    call rnd
        and 7
        ld hl,colort
        call tabidx
        ld (ix+8),a
        ld a,(roadl+1)
        add a,(ix+6)
        ld (ix+2),a
        ld (ix+0),1
        ld a,(ptpe)
        ld c,a
        call rnd
        and 15
        add a,c
        ld (trtim),a
        ret

; ---------------------------------------------------------------------
;  Choques
; ---------------------------------------------------------------------
; Con otro coche: de lado, un empujon; de frente, accidente
hits:   ld ix,CARS+CSZ
        ld b,NCARS-1
ht1:    push bc
        ld a,(ix+0)
        or a
        call nz,hitcar
        ld de,CSZ
        add ix,de
        pop bc
        djnz ht1
        ld ix,OBJS
        ld b,NOBJ
ht2:    push bc
        ld a,(ix+0)
        or a
        jr z,ht3
        ld a,(ix+6)
        or a
        call nz,hitobj
ht3:    ld de,OSZ
        add ix,de
        pop bc
        djnz ht2
        ret

; Acarreo si las filas de algo con y = A y alto C tocan tu coche
rowhit: add a,40
        cp PY+40+22
        ret nc
        add a,c
        sub 2
        cp PY+40+1
        ccf
        ret

hitcar: ld a,(ix+3)
        ld c,(ix+9)
        call rowhit
        ret nc
        ld a,(CARS+2)
        sub (ix+2)
        ld c,a
        call absa
        cp 14
        ret nc
        cp 9
        jr nc,hc1
        ld a,(ix+3)             ; si te alcanza por detras, frena el
        cp PY+12
        jr c,hc0
        cp NEWY
        jr nc,hc0
        ld (ix+4),0
        ret
hc0:    ld a,1
        ld (crashf),a
        ret
hc1:    ld b,5                  ; te aparta hacia tu lado
        bit 7,c
        jr z,hc2
        ld b,-5
hc2:    ld a,b
        ld (skdir),a
        ld (vx),a
        ld hl,CARS+2
        add a,(hl)
        ld (hl),a
        ld a,3
        ld (skid),a
        ld a,(speed)
        sub 12
        jr c,hc3
        ld (speed),a
hc3:    ld b,10
        jp noise

hitobj: ld a,(ix+2)
        ld c,(ix+4)
        call rowhit
        ret nc
        ld a,(ix+1)
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,(CARS+2)
        sub c
        call absa
        cp 13
        ret nc
        ld a,(ix+6)
        dec a
        jr z,hitcan
        dec a
        jr z,hitpud
        ld a,1                  ; valla
        ld (crashf),a
        ret
hitcan: call eraseobj
        ld a,(fuel+1)
        add a,56
        jr nc,hn1
        ld a,255
hn1:    ld (fuel+1),a
        ld hl,digits+3
        ld a,1
        call addsc
        ld hl,mcan
        jp melody
hitpud: ld a,(skid)             ; charco: patina hacia un lado
        or a
        ret nz
        ld a,(speed)
        cp 60
        ret c
        ld a,12
        ld (skid),a
        call rnd
        rrca
        ld a,3
        jr c,hp1
        ld a,-3
hp1:    ld (skdir),a
        ld bc,20*256+60
        jp tone

; El reloj: cuenta interrupciones, para que sea tiempo de verdad
timeupd: ld hl,tfrac
        ld a,(elaps)
        add a,(hl)
tu1:    ld (hl),a
        sub 50
        ret c
        push af
        ld hl,secs
        ld a,(hl)
        or a
        jr z,tu2
        dec (hl)
        call hudtime
        ld a,(secs)             ; los diez ultimos segundos, con pitido
        cp 10
        ld bc,16*256+50
        call c,tone
tu2:    pop af
        ld hl,tfrac
        jr tu1

; La gasolina baja siempre
fuelupd: ld a,(pfue)
        ld e,a
        ld d,0
        ld hl,(fuel)
        or a
        sbc hl,de
        jr nc,fu1
        ld hl,0
fu1:    ld (fuel),hl
        ret

; Sonido del motor: semiperiodo en parejas de lineas
engine: ld a,(verge)
        or a
        jr z,en1
        call rnd
        and 7
        add a,3
        jr en2
en1:    ld a,(speed)
        call div8
        srl a
        ld b,a
        ld a,20
        sub b
en2:    ld (engper),a
        ret

; ---------------------------------------------------------------------
;  Salpicadero
; ---------------------------------------------------------------------
; HL = cifra, A = cantidad (0-9): suma a los puntos
addsc:  add a,(hl)
        cp '9'+1
        jr c,as1
        sub 10
        ld (hl),a
        dec hl
        ld a,1
        jr addsc
as1:    ld (hl),a
        ld a,1
        ld (scdirty),a
        ret

; Una parte en cada imagen, para repartir el trabajo
hudupd: ld hl,hudn
        inc (hl)
        ld a,(hl)
        and 3
        jr z,hudspd
        dec a
        jp z,hudfuel
        dec a
        jp z,hudprog
        ld a,(scdirty)
        or a
        ret z
hudsc:  xor a
        ld (scdirty),a
        ld hl,digits
        ld bc,2*256+25
        jp prints

hudspd: ld a,(speed)            ; km/h = velocidad * 3/4
        srl a
        ld b,a
        srl a
        add a,b
        ld d,'0'-1
hs1:    inc d
        sub 100
        jr nc,hs1
        add a,100
        ld e,'0'-1
hs2:    inc e
        sub 10
        jr nc,hs2
        add a,10+'0'
        ld l,a
        ld h,e
        ld a,d
        ld bc,11*256+26
        call printdbl
        ld a,h
        call printdbl
        ld a,l
        jp printdbl

; Segundos que quedan, en rojo si son menos de 10
hudtime: ld a,(secs)
        ld d,'0'-1
hm1:    inc d
        sub 10
        jr nc,hm1
        add a,10+'0'
        ld l,a
        ld a,d
        ld bc,19*256+27
        call printdbl
        ld a,l
        call printdbl
        ld a,(secs)
        cp 10
        ld a,$42
        jr c,hm2
        ld a,$45
hm2:    ld hl,$5A7B             ; filas 19 y 20, columna 27
        ld (hl),a
        inc l
        ld (hl),a
        ld hl,$5A9B
        ld (hl),a
        inc l
        ld (hl),a
        ret

; Barra de 64 pixeles
hudfuel: ld a,(fuel+1)
        srl a
        srl a
        ld d,a
        ld hl,$5018             ; fila 16, columna 24
        ld b,8
hf1:    ld a,d
        sub 8
        ld c,$FF
        jr nc,hf2
        ld a,d
        call emask
        cpl
        ld c,a
        xor a
hf2:    ld d,a
        push hl
        ld e,7
hf3:    ld (hl),c
        inc h
        dec e
        jr nz,hf3
        pop hl
        inc l
        djnz hf1
        ld a,(fuel+1)           ; avisa cuando queda poca
        cp 56
        ret nc
        ld a,(hudn)
        and 12
        ret nz
        ld bc,12*256+90
        jp tone

; Tu avance hacia la meta
hudprog: ld hl,(prog)
        ld de,(pstep)
        or a
        sbc hl,de
        ret c
        ld (prog),hl
        ld a,(progc)
        cp 22
        ret nc
        ld b,PROW
        ld c,a
        ld a,'-'
        call printat
        ld a,c
        ld (progc),a
        ld a,128+18
        jp printat

drawhud: ld hl,$4000
        ld de,$4001
        ld bc,6143
        ld (hl),0
        ldir
        ld hl,$5800
        ld de,$5801
        ld bc,767
        ld (hl),HUDAT
        ldir
        ld hl,hudtxt            ; fila, columna, atributo, texto
dh1:    ld a,(hl)
        cp 255
        jr z,dh2
        ld b,a
        inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        push bc
        ld e,8
        call fillattr
        pop bc
        pop hl
        call prints
        inc hl
        jr dh1
dh2:    ld a,(phase)
        add a,'1'
        ld bc,7*256+30
        call printat
        ld hl,(pname)
        ld bc,8*256+25
        call prints
        ld hl,(hiscore)
        ld de,numbuf
        call num5
        ld hl,numbuf+5
        ld (hl),'0'
        inc hl
        ld (hl),0
        ld hl,numbuf
        ld bc,5*256+25
        call prints
        call hudsc
        ld bc,11*256+26
        ld e,3
        ld a,$44
        call fillattr
        ld bc,12*256+26
        ld e,3
        ld a,$44
        call fillattr
        ld hl,$5A18             ; barra: roja, amarilla y verde
        ld de,fuelat
        ld b,8
dh3:    ld a,(de)
        ld (hl),a
        inc de
        inc hl
        djnz dh3
        ld bc,PROW*256
        ld e,23
        ld a,$42
        call fillattr
        ld bc,PROW*256
        ld a,128+18
        call printat
        ld b,22
dh4:    ld a,'.'
        push bc
        ld b,PROW
        call printat
        ld a,c
        pop bc
        ld c,a
        djnz dh4
        ld bc,PROW*256+23
        call scraddr
        ld de,gflag
        ld b,8
dh5:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz dh5
        call hudspd
        call hudtime
        call drawlives
        jp hudfuel

; HL = texto: cartel en el centro de la carretera, en la fila B
banner: push hl
        push bc
        dec b
        ld c,2
        ld a,3
bn1:    push af
        push bc
        ld e,20
        ld a,HUDAT
        call fillattr
        pop bc
        push bc
        ld d,20
bn2:    ld a,' '
        call printat
        dec d
        jr nz,bn2
        pop bc
        inc b
        pop af
        dec a
        jr nz,bn1
        pop bc
        pop hl
        push hl                 ; centrado
        ld c,24
bn3:    ld a,(hl)
        inc hl
        or a
        jr z,bn4
        dec c
        jr bn3
bn4:    srl c
        pop hl
        jp prints

; ---------------------------------------------------------------------
;  Partida
; ---------------------------------------------------------------------
game:   ld a,r                  ; el azar depende de cuando se empieza
        ld l,a
        ld a,(23672)
        ld h,a
        or l
        jr nz,su1
        inc l
su1:    ld (rseed),hl
        ld hl,digits
        ld b,6
gm1:    ld (hl),'0'
        inc hl
        djnz gm1
        ld (hl),0
        xor a
        ld (phase),a
        ld (lap),a
        ld a,3
        ld (lives),a
gm2:    call setphase
        call showphase
        call playph
        or a
        jr z,gm3
        dec a                   ; sin tiempo o sin gasolina: una vida
        jr nz,gend              ; menos y a repetir la fase
        call loselife
        jr nz,gm2
        jr gend
gm3:    call phaseend
        ld hl,phase
        inc (hl)
        ld a,(hl)
        cp 6
        jr c,gm2
        ld (hl),0               ; otra vuelta, mas dificil
        ld hl,lap
        ld a,(hl)
        cp 4
        jr nc,gm2
        inc (hl)
        jr gm2
gend:   xor a
        out ($FE),a
ge1:    ld a,$7F                ; espera a que se suelte ESPACIO: si no,
        in a,($FE)              ; BASIC lo tomaria por BREAK
        rra
        jr nc,ge1
        ld hl,0                 ; puntos / 10 en BC
        ld de,digits
        ld b,5
ge2:    push de
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl
        pop de
        ld a,(de)
        inc de
        sub '0'
        add a,l
        ld l,a
        jr nc,ge3
        inc h
ge3:    djnz ge2
        ld b,h
        ld c,l
        ret

; Prepara la fase: carretera recta con la linea de salida
setphase: ld a,(phase)
        ld hl,phases
        ld de,PHSZ
        or a
        jr z,st2
        ld b,a
st1:    add hl,de
        djnz st1
st2:    ld de,ph
        ld bc,PHSZ
        ldir
        ld a,(lap)              ; cada vuelta: mas gasto, trafico mas lento y
                                ; mas junto, menos tiempo
        or a
        jr z,st4
        ld b,a
st3:    ld hl,pfue
        inc (hl)
        inc (hl)
        inc (hl)
        ld hl,ptsp
        ld a,(hl)
        sub 6
        ld (hl),a
        ld hl,ptpe
        ld a,(hl)
        sub 3
        ld (hl),a
        ld hl,secs
        ld a,(hl)
        sub 4
        ld (hl),a
        djnz st3
st4:    ld hl,vclear            ; variables de la fase a cero
        ld de,vclear+1
        ld bc,vclend-vclear-1
        ld (hl),0
        ldir
        ld hl,LSTR              ; tiras de atributos
        ld a,(pgl)
        ld b,11
        call strip
        and $F8
        ld b,2
        call strip
        ld a,ROADAT
        ld b,11
        call strip
        ld hl,RSTR
        ld b,11
        call strip
        ld a,(pgr)
        and $F8
        ld b,2
        call strip
        ld a,(pgr)
        ld b,11
        call strip
        ld hl,40*256
        ld (roadl),hl
        ld a,96
        ld (roadw),a
        ld (tgtw),a
        ld a,128
        ld (curs),a
        ld (tgts),a
        ld a,$FF
        ld (fuel+1),a
        ld de,22                ; avance por celda: longitud / 22
        ld hl,(plen)
        ld bc,0
st5:    or a
        sbc hl,de
        jr c,st6
        inc bc
        jr st5
st6:    ld (pstep),bc
        ld a,16                 ; llena el anillo de carretera recta
        ld (scrol),a
        ld b,16
st7:    push bc
        ld a,b
        cp 9
        jr nz,st8
        ld a,8
        ld (finst),a
st8:    ld hl,(plen)            ; (la meta aun no cuenta)
        ld (glines),hl
        ld b,16
st9:    push bc
        ld a,200
        ld (seglen),a
        call genline
        pop bc
        djnz st9
        call objmov
        call scenery
        pop bc
        djnz st7
        ld hl,(plen)
        ld (glines),hl
        ld a,60
        ld (seglen),a
        xor a
        ld (scrol),a
        ld a,4
        ld (scot),a
        ld a,2
        ld (sctim),a
        ld a,60
        ld (cantim),a
        ld a,30
        ld (haztim),a
        ld a,40
        ld (trtim),a
        ld a,20
        ld (engper),a
        ld hl,CARS              ; tu coche, en el carril del centro
        ld (hl),1
        ld a,80
        ld (CARS+2),a
        ld a,PY
        ld (CARS+3),a
        ld a,PLAT
        ld (CARS+8),a
        ld a,24
        ld (CARS+9),a
        ret

strip:  ld (hl),a
        inc hl
        djnz strip
        ret

showphase: call drawhud
        call drawall
        call attrs
        call blitq
        ld hl,txtfase           ; FASE n
        ld de,numbuf
        ld bc,5
        ldir
        ld a,(phase)
        add a,'1'
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld hl,numbuf
        ld b,6
        call banner
        ld hl,(pname)
        ld b,8
        call banner
        ld b,60
        call waitn
        call semaf
        ld a,(23672)
        ld (lastf),a
        ret

; Semaforo: tres pitidos y verde
semaf:  ld b,3
sm1:    push bc
        ld bc,11*256+10
        ld e,4
        ld a,$52
        call fillattr
        ld bc,90*256+120
        call tone
        ld b,10
        call waitn
        ld bc,11*256+10
        ld e,4
        ld a,$02
        call fillattr
        ld b,20
        call waitn
        pop bc
        djnz sm1
        ld bc,11*256+10
        ld e,4
        ld a,$64
        call fillattr
        ld bc,200*256+60
        jp tone

; Copia sin ruido de motor
blitq:  ld a,(engper)
        push af
        xor a
        ld (engper),a
        call blit
        pop af
        ld (engper),a
        ret

; Devuelve A = 0 si llega a la meta, 1 sin gasolina o sin tiempo, 2 si
; abandona o se queda sin vidas
playph: call vsync
        call blit
        ld hl,loops
        inc (hl)
        call hudupd
        ld a,(crashf)
        or a
        jr z,pp5
        call crash
        ld a,2
        ret z
pp5:    ld a,(finon)            ; ha cruzado la meta?
        or a
        jr z,pp1
        ld a,(finy)
        cp PY+16
        jr c,pp1
        cp NEWY-10
        jr nc,pp1
        xor a
        ret
pp1:    call timeupd            ; se acabo el tiempo?
        ld hl,txtnot
        ld a,(secs)
        or a
        jr z,pp4
        ld hl,(fuel)            ; parado y sin gasolina
        ld a,h
        or l
        jr nz,pp2
        ld a,(speed)
        or a
        jr nz,pp2
        call hudspd
        ld hl,txtnof
pp4:    ld b,8
        call banner
        ld hl,mover
        call melody
        ld b,100
        call waitn
        ld a,1
        ret
pp2:    call readkeys
        bit 6,a
        jr z,pp3
        ld a,2
        ret
pp3:    bit 7,a
        call nz,pause
        call restall
        call player
        call newlns
        ld a,(scrol)
        ld e,a
        ld d,0
        ld hl,(prog)
        add hl,de
        ld (prog),hl
        call objmov
        call tick
        call verges
        call trafic
        call spawntr
        call hits
        call fuelupd
        call engine
        call drawall
        call attrs
        jp playph

pause:  ld hl,txtpau
        ld b,8
        call banner
pz1:    call readkeys
        bit 7,a
        jr nz,pz1
pz2:    call readkeys
        bit 7,a
        jr z,pz2
pz3:    call readkeys
        bit 7,a
        jr nz,pz3
        ld a,(23672)            ; la pausa no gasta tiempo
        ld (lastf),a
        ret

; Una vida menos; Z si era la ultima
loselife: ld hl,lives
        dec (hl)
drawlives: ld bc,23*256+26
dl1:    ld a,c                  ; un coche pequeno por vida
        sub 26
        rrca
        ld hl,lives
        cp (hl)
        ld a,128+18
        jr c,dl2
        ld a,' '
dl2:    call printat
        inc c
        ld a,c
        cp 32
        jr nz,dl1
        ld a,(lives)
        or a
        ret

; Accidente: explosion (o chapuzon), una vida menos y a empezar parado,
; en el centro y sin nadie alrededor. Z si no quedan vidas
crash:  ld b,26
cr1:    push bc
        ld a,(CARS+2)
        call div8
        add a,FCOL
        ld c,a
        ld de,gexpl
        ld b,PY/8+FROW
        ld a,3
cr2:    push af
        push bc
        ld a,3
cr3:    push af
        push bc
        call scraddr
        ld b,8
cr4:    call rnd                ; trozos al azar del dibujo
        ld c,a
        call rnd
        or c
        ld c,a
        ld a,(de)
        and c
        ld c,a
        ld a,(crashf)
        cp 2
        ld a,c
        jr z,cr6                ; gotas blancas en el agua
        cpl
cr6:    ld (hl),a
        inc de
        inc h
        djnz cr4
        pop bc
        push bc
        call attraddr
        ld a,(crashf)
        cp 2
        ld a,$6F
        jr z,cr7
        call rnd
        and 4
        add a,2                 ; rojo o amarillo
        add a,a
        add a,a
        add a,a
        or $40
cr7:    ld (hl),a
        pop bc
        inc c
        pop af
        dec a
        jr nz,cr3
        pop bc
        inc b
        pop af
        dec a
        jr nz,cr2
        ld b,120
        call noise
        halt
        pop bc
        djnz cr1
        call restall
        ld hl,CARS+CSZ          ; fuera el trafico
        ld de,CSZ
        ld b,NCARS-1
cr8:    ld (hl),0
        add hl,de
        djnz cr8
        ld ix,OBJS              ; y los peligros
        ld b,NOBJ
cr9:    push bc
        ld a,(ix+0)
        or a
        jr z,cr10
        ld a,(ix+6)
        cp 2
        call nc,eraseobj
cr10:   ld de,OSZ
        add ix,de
        pop bc
        djnz cr9
        xor a
        ld (baron),a
        ld (crashf),a
        ld (speed),a
        ld (vx),a
        ld (skid),a
        ld (verge),a
        ld (scrol),a
        ld a,30
        ld (trtim),a
        ld a,(top)
        add a,PY+12
        ld l,a
        ld h,LEFT/256
        ld b,(hl)
        inc h
        ld a,(hl)
        sub b
        srl a
        add a,b
        sub 8
        ld (CARS+2),a
        jp loselife

; Meta: los segundos (100 puntos cada uno) y la gasolina que quedan se
; cambian por puntos
phaseend: ld hl,txtmeta
        ld a,(phase)
        cp 5
        jr nz,pe1
        ld hl,txtfin
pe1:    ld b,6
        call banner
        ld hl,mwin
        call melody
        ld hl,txtbot
        ld b,9
        call banner
pe5:    ld hl,secs
        ld a,(hl)
        or a
        jr z,pe6
        dec (hl)
        ld hl,digits+3
        ld a,1
        call addsc
        call hudsc
        call hudtime
        ld bc,12*256+30
        call tone
        halt
        halt
        jr pe5
pe6:    ld b,25
        call waitn
        ld hl,txtbon
        ld b,9
        call banner
pe2:    ld a,(fuel+1)
        sub 6
        jr c,pe3
        ld (fuel+1),a
        ld hl,digits+4
        ld a,5
        call addsc
        call hudsc
        call hudfuel
        ld bc,10*256+40
        call tone
        halt
        jr pe2
pe3:    ld a,(phase)            ; 5000 mas por acabar la vuelta entera
        cp 5
        jr nz,pe4
        ld hl,digits+2
        ld a,5
        call addsc
        call hudsc
pe4:    ld b,60
        jp waitn

; ---------------------------------------------------------------------
;  Datos
; ---------------------------------------------------------------------
emaskt: db $FF,$7F,$3F,$1F,$0F,$07,$03,$01
dasht:  db $3F,$9F,$CF,$E7,$F3,$F9,$FC,$FE
p10t:   dw 10000,1000,100,10,1
typet:  db 1,1,1,2,2,2,3,3
colort: db $70,$68,$58,$78,$60,$70,$68,$58      ; papel de cada coche
fuelat: db $42,$42,$46,$46,$44,$44,$44,$44

; Cosas que se pueden poner
OTREE   EQU 0
OPINE   EQU 1
OBUSH   EQU 2
OROCK   EQU 3
OCACT   EQU 4
OPALM   EQU 5
OBOAT   EQU 6
OHOUSE  EQU 7
OBLDG   EQU 8
OCAN    EQU 9
OPUD    EQU 10
OBAR    EQU 11

; Cada fase es mas dificil que la anterior en todo: curvas, estrechez,
; trafico mas lento (se te echa encima antes), mas seguido y mas
; nervioso, mas peligros y con mas vallas, mas gasto y menos margen.
; Fase: nombre, atributos de la cuneta izquierda y derecha, motas
; izquierda y derecha, cuantas motas (de 256), curvas (de 4 en 4, hasta
; 120), carretera estrecha (de 256), velocidad del trafico, imagenes
; entre coches, cuantos coches a la vez, ganas de cambiar de carril,
; bloques de 16 lineas entre peligros, charcos (de 256; el resto son
; vallas), longitud en lineas, gasto, paisaje izquierdo y derecho,
; agua a la derecha, tinta del paisaje (255 la de cada cosa), segundos
; (hasta 99)
PHSZ    EQU 29
phases: dw nfase1
        db $20,$20,$08,$24,60,48,0,96,48,2,20,70,230
        dw 5000
        db 32,OTREE,OTREE,OBUSH,OHOUSE,OTREE,OTREE,OBUSH,OHOUSE,0,255,60
        dw nfase2
        db $70,$2F,$10,$3C,70,64,0,90,40,2,50,56,200
        dw 5600
        db 35,OPALM,OPALM,OBUSH,OHOUSE,OBOAT,OBOAT,OBOAT,OBOAT,1,255,66
        dw nfase3
        db $70,$70,$04,$28,50,80,30,84,34,3,90,44,170
        dw 6200
        db 38,OCACT,OCACT,OROCK,OROCK,OCACT,OROCK,OCACT,OCACT,0,255,70
        dw nfase4
        db $78,$78,$10,$02,40,96,50,78,28,3,130,34,140
        dw 6400
        db 41,OPINE,OPINE,OPINE,OROCK,OPINE,OPINE,OROCK,OPINE,0,255,74
        dw nfase5
        db $30,$30,$00,$00,0,108,70,72,23,3,170,26,110
        dw 6800
        db 44,OBLDG,OBLDG,OHOUSE,OTREE,OBLDG,OBLDG,OHOUSE,OBLDG,0,255,78
        dw nfase6
        db $0E,$0E,$10,$02,50,116,80,68,20,3,190,23,90
        dw 7400
        db 46,OPINE,OBLDG,OTREE,OHOUSE,OPINE,OBLDG,OTREE,OBLDG,0,6,92
nfase1: db "CAMPO",0
nfase2: db "COSTA",0
nfase3: db "DUNAS",0
nfase4: db "SIERRA",0
nfase5: db "CIUDAD",0
nfase6: db "NOCHE",0

; Cada cosa: ancho en celdas, alto, clase, tinta o atributo, dibujo
objt:   db 2,16,0,0
        dw gtree,0
        db 2,16,0,0
        dw gpine,0
        db 2,8,0,2
        dw gbush,0
        db 2,16,0,1
        dw grock,0
        db 2,16,0,0
        dw gcact,0
        db 2,16,0,0
        dw gpalm,0
        db 2,16,0,2
        dw gboat,0
        db 3,24,0,2
        dw ghouse,0
        db 3,24,0,1
        dw gbldg,0
        db 2,16,1,$58
        dw gcan,0
        db 2,16,2,$68
        dw gpuddle,0
        db 2,16,3,$70
        dw gbarr,0

; Textos del salpicadero: fila, columna, atributo, texto
hudtxt: db 0,8,$46,"RUTA 600",0
        db 1,24,$47," PUNTOS",0
        db 2,24,$46,0
        db 4,24,$47," RECORD",0
        db 5,24,$46,0
        db 7,24,$45," FASE",0
        db 8,24,$45,0
        db 10,24,$47,"  KM/H",0
        db 15,24,$47,"GASOLINA",0
        db 18,24,$47," TIEMPO",0
        db 22,24,$47," VIDAS",0
        db 23,24,$42,0
        db 255
txtfase: db "FASE "
txtnof: db "SIN GASOLINA",0
txtnot: db "SIN TIEMPO",0
txtpau: db "PAUSA",0
txtmeta: db "META!",0
txtfin: db "ENHORABUENA!",0
txtbot: db "BONUS DE TIEMPO",0
txtbon: db "BONUS DE GASOLINA",0

; Melodias: semiperiodo, ciclos
mcan:   db 60,12,45,16,30,20,0
mwin:   db 120,60,90,80,75,96,60,120,75,60,60,200,0
mover:  db 120,80,140,70,160,60,190,50,230,80,0

; Dibujos: cada 1 es un pixel del color de la cosa
gplay:
        db %00000111,%11100000
        db %00011111,%11111000
        db %00100111,%11100100
        db %00100111,%11100100
        db %01111111,%11111110
        db %10111111,%11111101
        db %10111111,%11111101
        db %10111111,%11111101
        db %10111111,%11111101
        db %00111100,%00111100
        db %00110000,%00001100
        db %00100000,%00000100
        db %00101111,%11110100
        db %00101111,%11110100
        db %00101111,%11110100
        db %00101111,%11110100
        db %00101111,%11110100
        db %00110000,%00001100
        db %10111100,%00111101
        db %10111111,%11111101
        db %10110111,%11101101
        db %10110111,%11101101
        db %00111111,%11111100
        db %00011111,%11111000
; Su silueta entera, para dibujarlo fuera del asfalto
gplsil:
        db %00001111,%11110000
        db %00111111,%11111100
        db %01111111,%11111110
        db %01111111,%11111110
        db %11111111,%11111111
        db %11111111,%11111111
        db %11111111,%11111111
        db %11111111,%11111111
        db %11111111,%11111111
        db %11111111,%11111111
        db %01111111,%11111110
        db %01111111,%11111110
        db %01111111,%11111110
        db %01111111,%11111110
        db %01111111,%11111110
        db %01111111,%11111110
        db %01111111,%11111110
        db %01111111,%11111110
        db %11111111,%11111111
        db %11111111,%11111111
        db %11111111,%11111111
        db %11111111,%11111111
        db %01111111,%11111110
        db %00111111,%11111100
gsedan:
        db %00111111,%11111100
        db %01100111,%11100110
        db %01111111,%11111110
        db %10100000,%00000101
        db %10101111,%11110101
        db %10101111,%11110101
        db %10111111,%11111101
        db %00111111,%11111100
        db %00100000,%00000100
        db %00100000,%00000100
        db %00011111,%11111000
        db %00101111,%11110100
        db %00101111,%11110100
        db %00101111,%11110100
        db %00101111,%11110100
        db %00011111,%11111000
        db %00100000,%00000100
        db %00100000,%00000100
        db %10111111,%11111101
        db %10111111,%11111101
        db %10111111,%11111101
        db %10111111,%11111101
        db %01100111,%11100110
        db %00111111,%11111100
gcoupe:
        db %00000011,%11000000
        db %00001111,%11110000
        db %00011111,%11111000
        db %00111011,%11011100
        db %10111011,%11011101
        db %10111011,%11011101
        db %10111011,%11011101
        db %00111011,%11011100
        db %00111111,%11111100
        db %00110000,%00001100
        db %00100000,%00000100
        db %00101111,%11110100
        db %00101110,%01110100
        db %00101110,%01110100
        db %00101111,%11110100
        db %00110000,%00001100
        db %10111000,%00011101
        db %10111111,%11111101
        db %10110000,%00001101
        db %10111111,%11111101
        db %00111111,%11111100
        db %01111111,%11111110
        db %01001111,%11110010
        db %00000000,%00000000
gtruck:
        db %00111111,%11111100
        db %01111111,%11111110
        db %01100000,%00000110
        db %01000000,%00000010
        db %01111111,%11111110
        db %10111111,%11111101
        db %10111111,%11111101
        db %00001111,%11110000
        db %01111111,%11111110
        db %01000000,%00000010
        db %01011111,%11111010
        db %01010000,%00001010
        db %01011111,%11111010
        db %01010000,%00001010
        db %01011111,%11111010
        db %01010000,%00001010
        db %01011111,%11111010
        db %01010000,%00001010
        db %01011111,%11111010
        db %01010000,%00001010
        db %01011111,%11111010
        db %01010000,%00001010
        db %01011111,%11111010
        db %01010000,%00001010
        db %01011111,%11111010
        db %01000000,%00000010
        db %01111111,%11111110
        db %10111111,%11111101
        db %10111111,%11111101
        db %01111111,%11111110
        db %01001111,%11110010
        db %00000000,%00000000
gmini:
        db %00111100
        db %01011010
        db %11111111
        db %01000010
        db %01111110
        db %01000010
        db %11111111
        db %00111100
gflag:
        db %11001100
        db %11001100
        db %00110011
        db %00110011
        db %11001100
        db %11001100
        db %00110011
        db %00110011
gcan:
        db %00000111,%11100000
        db %00000100,%00100110
        db %00000111,%11101100
        db %00011111,%11111100
        db %00111111,%11111100
        db %00110000,%00001100
        db %00110111,%11111000
        db %00110111,%11111000
        db %00110000,%00111000
        db %00110111,%11111000
        db %00110111,%11111000
        db %00110111,%11111000
        db %00111111,%11111100
        db %00111111,%11111100
        db %00111111,%11111100
        db %00000000,%00000000
gpuddle:
        db %00000000,%00000000
        db %00000111,%11000000
        db %00011110,%01111000
        db %00110000,%00001110
        db %01100011,%11000110
        db %11000110,%01100011
        db %10001100,%00000011
        db %10001000,%00110001
        db %11000000,%01100001
        db %01100100,%00000011
        db %00100111,%00000110
        db %00110001,%10011100
        db %00011100,%00010000
        db %00000111,%11110000
        db %00000000,%00000000
        db %00000000,%00000000
gbarr:
        db %00000000,%00000000
        db %11111111,%11111111
        db %11000110,%00110001
        db %10001100,%01100011
        db %00011000,%11000110
        db %00110001,%10001100
        db %01100011,%00011000
        db %11111111,%11111111
        db %00000000,%00000000
        db %00110000,%00001100
        db %00110000,%00001100
        db %00110000,%00001100
        db %00110000,%00001100
        db %01111000,%00011110
        db %11111111,%11111111
        db %00000000,%00000000
gtree:
        db %00000111,%11100000
        db %00011010,%10111000
        db %00101001,%01011100
        db %01010100,%10101110
        db %01101001,%01011110
        db %10100100,%10101111
        db %11010010,%01011111
        db %10100100,%10101111
        db %11010010,%01011111
        db %10101001,%00101111
        db %11010010,%10101111
        db %01101001,%01011110
        db %01110100,%10111110
        db %00111101,%01111100
        db %00011111,%11111000
        db %00000111,%11100000
gpine:
        db %00000001,%10000000
        db %00000011,%11000000
        db %00000110,%11100000
        db %00001100,%11110000
        db %00011110,%11111000
        db %00000011,%11100000
        db %00001101,%11110000
        db %00011001,%11111000
        db %00110011,%11111100
        db %01111101,%11111110
        db %00000111,%11110000
        db %00011001,%11111100
        db %00110011,%11111110
        db %01111110,%11111111
        db %00000001,%10000000
        db %00000001,%10000000
gbush:
        db %00011100,%00110000
        db %00101110,%01111000
        db %01110110,%11011100
        db %01101110,%11111100
        db %11101101,%11011110
        db %01111101,%11111110
        db %00111100,%11111100
        db %00000000,%11100000
grock:
        db %00000000,%00000000
        db %00000011,%11000000
        db %00001100,%01110000
        db %00010000,%00011000
        db %00100001,%00011100
        db %00100010,%00001110
        db %01000100,%00001110
        db %01000000,%00001111
        db %10000001,%00001111
        db %10000010,%00011111
        db %10000000,%00011111
        db %11000000,%01011111
        db %01100000,%11111100
        db %00111111,%11111000
        db %00000000,%00000000
        db %00000000,%00000000
gcact:
        db %00000011,%10000000
        db %00000101,%11000000
        db %00000101,%11000000
        db %00000101,%11001100
        db %01100101,%11010110
        db %10110101,%11010110
        db %10110101,%11010110
        db %10110101,%11111010
        db %10111101,%11111100
        db %01011101,%11110000
        db %00111101,%11000000
        db %00000101,%11000000
        db %00000101,%11000000
        db %00000101,%11000000
        db %00000101,%11000000
        db %00011111,%11111000
gpalm:
        db %00011100,%00111000
        db %00111110,%01111100
        db %01100111,%01100110
        db %01000011,%11000010
        db %00011111,%11110000
        db %01111011,%11011100
        db %11100110,%11100110
        db %11001100,%01110010
        db %10001001,%00110010
        db %00011001,%00010000
        db %00000001,%10000000
        db %00000000,%10000000
        db %00000000,%11000000
        db %00000000,%01000000
        db %00000001,%11110000
        db %00000000,%00000000
gboat:
        db %00000001,%00000000
        db %00000001,%10000000
        db %00000001,%11000000
        db %00000001,%11100000
        db %00000010,%11110000
        db %00000110,%11111000
        db %00001110,%11111100
        db %00011110,%11111110
        db %00111110,%00000000
        db %00000001,%00000000
        db %11111111,%11111111
        db %01111111,%11111110
        db %00111111,%11111100
        db %00011111,%11111000
        db %00000000,%00000000
        db %00000000,%00000000
ghouse:
        db %11111111,%11111111,%11111111
        db %10010010,%01001001,%00100101
        db %11111111,%11111111,%11111111
        db %11001001,%00100100,%10010011
        db %10111111,%11111111,%11111111
        db %10010010,%01001001,%00100101
        db %11111111,%11111111,%11111111
        db %11001001,%00100100,%10010011
        db %11111111,%11111111,%00001111
        db %10010010,%01001001,%01101101
        db %11111111,%11111111,%01101111
        db %11111111,%11111111,%11001111
        db %11111111,%11111111,%11111111
        db %00000000,%00000000,%00000000
        db %11111111,%11111111,%11111111
        db %10010010,%01001001,%00100101
        db %11111111,%11111111,%11111111
        db %11001001,%00100100,%10010011
        db %11111111,%11111111,%11111111
        db %10010010,%01001001,%00100101
        db %11111111,%11111111,%11111111
        db %11001001,%00100100,%10010011
        db %11111111,%11111111,%11111111
        db %00000000,%00000000,%00000000
gbldg:
        db %11111111,%11111111,%11111111
        db %10000000,%00000000,%00000001
        db %10111111,%11111111,%11111101
        db %10100100,%10011001,%00100101
        db %10100100,%10011001,%00100101
        db %10111111,%11111111,%11111101
        db %10100100,%10011001,%00100101
        db %10100100,%10011001,%00100101
        db %10111111,%11111111,%11111101
        db %10100100,%10011001,%00100101
        db %10100100,%10011001,%00100101
        db %10111111,%11111111,%11111101
        db %10100100,%10011001,%00100101
        db %10100100,%10011001,%00100101
        db %10111111,%11111111,%11111101
        db %10100100,%10011001,%00100101
        db %10100100,%10011001,%00100101
        db %10111111,%11111111,%11111101
        db %10100100,%10011001,%00100101
        db %10100100,%10011001,%00100101
        db %10111111,%11111111,%11111101
        db %10000000,%00000000,%00000001
        db %11111111,%11111111,%11111111
        db %00000000,%00000000,%00000000
; La explosion (9 celdas seguidas, por filas)
gexpl:  db $01,$20,$12,$0A,$47,$2F,$1F,$3F
        db $18,$99,$5A,$FF,$FF,$E7,$C3,$E7
        db $80,$04,$48,$50,$E2,$F4,$F8,$FC
        db $7F,$3F,$FE,$FC,$FC,$FE,$3F,$7F
        db $C3,$81,$00,$00,$00,$00,$81,$C3
        db $FE,$FC,$7F,$3F,$3F,$7F,$FC,$FE
        db $3F,$1F,$2F,$47,$0A,$12,$20,$01
        db $E7,$C3,$E7,$FF,$FF,$5A,$99,$18
        db $FC,$F8,$F4,$E2,$50,$48,$04,$80

; ---------------------------------------------------------------------
;  Variables
; ---------------------------------------------------------------------
rseed:  dw 1
tabp:   dw 0
shn:    db 0
shstep: db 0
lastf:  db 0
atp:    dw 0
blrows: db 0
bld:    db 0
spk:    db 0
engper: db 20
oattr:  db 0
oonly:  db 0
stype:  db 0
scolu:  db 0
spslot: dw 0
keys:   db 0
phase:  db 0
lap:    db 0
loops:  db 0
scdirty: db 0
hudn:   db 0
lives:  db 0
ph:                             ; la fase en curso (copia de phases)
pname:  dw 0
pgl:    db 0
pgr:    db 0
ptxl:   db 0
ptxr:   db 0
ptxp:   db 0
pcrv:   db 0
pnar:   db 0
ptsp:   db 0
ptpe:   db 0
pmax:   db 0
pagg:   db 0
phaz:   db 0
phzk:   db 0
plen:   dw 0
pfue:   db 0
pscl:   ds 4
pscr:   ds 4
pflg:   db 0
pink:   db 0
secs:   db 0                    ; empieza con los segundos de la fase
vclear:                         ; desde aqui, a cero en cada fase
top:    db 0
gidx:   db 0
grow:   dw 0
glines: dw 0
finst:  db 0
finon:  db 0
finy:   db 0
seglen: db 0
roadl:  dw 0
roadw:  db 0
tgtw:   db 0
curs:   db 0
tgts:   db 0
fillb:  db 0
scrol:  db 0
speed:  db 0
sfrac:  db 0
vx:     db 0
skid:   db 0
skdir:  db 0
verge:  db 0
tfrac:  db 0
elaps:  db 0
edge:   db 0
crashf: db 0
fuel:   dw 0
prog:   dw 0
pstep:  dw 0
progc:  db 0
acc16:  db 0
scot:   db 0
sctim:  db 0
cantim: db 0
haztim: db 0
trtim:  db 0
barx:   db 0
bary:   db 0
baron:  db 0
CARS:   ds 64
OBJS:   ds 80
vclend:
codeend:

1 REM TREASURE - (c) 1986 Javier Urrutia Martinez
2 REM            (c) 2026 Javier Urrutia Martinez Mejorada
3 REM @zxdev speed=3.0
4 DEF FN s$(x)=("0000"+STR$ x)(LEN STR$ x TO)
5 DIM w(5): DIM w$(5,10): FOR n=1 TO 5: READ w(n),w$(n): NEXT n
6 DATA 5000,"SPECTRUM",4550,"SPECTRUM",4150,"SPECTRUM",3850,"SPECTRUM",3400,"SPECTRUM"
10 FOR n=USR "a" TO USR "u"+7: READ a: POKE n,a: NEXT n
20 DATA 60,66,66,66,60,126,219,219,219,255,60,62,54,54,55,112
30 DATA 60,66,129,255,73,146,73,146,0,0,0,0,0,0,17,238
40 DATA 0,24,44,6,3,3,1,0,0,0,1,1,3,131,226,215
45 DATA 120,204,246,250,250,250,254,220,24,36,49,31,0,12,6,3,60,126,231,129,60,126,231,129,111,55,255,254,125,27,255,254
50 DATA 252,249,243,181,218,136,55,31,96,160,12,26,48,96,224,192,128,216,252,248,250,252,255,255,1,49,127,127,63,63,127,255,144,84,57,18,212,52,24,16,90,126,60,60,126,255,255,126
60 DATA 24,90,60,255,255,60,90,24
62 REM q mina pirata, r proa, s casco, t-u sol poniente
64 DATA 255,254,252,248,240,224,192,128,255,255,153,153,255,255,255,255
66 DATA 3,15,31,31,63,63,17,238,192,240,248,248,252,252,17,238
80 LET b$="\b\b": LET bx=4: LET cc=0
85 REM k$: que hay en cada atributo (0 libre, 1 roca/cielo, 2 bolsa, 3 peligro; 74 = mina)
86 LET k$="": FOR n=1 TO 8: LET k$=k$+"11111111111111111111111111111111": NEXT n: LET k$(9)="0": LET k$(16)="0": LET k$(79)="0": LET k$(15)="2": LET k$(12 TO 14)="333": LET k$(75)="3": LET k$(78)="4"
87 REM h(),v(): direccion de cada tecla: Q/A sube/baja, O/P izquierda/derecha, cursores 5-8 (con o sin CAPS SHIFT)
88 DIM h(256): DIM v(256): FOR n=0 TO 32 STEP 32: LET v(82+n)=-1: LET v(66+n)=1: LET h(80+n)=-1: LET h(81+n)=1: NEXT n: LET h(54)=-1: LET v(55)=1: LET v(56)=-1: LET h(57)=1: LET h(9)=-1: LET h(10)=1: LET v(11)=1: LET v(12)=-1
89 RANDOMIZE : GO TO 9000
90 REM nueva partida
95 LET sc=0: LET li=3: LET fa=1: LET nl=5000: GO SUB 7000
100 REM bucle principal: Q/A sube/baja, O/P izquierda/derecha, o cursores 5-8
110 LET c=CODE INKEY$+1: LET nx=kx+h(c): LET ny=ky+v(c): IF nx<>kx OR ny<>ky THEN IF nx>=0 AND nx+t<32 THEN GO SUB 1000
130 LET cc=(cc+1)*(cc<3): IF dd=0 THEN GO SUB 1500+200*(cc=0)+300*(cc=2 AND fa>1)
135 IF my THEN IF dd=0 THEN GO SUB 1900
137 IF dd=0 THEN IF cc=1 OR cc=3 THEN GO SUB 2700
140 IF dd THEN GO SUB 2100: IF li=0 THEN GO TO 3000
150 IF dv=6 THEN GO SUB 2500
160 GO TO 110
1000 REM mover buzo (k$ dice que hay en cada casilla destino)
1010 LET c$=k$(ATTR (ny,nx)+1)+k$(ATTR (ny+1,nx)+1)+k$(ATTR (ny+1,nx+t)+1): IF c$="000" THEN GO TO 1050
1020 IF c$(1)="3" OR c$(2)="3" OR c$(3)="3" THEN LET dd=1: RETURN
1030 IF c$(1)="1" OR c$(2)="1" OR c$(3)="1" THEN RETURN
1040 IF c$(1)="2" OR c$(2)="2" OR c$(3)="2" THEN GO TO 1100
1045 GO SUB 2800
1050 PRINT AT ky,kx;" ";AT ky+1,kx;" ";AT ky+1,kx+t;" ": LET kx=nx: LET ky=ny: LET an=1-an: PRINT INK 7;AT ky,kx;"\a";AT ky+1,kx;b$(an+1): IF t THEN PRINT AT ky+1,kx+1; INK 6; BRIGHT 1;"\p": IF ky=4 AND kx>=bx AND kx<=bx+7 THEN GO SUB 2000
1060 RETURN
1090 PRINT INK 7;AT ky,kx;"\a";AT ky+1,kx;b$(an+1): IF t THEN PRINT AT ky+1,kx+1; INK 6; BRIGHT 1;"\p"
1095 RETURN
1100 REM coger una bolsa: desaparece de la cueva
1110 IF t THEN RETURN
1120 LET gx=nx: LET gy=ny: IF c$(2)="2" THEN LET gy=ny+1
1130 PRINT AT gy,gx;" ": LET t=1: BEEP .02,15: LET sc=sc+100: GO SUB 2900: GO SUB 1090: RETURN
1500 REM pulpo: sube, baja y saca el tentaculo
1510 IF p THEN IF RND<pr THEN LET p=0: PRINT AT oy+1,14;"   "; INK 5;"\h": RETURN
1520 IF p THEN RETURN
1530 IF RND<pe THEN GO TO 1600
1540 IF RND>po THEN RETURN
1545 IF RND<ao THEN LET od=SGN (ky-oy)+(ky=oy)
1550 LET m=oy+od: IF m<13 OR m>19 THEN LET od=-od: RETURN
1560 IF kx+t>=17 AND kx<=21 AND ky<=m+1 AND ky+1>=m THEN LET dd=1: RETURN
1570 IF od=1 THEN PRINT AT oy,17;"     "
1580 IF od=-1 THEN PRINT AT oy+1,17;"     "
1590 LET oy=m
1595 PRINT INK 5;AT oy,17;" \e\f\g ";AT oy+1,17;"\h\i\j\k\l": RETURN
1600 LET m=oy+1: IF (ky=m OR ky+1=m) AND kx>=14 AND kx<=16 THEN GO TO 1630
1610 IF t AND ky+1=m AND kx>=13 AND kx<=15 THEN GO TO 1630
1620 LET p=1: PRINT AT m,14; INK 5;"\h\i\i\i": BEEP .01,-10: RETURN
1630 REM el tentaculo atrapa al buzo: se dibuja alrededor de el (sin borrarlo)
1640 LET dd=1: LET p=1: FOR n=14 TO 17: LET z=ATTR (m,n): IF z<>15 AND z<>78 THEN PRINT AT m,n; INK 5;CHR$ (151+(n>14))
1650 NEXT n: BEEP .01,-10: RETURN
1700 REM medusas: se mecen en torno a su sitio (mas a menudo en cada fase)
1710 FOR i=1 TO nm: LET j=INT (RND*nj)+1: LET x=e(j)+INT (RND*3)-1: LET y=f(j)+INT (RND*3)-1: IF ATTR (y,x)=8 THEN PRINT AT r(j),q(j);" "; INK 3;AT y,x;"\c": LET q(j)=x: LET r(j)=y
1720 NEXT i: RETURN
1800 REM piratas (fase 2 en adelante): navegan, apuntan al buzo y sueltan minas
1810 IF my=0 THEN IF RND<pm OR (px+1=kx AND RND<pa) THEN LET mx=px+1: LET my=3: LET mh=0: BEEP .01,30
1820 IF RND<pa THEN GO TO 1860
1825 IF RND>ps THEN RETURN
1827 IF RND<.2 THEN LET pd=-pd
1830 LET m=px+pd: IF m<13 OR m>26 THEN LET pd=-pd: RETURN
1840 LET z=px+2*(pd=-1): PRINT AT 1,z; PAPER 3;" ";AT 2,z; PAPER 2;" ";AT 3,z; PAPER 2; BRIGHT 1; INK 1+5*(z=21 OR z=22); CHR$ (147+16*(z=21)+17*(z=22))
1850 LET px=m: GO TO 1890
1860 LET m=SGN (kx-1-px): IF m=0 THEN RETURN
1865 LET pd=m: GO TO 1830
1890 PRINT AT 1,px; PAPER 3; INK 0;" \:' ";AT 2,px; PAPER 2; INK 7;"\ :\::\: ";AT 3,px; PAPER 2; BRIGHT 1; INK 0;"\':\::\:'": RETURN
1900 REM la mina cae, atraviesa medusas y pulpo (mh=1: va oculta tras ellos); explota contra las rocas o contra el buzo
1910 IF my>3 AND mh=0 THEN IF ATTR (my,mx)<>74 THEN LET mh=1
1920 LET z=ATTR (my+1,mx): IF z=15 OR z=78 THEN LET dd=1: GO TO 1950
1925 IF z<>8 AND z<>11 AND z<>13 AND z<>77 THEN GO TO 1950
1940 IF my>3 AND mh=0 THEN PRINT AT my,mx;" "
1945 LET my=my+1: LET mh=(z<>8): IF mh=0 THEN PRINT AT my,mx; INK 2; BRIGHT 1;"\q"
1946 RETURN
1950 IF my>3 AND mh=0 THEN PRINT AT my,mx; INK 6; BRIGHT 1;"*"
1955 BORDER 2: BEEP .03,-20: BORDER 0: IF my>3 AND mh=0 THEN PRINT AT my,mx;" "
1960 LET my=0: RETURN
2000 REM entregar la bolsa en el barco
2010 LET t=0: LET dv=dv+1: PRINT AT ky+1,kx+1;" ";AT 2,bx+1+dv; PAPER 2; INK 6; BRIGHT 1;"\p"
2020 BEEP .05,20: BEEP .02,10: LET sc=sc+250: GO SUB 2900: RETURN
2100 REM buzo muerto
2110 FOR m=6 TO 0 STEP -1: FOR g=0 TO 3: BEEP .04,m+g: NEXT g: NEXT m
2120 PRINT AT ky,kx;" ";AT ky+1,kx;" ": IF t THEN PRINT AT ky+1,kx+1;" ";AT gy,gx; INK 6;"\p": LET t=0
2125 IF my>3 AND mh=0 THEN PRINT AT my,mx;" "
2126 LET my=0
2130 LET dd=0: LET li=li-1: PRINT AT 0,6; PAPER 0; INK 6; BRIGHT 1;li: IF li=0 THEN RETURN
2140 LET kx=bx+7: LET ky=4: GO SUB 1090: RETURN
2500 REM fase completada
2510 PRINT AT 11,8; PAPER 6; INK 1; BRIGHT 1;" FASE ";fa;" SUPERADA "
2520 FOR n=1 TO 3: BEEP .1,12: BEEP .1,16: BEEP .1,19: NEXT n: BEEP .4,24
2530 LET sc=sc+500*fa: GO SUB 2900: FOR n=1 TO 150: NEXT n
2540 LET fa=fa+1: GO SUB 7000: RETURN
2700 REM burbujas (hasta 4): nacen en el fondo, suben haciendo eses y revientan; atributo 77 (cian brillante), las minas las atraviesan
2701 REM u(),l(): columna y fila; o(): vida que le queda (0 = libre); d(): edad (pequena "." mientras d<3, luego grande "o")
2710 FOR i=1 TO 4: IF o(i)=0 THEN GO TO 2770
2720 LET x=u(i): LET y=l(i): IF ATTR (y,x)=77 THEN PRINT AT y,x;" "
2730 LET o(i)=o(i)-1: LET d(i)=d(i)+1: LET y=y-1: LET x=x+INT (RND*3)-1: IF o(i)=0 OR y<4 OR x<0 OR x>31 THEN LET o(i)=0: GO TO 2770
2740 LET z=ATTR (y,x): IF z=15 OR z=78 THEN LET o(i)=0: LET sc=sc+50+50*(d(i)<3): BEEP .01,40+10*(d(i)<3): GO SUB 2900: GO TO 2770
2750 IF z<>8 THEN LET o(i)=0: GO TO 2770
2760 LET u(i)=x: LET l(i)=y: PRINT AT y,x; INK 5; BRIGHT 1;".o"(1+(d(i)>2))
2770 NEXT i: IF RND>.3 THEN RETURN
2780 FOR i=1 TO 4: IF o(i)=0 THEN GO TO 2795
2790 NEXT i: RETURN
2795 LET x=INT (RND*30)+1: LET y=INT (RND*8)+12: IF ATTR (y,x)<>8 THEN RETURN
2797 LET u(i)=x: LET l(i)=y: LET o(i)=INT (RND*6)+4: LET d(i)=0: PRINT AT y,x; INK 5; BRIGHT 1;".": RETURN
2800 REM el buzo coge burbujas al moverse: 100 puntos la pequena, 50 la grande
2810 FOR i=1 TO 4: IF o(i) THEN IF ATTR (l(i),u(i))=77 THEN IF (u(i)=nx AND (l(i)=ny OR l(i)=ny+1)) OR (t AND u(i)=nx+1 AND l(i)=ny+1) THEN LET o(i)=0: LET sc=sc+50+50*(d(i)<3): BEEP .01,40+10*(d(i)<3)
2820 NEXT i: GO SUB 2900: RETURN
2900 LET s$=FN s$(sc): PRINT AT 0,15; PAPER 0; INK 6; BRIGHT 1;s$: IF sc<nl THEN RETURN
2910 LET nl=nl+5000: IF li<9 THEN LET li=li+1: BEEP .5,35: PRINT AT 0,6; PAPER 0; INK 6; BRIGHT 1;li
2920 RETURN
3000 PRINT AT 12,12; INK 7; BRIGHT 1;"GAME OVER"
3010 FOR n=1 TO 300: NEXT n
3020 REM records
3030 IF sc>w(5) THEN LET w(5)=sc: GO SUB 3500
3040 FOR m=1 TO 4: FOR n=1 TO 4
3050 IF w(n)>w(n+1) THEN GO TO 3070
3060 LET x=w(n): LET w(n)=w(n+1): LET w(n+1)=x: LET x$=w$(n): LET w$(n)=w$(n+1): LET w$(n+1)=x$
3070 NEXT n: NEXT m
3080 FOR n=1 TO 21: PRINT AT n,0; PAPER 5;"                                ": BEEP .008,60: NEXT n
3081 PRINT AT 20,0; PAPER 2; INK 6; FLASH 1;" © 1986 JAVIER URRUTIA MARTINEZ "
3100 PRINT AT 5,13; PAPER 5; INK 0;"RECORDS"; AT 6,12;"_________"
3110 FOR n=1 TO 5: PRINT AT n+6,5; PAPER 5; INK 0; BRIGHT 1;n;" -. "; PAPER 5; INK 0; BRIGHT 1;w$(n); AT n+6,21; PAPER 5; INK 0; BRIGHT 1; FN s$(w(n)): NEXT n
3120 FOR n=1 TO 300: IF INKEY$<>"" THEN GO TO 3200
3125 NEXT n
3200 FOR n=1 TO 21: PRINT AT n,0; PAPER 5;"                                ": BEEP .008,60: NEXT n
3210 GO TO 9000
3500 INPUT "NAME "; LINE a$: IF a$="" THEN GO TO 3500
3501 IF CODE a$>127 OR CODE a$<32 THEN GO TO 3500
3505 LET w$(5)=a$: RETURN
6999 STOP
7000 REM pantalla de la fase
7001 PAPER 1: INK 0: BORDER 0: BRIGHT 0: CLS
7002 LET s$=FN s$(sc): LET h$=FN s$(w(1)): PRINT AT 0,0; PAPER 0; INK 6; BRIGHT 1;"LIVES ";li;"  SCORE ";s$;"  TOP ";h$;" "
7003 REM atardecer: cielo, nubes y sol en el horizonte
7004 PRINT AT 1,0; PAPER 3;"                                ";AT 2,0; PAPER 2;"                                "
7005 PRINT AT 3,0; PAPER 2; BRIGHT 1; INK 1;"\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d\d"
7007 PRINT AT 3,21; PAPER 2; BRIGHT 1; INK 6;"\t\u";AT 1,7; PAPER 3; INK 7; BRIGHT 1;"FASE ";fa
7008 REM barco que recibe las bolsas
7009 PRINT AT 1,bx+1; PAPER 3; INK 7;"\:'";AT 2,bx; PAPER 1; INK 7; BRIGHT 1;"\s";AT 2,bx+1; PAPER 2; INK 7;"\:.";AT 3,bx; PAPER 1; INK 7; BRIGHT 1;"\s\s\s\s\s\s\s";AT 3,bx+7; PAPER 2; INK 7; BRIGHT 1;"\r"
7010 PRINT AT 21,0; INK 2;"\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::\::"
7030 PRINT INK 2; AT 20,0;"\m"; AT 17,0;"\::\::\::\::\::\::\::\::\::\::\::\::\::\m"; AT 16,0;"\::\::\::\::\::\::\::\::\::\::\::\::\m"; AT 15,0;"\::\::\::\::\::\::\::\::\::\::\::\m"; AT 14,0;"\::\::\::\::\::\::\::\::\::\m"; AT 13,0;"\::\::\::\::\::\::\::\::\m"; AT 12,0;"\::\::\::\::\::\::\m"; AT 11,0;"\::\::\::\::\::\m"; AT 10,0;"\::\::\::\m"; AT 9,0;"\m"
7040 PRINT INK 2; AT 20,22;"\n\::\::\::\::\::\::\::\::\::\::\::\::"; AT 18,22;"\n\::\::\::\::\::\::\::\::\::\::"; AT 17,24;"\n\::\::\::\::\::\::\::\::\::"; AT 16,25;"\n\::\::\::\::\::\::\::\::"; AT 15,27;"\n\::\::\::\::\::\::\::\::"; AT 14,29;"\n\::\::\::\::\::\::\::"; AT 13,31;"\n"
7050 PRINT PAPER 2; INK 1; AT 19,0;"\n"; AT 18,0;"             \n"; AT 19,22;"\m         "
7060 FOR n=1 TO 4: PRINT INK 4; AT 5+n,2;"\o"; AT 10+n,10;"\o"; AT 8+n,7;"\o"; AT 6+n,4;"\o"; AT 13+n,23;"\o"; AT 11+n,26;"\o"; AT 10+n,28;"\o"; AT 9+n,30;"\o": NEXT n
7070 PRINT INK 6; AT 19,2;"\p\p"; AT 20,1;"\p\p\p\p"
7080 REM medusas: mas en cada fase
7090 LET nj=6+2*fa: IF nj>14 THEN LET nj=14
7100 DIM e(nj): DIM f(nj): DIM q(nj): DIM r(nj)
7110 FOR j=1 TO nj
7120 LET x=INT (RND*22)+6: LET y=INT (RND*5)+7: IF ATTR (y,x)<>8 THEN GO TO 7120
7130 LET e(j)=x: LET f(j)=y: LET q(j)=x: LET r(j)=y: PRINT AT y,x; INK 3;"\c": NEXT j
7140 LET pe=.02+.015*fa: LET po=.2+.1*fa: LET pr=.3-.03*fa: LET ao=.15*(fa-1): LET nm=1+INT (fa/2)
7145 IF pe>.12 THEN LET pe=.12
7146 IF po>.8 THEN LET po=.8
7147 IF pr<.1 THEN LET pr=.1
7148 IF ao>.6 THEN LET ao=.6
7149 IF nm>3 THEN LET nm=3
7150 LET oy=19: LET od=-1: LET p=0: GO SUB 1595
7160 LET kx=bx+7: LET ky=4: LET t=0: LET dv=0: LET dd=0: LET an=0: GO SUB 1090
7170 REM piratas desde la fase 2
7180 DIM u(4): DIM l(4): DIM o(4): DIM d(4): LET my=0: LET mh=0: LET px=20: LET pd=1: LET pm=.1+.1*fa: LET pa=.15*(fa-1): LET ps=.4+.15*fa
7185 IF pm>.7 THEN LET pm=.7
7186 IF pa>.8 THEN LET pa=.8
7190 IF fa>1 THEN GO SUB 1890
8000 RETURN
9000 REM presentacion
9010 LET sc=0: LET li=3: LET fa=1: GO SUB 7000
9020 PRINT AT 12,12; INK 7; BRIGHT 1;"TREASURE"
9030 PRINT #0; AT 0,3; FLASH 1;"PULSE UNA TECLA PARA JUGAR"; FLASH 0; AT 1,1;"Q/A SUBE-BAJA O/P IZQ-DCHA 5-8"
9040 FOR n=1 TO 300
9050 IF INKEY$<>"" THEN GO TO 90
9060 NEXT n
9070 GO TO 3080

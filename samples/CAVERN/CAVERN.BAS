1 REM THE CAVERN
2 REM @zxdev speed=8
3 REM (c) Javi Urrutia, 1985-2026
5 DEF FN p$(w)=("00000"+STR$ w)(LEN STR$ w TO )
6 DEF FN d$(w)=("0"+STR$ w)(LEN STR$ w TO )
7 GO TO 6000
9 REM repinta la casilla r,c segun el mapa m$
10 LET k$=m$(r+1,c+1): IF k$=" " THEN PRINT AT r,c;" ";: RETURN
11 PRINT AT r,c; INK CODE w$(CODE k$-96)-48; CHR$ (CODE k$+47);: RETURN
19 REM marcador
20 PRINT #0; AT 0,0; PAPER 0; INK 6;"PUNTOS ";FN p$(sc); INK 5;"  NIVEL ";lv; INK 4;"  VIDAS ";vi;" ";
21 PRINT #0; AT 1,0; PAPER 0; INK 7;(n$+"                          ")( TO 26);"\m ";FN d$(gl);"  ";: RETURN
25 PRINT #0; AT 0,7; PAPER 0; INK 6;FN p$(sc);: RETURN
27 PRINT #0; AT 1,28; PAPER 0; INK 7;FN d$(gl);: RETURN
29 REM el perro n persigue: en la fila del jugador va hacia el; si no, hacia la escalera mas cercana que lleva a su piso (h$ bajan, i$ suben)
30 IF r=x THEN LET e(n)=SGN (y-c)+(y=c)*e(n): RETURN
31 LET k$=i$(r+1): IF x>r THEN LET k$=h$(r+1)
32 LET q=99: FOR i=1 TO 4: IF k$(i)<>" " THEN LET t=CODE k$(i)-65-c: IF ABS t<ABS q THEN LET q=t
33 NEXT i: IF q<>99 AND q<>0 THEN LET e(n)=SGN q
34 RETURN
99 REM nueva partida
100 LET sc=0: LET vi=3: LET lv=1: LET nv=0
199 REM construye el nivel lv
200 RESTORE 7900+100*lv: READ n$,bi,bo: BORDER bo: PAPER 0: INK 7: CLS : LET w$(1)=STR$ bi: LET ch=.15+.2*nv: IF ch>.95 THEN LET ch=.95
201 FOR n=2 TO 22: LET m$(n)="": LET h$(n)="": LET i$(n)="": NEXT n: LET m$(23)=f$: LET m$(1)=f$: PRINT AT 0,0; INK bi;t$;
202 READ k: FOR n=1 TO k: READ r,c,l: PRINT AT r,c; INK bi;b$( TO l);: LET m$(r+1,c+1 TO c+l)=f$( TO l): NEXT n
203 READ k: FOR n=1 TO k: READ r,c,l: PRINT AT r,c; INK 2;l$( TO l);: LET m$(r+1,c+1 TO c+l)=o$( TO l): NEXT n
204 READ k: FOR n=1 TO k: READ c,r,l: FOR a=r TO l: PRINT AT a,c; INK 3;"\b";: LET m$(a+1,c+1)="b": NEXT a: LET h$(r)=h$(r,2 TO )+CHR$ (c+65): LET i$(l+1)=i$(l+1,2 TO )+CHR$ (c+65): NEXT n
205 READ gl: FOR n=1 TO gl: READ r,c: PRINT AT r,c; INK 7;"\m";: LET m$(r+1,c+1)="m": NEXT n
206 READ ne: FOR n=1 TO ne: READ a(n),c(n),d(n): LET d(n)=a(n): LET b(n)=c(n): LET e(n)=1: LET f(n)=0: NEXT n
207 READ ec,et,eb: LET ev=eb: LET eo=-1: LET ew=8: IF ec<0 THEN LET ev=-9
208 IF ev>=0 THEN LET z$=m$(ev+1,ec+1 TO ec+3): LET m$(ev+1,ec+1 TO ec+3)="nnn": PRINT AT ev,ec; INK 6;"\n\n\n";
209 READ ns: FOR n=1 TO ns: READ s(n): PRINT AT 1,s(n); INK 7; BRIGHT 1;"\l";: NEXT n: LET sf=0
210 READ sx,sy,fp: LET fr=0: GO SUB 20
299 REM empieza una vida
300 LET x=sx: LET y=sy: LET dr=1: LET jp=0: LET ja=0: LET jx=0: LET mo=0: LET an=0: LET fb=0: LET sw=20: PRINT AT x,y; INK 7;"\c";
301 PRINT #0; AT 1,0; PAPER 0; INK 6; FLASH 1;"           PREPARADO            ";: FOR n=0 TO 12 STEP 3: BEEP .06,n: NEXT n: FOR n=1 TO 60: NEXT n: GO SUB 21
399 REM bucle principal: teclado
400 LET fr=1-fr: LET h=IN 61438+1: LET kh=SGN (p(IN 57342+1)+q(h)-z(IN 63486+1)): LET kv=SGN (v(h)+u(IN 65022+1)-u(IN 64510+1)): LET kj=j(IN 32766+1) OR u(h)
409 REM jugador ("a" ladrillo y "n" ascensor son solidos)
410 LET nx=x: LET ny=y: LET lc=m$(x+1,y+1)="b": IF jp THEN GO TO 450
415 LET k$=m$(x+2,y+1): IF NOT (lc OR k$="a" OR k$="b" OR k$="n") THEN GO TO 470
420 LET mo=0: LET ja=0: IF kj THEN LET jp=1: LET ja=1: LET jx=kh: BEEP .005,30: GO TO 450
425 IF kv<0 AND lc THEN LET k$=m$(x,y+1): IF k$<>"a" AND k$<>"n" THEN LET nx=x-1: GO TO 490
430 IF kv>0 THEN IF m$(x+2,y+1)="b" THEN LET nx=x+1: GO TO 490
435 IF kh THEN LET dr=kh: LET ny=y+kh: IF ny<0 OR ny>31 THEN LET ny=y
436 IF ny<>y THEN LET k$=m$(x+1,ny+1): IF k$="a" OR k$="n" THEN LET ny=y
440 GO TO 490
449 REM salto: 2 pasos arriba, 2 en el aire y luego cae con inercia
450 IF jp<3 THEN LET k$=m$(x,y+1): IF k$<>"a" AND k$<>"n" THEN LET nx=x-1
451 IF jp<3 AND nx=x THEN LET jp=4
452 IF jx THEN LET dr=jx: LET ny=y+jx: IF ny<0 OR ny>31 THEN LET ny=y: LET jx=0
453 IF ny<>y THEN LET k$=m$(nx+1,ny+1): IF k$="a" OR k$="n" THEN LET ny=y: LET jx=0
454 LET jp=jp+1: IF jp>4 THEN LET jp=0: LET mo=jx
455 GO TO 490
469 REM caida
470 LET nx=x+1: IF mo THEN LET ny=y+mo: IF ny<0 OR ny>31 THEN LET ny=y: LET mo=0
471 IF ny<>y THEN IF m$(x+1,ny+1)="a" OR m$(x+1,ny+1)="n" OR m$(nx+1,ny+1)="a" OR m$(nx+1,ny+1)="n" THEN LET ny=y: LET mo=0
490 IF nx=x AND ny=y THEN GO TO 500
491 LET r=x: LET c=y: GO SUB 10: LET x=nx: LET y=ny
492 IF ATTR (x,y)>63 OR m$(x+1,y+1)="o" THEN GO TO 600
493 IF m$(x+1,y+1)="m" THEN LET m$(x+1,y+1)=" ": LET sc=sc+100: LET gl=gl-1: GO SUB 25: GO SUB 27: BEEP .01,30: BEEP .01,38
494 IF y<>c THEN LET an=1-an
495 LET g=146+an+2*(dr<0): IF m$(x+1,y+1)="b" AND y=c THEN LET g=150
496 PRINT AT x,y; INK 7;CHR$ g;: IF gl=0 THEN GO TO 700
499 REM perros (un frame de cada dos): f()=1 bajando, -1 subiendo; con probabilidad ch persiguen al jugador (sube con cada nivel superado). Saltar sobre un perro (68) o una bola (66): 50 puntos
500 IF fr=0 THEN GO TO 511
501 FOR n=1 TO ne: LET r=a(n): LET c=b(n): GO SUB 10: LET t=c: LET k=f(n): LET f(n)=0: LET w=RND<ch
502 IF k=1 THEN IF m$(r+2,c+1)="b" THEN LET r=r+1: LET f(n)=1: GO TO 509
503 IF k=-1 THEN IF m$(r+1,c+1)="b" THEN LET r=r-1: LET f(n)=-1: GO TO 509
504 IF k=0 THEN IF m$(r+2,c+1)="b" THEN IF (w AND x>r) OR (NOT w AND RND<.3) THEN LET r=r+1: LET f(n)=1: GO TO 509
505 IF k=0 THEN IF m$(r+1,c+1)="b" THEN IF (w AND x<r) OR (NOT w AND RND<.3) THEN LET r=r-1: LET f(n)=-1: GO TO 509
506 IF w THEN GO SUB 30
507 LET t=c+e(n): LET k$="aa": IF t>=0 AND t<32 THEN LET k$=m$(r+1,t+1)+m$(r+2,t+1)
508 IF k$(1)="a" OR k$(1)="n" OR (k$(2)<>"a" AND k$(2)<>"b") THEN LET e(n)=-e(n): LET t=c
509 LET c=t: LET a(n)=r: LET b(n)=c: PRINT AT r,c; INK 4; BRIGHT 1;CHR$ (151+(c+r-2*INT ((c+r)/2))+11*(e(n)<0));: IF r=x AND c=y THEN GO TO 600
510 NEXT n
511 IF fb=0 THEN IF x>3 AND jp=0 AND RND<fp THEN IF m$(x+2,y+1)<>" " THEN LET fb=1: LET fw=x: LET fd=1-2*(y<16): LET fc=33*(fd<0)-1: BEEP .02,-10
512 IF fb THEN LET r=fw: LET c=fc: IF c>=0 AND c<32 THEN GO SUB 10
513 IF fb THEN LET fc=fc+fd: IF fc<0 OR fc>31 THEN LET fb=0
514 IF fb THEN PRINT AT fw,fc; INK 2; BRIGHT 1;CHR$ (153+(fd<0));: IF fw=x AND fc=y THEN GO TO 600
515 IF ja THEN LET a=ATTR (x+1,y): LET h=ATTR (x+2,y): IF a=66 OR a=68 OR h=66 OR h=68 THEN LET ja=0: LET sc=sc+50: GO SUB 25: BEEP .01,45: BEEP .01,50
519 REM estalactitas: caen cuando el jugador pasa cerca
520 IF ns=0 THEN GO TO 540
521 IF sf=0 THEN LET sw=sw-1: IF sw<0 THEN LET n=INT (RND*ns)+1: IF ABS (s(n)-y)<4 THEN LET sf=n: LET st=1: BEEP .01,40
522 IF sf THEN LET r=st: LET c=s(sf): GO SUB 10: LET st=st+1: LET k$=m$(st+1,c+1): IF k$="a" OR k$="n" THEN BEEP .02,-20: PRINT AT 1,c; INK 7; BRIGHT 1;"\l";: LET sf=0: LET sw=15
523 IF sf THEN PRINT AT st,c; INK 7; BRIGHT 1;"\l";: IF st=x AND c=y THEN GO TO 600
539 REM ascensor: se mueve un frame de cada dos y lleva al jugador
540 IF ev<0 OR fr THEN GO TO 400
541 IF ew THEN LET ew=ew-1: GO TO 400
542 LET ca=(x=ev-1 AND y>=ec AND y<ec+3)
543 IF eo<0 AND ca THEN LET k$=m$(x,y+1): IF k$="a" OR k$="n" THEN LET eo=1: GO TO 400
544 IF eo>0 AND x=ev+1 AND y>=ec AND y<ec+3 THEN LET eo=-1: GO TO 400
545 LET m$(ev+1,ec+1 TO ec+3)=z$: IF z$="   " THEN PRINT AT ev,ec;"   ";: GO TO 546
546 IF z$<>"   " THEN LET r=ev: FOR c=ec TO ec+2: GO SUB 10: NEXT c
547 LET d=eo: LET ev=ev+d: LET z$=m$(ev+1,ec+1 TO ec+3): LET m$(ev+1,ec+1 TO ec+3)="nnn": IF ev=et OR ev=eb THEN LET eo=-eo: LET ew=5
548 IF ca THEN LET r=x: LET c=y: IF d>0 THEN GO SUB 10
549 IF ca THEN LET x=x+d: IF ATTR (x,y)>63 THEN GO TO 600
550 PRINT AT ev,ec; INK 6;"\n\n\n";: IF ca THEN PRINT AT x,y; INK 7;CHR$ (146+2*(dr<0));
551 GO TO 400
599 REM muerte
600 FOR n=1 TO 8: PRINT AT x,y; INK 2+4*(n-2*INT (n/2)); BRIGHT 1;"\r";: BEEP .03,24-n*4: NEXT n
601 LET r=x: LET c=y: GO SUB 10: IF fb THEN LET r=fw: LET c=fc: IF c>=0 AND c<32 THEN GO SUB 10
602 LET fb=0: IF sf THEN LET r=st: LET c=s(sf): GO SUB 10: PRINT AT 1,c; INK 7; BRIGHT 1;"\l";: LET sf=0
603 FOR n=1 TO ne: LET r=a(n): LET c=b(n): GO SUB 10: LET a(n)=d(n): LET b(n)=c(n): LET f(n)=0: NEXT n
604 LET vi=vi-1: GO SUB 20: IF vi>0 THEN GO TO 300
650 PRINT AT 10,10; PAPER 2; INK 7; BRIGHT 1;" GAME  OVER ";
651 FOR n=20 TO -10 STEP -3: BEEP .08,n: NEXT n: IF sc>hs THEN LET hs=sc
652 FOR n=1 TO 300: NEXT n: GO TO 7000
699 REM nivel superado
700 PRINT #0; AT 1,0; PAPER 0; INK 6; FLASH 1;"         NIVEL SUPERADO         ";
701 FOR n=1 TO 3: FOR m=0 TO 12 STEP 4: BEEP .05,m+12: NEXT m: NEXT n
702 FOR n=1 TO 10: LET sc=sc+100*lv: GO SUB 25: BEEP .02,20+n: NEXT n
703 LET nv=nv+1: LET lv=lv+1: IF lv>4 THEN LET lv=1: LET vi=vi+1
704 PRINT #0; AT 1,0; PAPER 0; INK 5; FLASH 1;"    LOS PERROS TE BUSCAN MEJOR  ";: FOR n=1 TO 150: NEXT n: GO TO 200
5999 REM inicializacion: las variables mas usadas se crean primero porque el BASIC las busca en orden
6000 BORDER 0: PAPER 0: INK 7: CLS : PRINT AT 11,10;"UN MOMENTO..."
6001 LET x=0: LET y=0: LET k$="": LET r=0: LET c=0: LET nx=0: LET ny=0: LET fr=0: LET h=0: LET kh=0: LET kv=0: LET kj=0: LET lc=0: LET jp=0: LET mo=0: LET jx=0
6002 LET n=0: LET w=0: LET ch=0: LET ja=0: LET ne=0: LET fb=0: LET fw=0: LET fc=0: LET fd=0: LET sf=0: LET st=0: LET sw=0: LET ns=0: LET ev=0: LET ec=0: LET eo=0: LET ca=0: LET ew=0: LET d=0: LET z$="": LET dr=1: LET an=0: LET g=0: LET gl=0
6003 DIM m$(23,32): DIM h$(22,4): DIM i$(22,4): DIM p(256): DIM q(256): DIM z(256): DIM v(256): DIM u(256): DIM j(256): DIM a(4): DIM b(4): DIM c(4): DIM d(4): DIM e(4): DIM f(4): DIM s(4)
6005 RESTORE 9000: FOR n=0 TO 159: READ a: POKE USR "a"+n,a: NEXT n
6010 LET f$="": LET o$="": LET b$="": LET l$="": LET t$="": FOR n=1 TO 32: LET f$=f$+"a": LET o$=o$+"o": LET b$=b$+"\a": LET l$=l$+"\o": LET t$=t$+"\p": NEXT n
6015 LET w$="250000000000762000": LET hs=0
6019 REM tablas de teclado: valor de IN puerto+1 -> tecla pulsada (p=P/O, q=8, z=5, v=7/6, u=Q o A, j=M o CTRL)
6021 FOR i=0 TO 1: FOR h=0 TO 1: FOR g=0 TO 1: FOR f=0 TO 1: FOR e=0 TO 1: LET k=e+2*f+4*g+8*h+16*i+1
6022 FOR t=k TO 256 STEP 32: LET p(t)=f-e: LET q(t)=1-g: LET z(t)=1-i: LET v(t)=h-i: LET u(t)=1-e: LET j(t)=(f=0 OR g=0): NEXT t
6023 NEXT e: NEXT f: NEXT g: NEXT h: NEXT i
6999 REM pantalla de presentacion
7000 BORDER 0: PAPER 0: INK 7: CLS
7005 PRINT AT 0,0; INK 2;t$;: FOR n=2 TO 29 STEP 3: PRINT AT 1,n; INK 7; BRIGHT 1;"\l";: NEXT n
7010 PRINT AT 4,6; INK 6; BRIGHT 1;"T H E   C A V E R N"; AT 6,4; INK 2;b$( TO 24);
7015 PRINT AT 8,4; INK 7;"\m  GEMAS: RECOGELAS TODAS"; AT 9,4; INK 4; BRIGHT 1;"\h"; BRIGHT 0; INK 7;"  PERROS GUARDIANES"; AT 10,4; INK 2; BRIGHT 1;"\j"; BRIGHT 0; INK 7;"  BOLAS DE FUEGO"
7020 PRINT AT 11,4; INK 7; BRIGHT 1;"\l"; BRIGHT 0;"  ESTALACTITAS"; AT 12,2; INK 6;"\n\n\n"; INK 7;"  ASCENSOR"
7025 PRINT AT 14,2; INK 5;"O/P o CURSORES : ANDAR"; AT 15,2;"Q/A o CURSORES : ESCALERAS"; AT 16,2;"M, 0 o CTRL    : SALTAR"
7030 PRINT AT 18,8; INK 6;"RECORD ";FN p$(hs); AT 20,1; INK 7;"© 1985 JAVIER URRUTIA MARTINEZ"
7035 PRINT #0; AT 1,3; FLASH 1;"PULSA UNA TECLA PARA JUGAR"
7090 IF INKEY$<>"" THEN GO TO 7090
7091 IF INKEY$="" THEN GO TO 7091
7092 GO TO 100
7999 REM niveles: nombre,tinta,borde / plataformas / lava / escaleras / gemas / enemigos / ascensor,estalactitas,inicio,prob.fuego
8000 DATA "NIVEL 1: LA ENTRADA",2,1
8001 DATA 15,5,3,3,5,7,6,5,18,9,9,0,9,9,12,2,9,15,12,13,4,6,13,11,16,13,30,2,17,0,5,17,6,6,17,15,5,17,21,4,21,0,27,21,30,2
8002 DATA 1,21,27,3
8003 DATA 5,5,17,20,6,5,8,10,13,16,14,9,12,20,17,20
8004 DATA 6,4,22,8,1,12,24,12,31,16,2,20,14
8005 DATA 2,16,15,24,8,12,26
8006 DATA 27,5,21,3,1,15,23,20,1,0.02
8100 DATA "NIVEL 2: EL LAGO DE FUEGO",6,3
8101 DATA 15,7,0,8,7,9,5,7,17,7,7,29,3,11,4,1,11,6,8,11,17,3,11,21,8,15,0,3,15,4,2,15,17,9,19,7,7,19,17,6,21,0,6,21,26,6
8102 DATA 1,21,6,20
8103 DATA 6,3,15,20,5,11,14,8,7,10,20,11,14,26,15,20,28,7,10
8104 DATA 6,6,2,6,30,10,24,14,1,18,9,18,20
8105 DATA 3,10,4,13,14,17,25,6,17,23
8106 DATA 14,7,19,3,5,15,25,20,30,0.03
8200 DATA "NIVEL 3: LAS GALERIAS",4,4
8201 DATA 20,5,0,1,5,4,5,5,12,3,5,19,4,5,26,1,5,28,4,9,4,4,9,10,2,9,13,4,9,22,6,13,4,3,13,9,12,13,26,4,13,31,1,17,24,4,17,29,3,19,15,3,21,0,1,21,4,6,21,21,11
8202 DATA 2,21,1,3,21,10,11
8203 DATA 4,12,9,12,27,5,8,28,17,20,30,13,16
8204 DATA 7,4,0,4,13,4,30,8,25,12,5,18,16,20,6
8205 DATA 3,12,9,20,16,24,31,4,19,22
8206 DATA 1,5,21,4,2,10,17,24,20,30,0.04
8300 DATA "NIVEL 4: EL CORAZON",3,2
8301 DATA 21,5,0,9,5,10,3,5,16,13,5,30,2,9,0,5,9,6,7,9,16,4,9,21,4,9,28,4,13,3,7,13,11,2,13,16,10,13,27,2,17,0,2,17,3,10,17,16,4,17,25,2,17,28,4,19,18,3,21,0,13,21,23,9
8302 DATA 1,21,13,10
8303 DATA 8,2,17,20,5,9,12,9,5,8,10,13,16,20,9,12,26,13,16,27,17,20,29,5,8
8304 DATA 8,4,2,4,22,8,30,12,4,12,28,16,17,18,19,20,7
8305 DATA 3,16,3,12,8,16,24,4,17,26
8306 DATA 13,5,21,4,6,14,21,30,20,30,0.05
8999 REM graficos UDG A-R
9000 DATA 239,239,239,0,254,254,254,0,66,126,66,66,66,126,66,66
9001 DATA 24,28,24,60,90,24,36,38,24,28,24,24,60,24,24,28
9002 DATA 24,56,24,60,90,24,36,100,24,56,24,24,60,24,24,56
9003 DATA 66,90,60,24,60,24,36,102,0,66,67,62,60,36,36,34
9004 DATA 0,66,67,62,60,36,36,68,0,28,190,127,255,127,190,28
9005 DATA 0,56,125,254,255,254,125,56,255,255,126,126,60,60,24,16
9006 DATA 0,24,60,126,255,126,60,24,255,255,170,85,255,126,0,0
9007 DATA 0,0,34,119,255,255,255,255,255,255,255,239,198,130,130,0
9008 DATA 255,223,255,251,255,191,247,255,146,84,56,254,56,84,146,0
9009 DATA 0,66,194,124,60,36,36,68,0,66,194,124,60,36,36,34

1 REM BASE-II
5 REM (c) Javi Urrutia, 1985-2026
10 REM @zxdev speed=3.0
15 LET hs=5000
20 FOR n=0 TO 87: READ a: POKE USR "a"+n,a: NEXT n
30 DATA 231,231,189,189,189,231,36,24,24,36,231,189,189,189,231,231,24,126,110,251,223,118,126,24
40 DATA 209,130,40,105,44,137,130,41
45 DATA 15,15,63,127,255,255,255,255,240,240,252,254,255,255,255,255
46 DATA 129,126,66,90,90,66,126,129,104,18,129,74,160,5,74,169
47 DATA 0,4,14,31,127,255,251,255,0,0,96,240,253,255,255,223,223,255,251,255,127,239,255,253
48 DEF FN k(p,b)=INT(IN p/b)=2*INT(IN p/(2*b))
49 DEF FN s$(x)=("00000"+STR$ x)(LEN STR$ x TO)
50 GO TO 1000
100 BORDER 2: PAPER 0: INK 7: CLS
150 LET base=0: LET x=19: LET y=4: LET sc=0: LET vi=3: LET vx=-1: LET m=0: LET ex=0: LET fu=20: LET f$="\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\..\.."
200 GO SUB 380
202 DIM s(100): DIM t(100): FOR n=1 TO 100: LET s(n)=INT(RND*255): LET t(n)=INT(RND*130)+30: PLOT s(n),t(n): NEXT n
203 GO SUB 390: PRINT AT 0,0; INK 2;"SCORE "; FN s$(sc); AT 0,15; INK 4;"TOP "; FN s$(hs); AT 0,27;"\b\b\b\b"(1 TO vi)
204 LET z=0: LET km=25: LET x=h(1)-1: DIM r(25): DIM c(25): FOR n=1 TO 25
205 LET r(n)=INT(RND*12)+5: LET c(n)=INT(RND*30)+1: IF ATTR(r(n),c(n))=71 THEN GO TO 205
206 PRINT AT r(n),c(n); INK 7; BRIGHT 1;"\c": NEXT n
209 PRINT #0; AT 0,0;" FUEL "; INK 1;f$(1 TO fu): GO SUB 470: PRINT AT x,y; INK 4;"\b": GO SUB 370
210 PRINT AT INT(RND*3)+1,INT(RND*24)+4; INK 5;"\g"
250 LET e=y: IF FN k(63486,16) THEN LET e=y-(y>0)
251 IF FN k(61438,4) THEN LET e=e+(e<31)
252 IF e<>y THEN PRINT AT x,y;" ": LET y=e: LET a=ATTR(x,y): IF a<>7 AND a<>5 AND a<>70 THEN GO TO 500
253 IF ATTR(x,y)=5 THEN LET sc=sc+100: PRINT AT 0,6; FN s$(sc): FOR n=1 TO 3: BEEP .01,n: NEXT n: FOR n=3 TO 1 STEP -1: BEEP .01,n: NEXT n: LET m=1
254 PRINT AT x,y;" ": LET x=x+vx: IF x=0 THEN LET x=1: LET vx=1
255 LET a=ATTR(x,y): IF a<>7 AND a<>5 AND a<>70 THEN GO TO 500
256 IF ATTR(x,y)=5 THEN LET sc=sc+100: PRINT AT 0,6; FN s$(sc): FOR n=1 TO 3: BEEP .01,n: NEXT n: FOR n=3 TO 1 STEP -1: BEEP .01,n: NEXT n: LET m=1
258 PRINT AT x,y; INK 3;"\b\a"(1+(vx=1)): BEEP .01,x: BEEP .01,22-x
259 IF ATTR(x+1,y)=4 THEN GO SUB 400
260 LET i=INT(RND*100)+1: IF ATTR(INT((175-t(i))/8),INT(s(i)/8))=7 THEN PLOT OVER 1;s(i),t(i)
261 IF RND<.15 THEN GO SUB 300
262 IF z=0 THEN IF FN k(61438,1) OR FN k(32766,2) THEN LET z=1: LET u=x: LET v=y: LET w=vx: BEEP .005,40
263 GO SUB 350: GO SUB 350: IF ex=0 THEN IF sc>=10000 THEN GO SUB 460
264 GO TO 250
300 REM una mina se desplaza una casilla
301 LET i=INT(RND*25)+1: IF ATTR(r(i),c(i))<>71 THEN RETURN
302 LET a=r(i)+INT(RND*3)-1: LET b=c(i)+INT(RND*3)-1: IF a<5 OR a>16 OR b<1 OR b>30 THEN RETURN
303 IF ATTR(a,b)<>7 THEN RETURN
304 PRINT AT r(i),c(i);" "; AT a,b; INK 7; BRIGHT 1;"\c": LET r(i)=a: LET c(i)=b: RETURN
350 REM disparo: avanza una casilla en la direccion en que iba la nave
351 IF z=0 THEN RETURN
352 IF ATTR(u,v)=70 THEN PRINT AT u,v;" "
353 LET u=u+w: IF u<1 OR u>21 THEN LET z=0: RETURN
354 LET a=ATTR(u,v): IF a=71 THEN LET z=0: LET sc=sc+100: PRINT AT 0,6; FN s$(sc); AT u,v; BRIGHT 1;"\h": BEEP .02,-10: PRINT AT u,v;" ": LET km=km-1: GO SUB 470: GO SUB 440: RETURN
355 IF a<>7 THEN LET z=0: RETURN
356 PRINT AT u,v; INK 6; BRIGHT 1;"|": RETURN
360 REM borra el disparo en curso
361 IF z THEN IF ATTR(u,v)=70 THEN PRINT AT u,v;" "
362 LET z=0: RETURN
370 REM mensaje LISTO antes de arrancar la nave
371 PRINT #0; AT 1,13; INK 6; FLASH 1;"LISTO": BEEP .1,12: PAUSE 75: PRINT #0; AT 1,13;"     ": RETURN
380 REM genera el terreno: g()=fila de la superficie en cada columna, h()=fila de cada base, o()=columna de cada base
381 DIM g(32): DIM h(4): DIM o(4): LET o(1)=4: LET o(2)=12: LET o(3)=20: LET o(4)=27
382 FOR n=1 TO 32: LET g(n)=21-INT(RND*2)-(RND<.2): NEXT n
383 FOR n=1 TO 4: LET q=o(n)+1: LET h(n)=20-INT(RND*3): LET g(q-1)=h(n): LET g(q)=h(n): LET g(q+1)=h(n)
384 IF g(q-2)<h(n) THEN LET g(q-2)=h(n)
385 IF g(q+2)<h(n) THEN LET g(q+2)=h(n)
386 NEXT n: RETURN
390 REM dibuja el terreno rocoso y las bases
391 FOR n=1 TO 32: LET q=g(n): PRINT AT q,n-1; INK 6;"\i\j"(1+n-2*INT(n/2)): FOR a=q+1 TO 21: PRINT AT a,n-1; INK 6;"\k": NEXT a: NEXT n
392 FOR n=1 TO 4: PRINT AT h(n),o(n)-1; INK 6;"\e"; INK 4;"\::"; INK 6;"\f": NEXT n: RETURN
400 IF m=1 THEN LET vx=-1: PRINT AT x+1,y; PAPER 2; INK 6; FLASH 1;"\::": FOR n=1 TO 10: BEEP .01,n: LET sc=sc+10: PRINT AT 0,6; FN s$(sc): NEXT n: FOR n=10 TO 1 STEP -1: BEEP .01,n: LET sc=sc+10: PRINT AT 0,6; FN s$(sc): NEXT n: LET base=base+1: IF base=4 THEN GO TO 600
401 IF m=1 THEN LET m=0: GO SUB 360: GO TO 210
402 LET fu=fu-1: PRINT #0; AT 0,0;" FUEL "; INK 1;f$(1 TO fu);" ": LET vx=-1: IF fu=0 THEN LET fu=20: GO TO 500
403 RETURN
440 REM bonus por destruir todas las minas de la pantalla
441 IF km<>0 THEN RETURN
442 PRINT AT 10,8; INK 6; BRIGHT 1; FLASH 1;"MINAS DESTRUIDAS"; AT 12,10; INK 5; BRIGHT 1; FLASH 1;"BONUS 10000"
443 FOR n=1 TO 20: LET sc=sc+500: PRINT AT 0,6; FN s$(sc): BEEP .03,n+10: NEXT n: FOR n=1 TO 3: BEEP .1,24: BEEP .1,28: NEXT n
444 PRINT AT 10,8;"                "; AT 12,10;"           ": LET km=-1: RETURN
460 REM nave extra a los 10000 puntos
461 LET ex=1: LET vi=vi+1: PRINT AT 0,27; INK 4;"\b\b\b\b"(1 TO vi): FOR n=1 TO 4: BEEP .05,20: BEEP .05,27: NEXT n: RETURN
470 REM contador de minas que quedan en la pantalla
471 LET d=km*(km>0): PRINT #0; AT 0,28; INK 7; BRIGHT 1;"\c"; ("0"+STR$ d)(LEN STR$ d TO): RETURN
500 IF ATTR(x,y)=71 THEN LET km=km-1: GO SUB 470
501 GO SUB 360: LET base=0: FOR n=1 TO 60 STEP 5: PRINT AT x,y; BRIGHT 1;"\d": BEEP .01,n: PRINT AT x,y; BRIGHT 1;"\h": NEXT n
502 PRINT AT x,y;" ": GO SUB 390
503 GO SUB 440
508 LET vi=vi-1: PRINT AT 0,6; FN s$(sc); AT 0,27;"    "; AT 0,27;INK 3;"\b\b\b\b"(1 TO vi)
509 IF vi=0 THEN GO TO 700
510 IF m=1 THEN LET m=0: LET vx=-1: LET x=h(1)-1: LET y=4: PRINT AT x,y; INK 4;"\b": GO SUB 370: GO TO 210
511 LET vx=-1: LET x=h(1)-1: LET y=4: PRINT AT x,y; INK 4;"\b": GO SUB 370: GO TO 250
600 REM Nivel Completado
610 LET a$=" BASES COMPLETAS  ------ BONUS  3000 ----- FUEL x100 -----"
620 FOR n=1 TO 70: LET a$=a$(2 TO LEN a$)+a$(1): BEEP .0008,60: PRINT AT 21,0;a$(1 TO 31): NEXT n
625 LET sc=sc+3000: PRINT AT 0,6; FN s$(sc): FOR n=fu TO 1 STEP -1: LET sc=sc+250: PRINT AT 0,6; FN s$(sc): PRINT #0; AT 0,0;" FUEL "; INK 1;f$(1 TO n-1);" ": BEEP .03,n+20: NEXT n
630 LET fu=20: PAUSE 50: CLS
640 LET base=0: LET x=19: LET y=4: LET vx=-1: LET m=0: GO TO 200
700 IF sc>hs THEN LET hs=sc
703 PRINT AT 0,0; INK 2;"SCORE "; FN s$(sc); AT 0,15; INK 4;"TOP "; FN s$(hs); AT 0,27;"\b\b\b\b"(1 TO vi)
704 PRINT AT 12,12;"GAME OVER"
705 FOR n=1 TO 400: NEXT n: CLS: GO TO 1000
1000 BORDER 2: PAPER 0: INK 7: CLS
1005 FOR n=5 TO 12: PRINT PAPER 0; INK 0; AT n,0;"                                ": NEXT n
1010 PRINT AT 5,0; FLASH 1; INK 7; PAPER 1; PAPER 0;" \::\::\::  \::\::\::\:: \::\::\::\:: \::\::\::\::   \::\::\::\::\::\::    \::  \:: \::  \:: \::    \::       \::  \::     \::  \:: \::  \:: \::    \::       \::  \::     \::\::\::  \::\::\::\:: \::\::\::\:: \::\::\::     \::  \::     \::  \:: \::  \::    \:: \::       \::  \::     \::  \:: \::  \::    \:: \::       \::  \::     \::\::\::  \::  \:: \::\::\::\:: \::\::\::\::   \::\::\::\::\::\::   "
1015 PRINT AT 4,0; FLASH 1; BRIGHT 1; PAPER 0; INK 7;"                                "
1016 PRINT AT 12,0; FLASH 1; BRIGHT 1; PAPER 0; INK 7;"                                "
1017 PRINT AT 16,1;" © 1986 JAVIER URRUTIA MARTINEZ"
1018 PRINT AT 18,2;"CURSORES: IZQUIERDA / DERECHA"; AT 19,2;"0 o CTRL: DISPARO": PRINT AT 21,3;"PULSE UNA TECLA PARA JUGAR"
1019 IF INKEY$="" THEN GO TO 1019
1020 CLS: GO TO 100

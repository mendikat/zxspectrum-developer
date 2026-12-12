1 REM PARACHUTE: rescata a los paracaidistas antes de que caigan al agua
2 REM @zxdev speed=3
3 DEF FN p$(w)=("00000"+STR$ w)(LEN STR$ w TO )
4 REM (c) Javi Urrutia, 1985-2026
5 GO TO 8000
9 REM marcador (lineas completas para borrar mensajes con FLASH)
10 PRINT #0; AT 0,0; PAPER 1; INK 7; FLASH 0;"PUNTOS "; INK 6;FN p$(sc);"      "; INK 7;"RECORD "; INK 6;FN p$(hs);
11 PRINT #0; AT 1,0; PAPER 1; INK 7; FLASH 0;"NIVEL "; INK 5;lv;"   "; AT 1,10; INK 7;"RESCATES "; INK 5;gc;"/8     ";
12 GO TO 22
20 PRINT #0; AT 0,7; PAPER 1; INK 6;FN p$(sc);: RETURN
21 PRINT #0; AT 1,19; PAPER 1; INK 5;gc;: RETURN
22 PRINT #0; AT 1,27; PAPER 1; INK 2; BRIGHT 1;"\r\r\r\r\r"( TO vi); BRIGHT 0;"     "( TO 5-vi);: RETURN
29 REM avion: avanza una columna a la izquierda; al salir vuelve a entrar por la derecha tras una pausa (y el primer salto de la nueva pasada vuelve a valer 10)
30 LET px=px-1: IF px<-3 THEN LET px=32+INT (RND*12): LET jv=10: RETURN
31 IF px<32 THEN LET t=px*(px>0): PRINT AT 2,t; INK 0;w$(1+t-px TO 4-(px-28)*(px>28))
32 RETURN
34 REM mar: la fila de abajo pasa a la siguiente de sus 4 fases (cada una desplazada 2 pixeles) para que parezca que se mueve
35 LET wf=1+wf-4*(wf=4): PRINT AT 21,3; PAPER 1; INK 5;h$(wf);: RETURN
39 REM dificultad del nivel lv: paracaidistas a la vez, probabilidad de salto y de viento
40 LET mx=lv+1: IF mx>6 THEN LET mx=6
41 LET pd=.3+.07*lv: IF pd>.7 THEN LET pd=.7
42 LET dr=.07*(lv-2)*(lv>2): IF dr>.35 THEN LET dr=.35
43 RETURN
99 REM bucle principal: la barca se mueve en cada vuelta y cada vuelta atiende a uno de los 6 huecos de paracaidista (s: 0 libre, 1 cayendo, 2 chapuzon, 3 aleta); tras el ultimo, el avion. Siempre 6 huecos para que la caida vaya al mismo ritmo en todos los niveles; solo se usan mx
100 LET k=SGN (p(IN 57342+1)+q(IN 61438+1)-z(IN 63486+1)): IF k THEN LET t=bx+k: IF t>2 AND t<30 THEN PRINT AT 20,bx-(k<0);(r$ AND k>0)+(l$ AND k<0): LET bx=t
110 LET i=i+1: IF i<7 THEN GO TO 100+30*s(i)
111 LET i=0: GO SUB 30: GO SUB 35: IF na<mx AND px>3 AND px<30 THEN IF na=0 OR RND<pd THEN GO SUB 350
112 GO TO 100
129 REM paracaidista cayendo: lona en la fila r-1 y hombre en la fila r; con viento se desvia una columna (nunca al llegar a las dos ultimas filas, 18 y 19, para dar tiempo a reaccionar); el hombre mueve las piernas en filas alternas
130 LET r=y(i): LET c=x(i): IF r=19 THEN GO TO 200+50*(c<bx OR c>bx+2)
131 IF dr THEN IF r<17 THEN IF RND<dr THEN LET t=c+INT (RND*3)-1: IF t>2 AND t<32 THEN PRINT AT r-1,c;" ";AT r,c;" ": LET c=t: LET x(i)=t
132 PRINT AT r-1,c;" ";AT r,c; INK u(i);"\a";AT r+1,c; INK 0;m$(r): LET y(i)=r+1: GO TO 100
159 REM tras el chapuzon asoma un tiburon y luego vuelve la ola (si la barca no esta encima)
160 LET c=x(i): LET s(i)=3: IF c<bx OR c>bx+2 THEN PRINT AT 20,c; PAPER 1; INK 0;"\l"
161 GO TO 100
190 LET c=x(i): LET s(i)=0: LET na=na-1: IF c<bx OR c>bx+2 THEN PRINT AT 20,c; PAPER 1; INK 5;"\j"
191 GO TO 100
199 REM rescatado: suma lo que vale segun el orden en que salto del avion (10, 20, 40, 80...), el doble si el viento lo ha apartado de la columna en que salto
200 PRINT AT 18,c;" ";AT 19,c;" ": LET s(i)=0: LET na=na-1: LET sc=sc+o(i)*(1+(c<>j(i))): LET gc=gc+1: GO SUB 20: GO SUB 21: BEEP .01,24: BEEP .01,31: IF sc>=ex THEN GO SUB 210
201 IF gc>=8 THEN GO TO 500
202 GO TO 100
209 REM vida extra a los 10000 puntos (una sola vez)
210 LET ex=1e9: IF vi<5 THEN LET vi=vi+1: GO SUB 22: FOR n=24 TO 36 STEP 4: BEEP .03,n: NEXT n
211 RETURN
249 REM al agua
250 PRINT AT 18,c;" ";AT 19,c;" ";AT 20,c; PAPER 1; INK 7; BRIGHT 1;"\k": LET s(i)=2: LET vi=vi-1: GO SUB 22: BEEP .04,-15: BEEP .06,-25: IF vi=0 THEN GO TO 600
251 GO TO 100
349 REM salta un paracaidista desde el avion al primer hueco libre; cada salto de la pasada vale el doble que el anterior
350 FOR n=1 TO 6: IF s(n) THEN NEXT n: RETURN
351 LET s(n)=1: LET x(n)=px+1: LET j(n)=px+1: LET y(n)=4: LET u(n)=INT (RND*3)+1: LET o(n)=jv: LET jv=jv*2: LET na=na+1: PRINT AT 3,px+1; INK u(n);"\a";AT 4,px+1; INK 0;"\b": BEEP .005,40: RETURN
499 REM nivel superado: mas paracaidistas a la vez, mas saltos y mas viento
500 LET lv=lv+1: LET gc=0: GO SUB 40
501 PRINT #0; AT 1,0; PAPER 1; INK 6; FLASH 1;"           NIVEL ";lv;"               "( TO 15-LEN STR$ lv);: FOR n=0 TO 12 STEP 3: BEEP .05,n+12: NEXT n: GO SUB 11: GO TO 100
599 REM fin de la partida
600 IF sc>hs THEN LET hs=sc
601 PRINT AT 9,8; PAPER 2; INK 7; BRIGHT 1;"                ";AT 10,8;" FIN DE PARTIDA ";AT 11,8;"                "
602 FOR n=20 TO -10 STEP -5: BEEP .1,n: NEXT n: GO SUB 10: PAUSE 150: GO TO 7000
799 REM escenario: cielo, nubes, sol, isla con palmera y mar; el sol y las nubes usan un segundo juego de UDG en 65200 (se apunta UDG alli solo mientras se pintan)
800 BORDER 1: PAPER 5: INK 0: BRIGHT 0: FLASH 0: CLS
801 POKE 23675,176: POKE 23676,254: PRINT AT 0,26; INK 6;"\a\b\c";AT 1,26;"\d\e\f"; INK 7;AT 0,2;"\g\h\i\j\k";AT 1,2;"\l\m\n\o\p";AT 0,18;"\q\r";AT 1,17;"\s\t\u": POKE 23675,88: POKE 23676,255
802 PRINT AT 16,0; INK 4;"\m\p\n";AT 17,1; INK 2;"\o";AT 18,1;"\o";AT 19,0; INK 6;"\.:\::\:.";AT 20,0; PAPER 6;"   ";AT 21,0;"   "
803 PRINT AT 20,3; PAPER 1; INK 5;f$;AT 21,3;h$(wf);: RETURN
899 REM nueva partida
900 LET sc=0: LET vi=3: LET lv=1: LET gc=0: LET jv=10: LET ex=10000: GO SUB 40
905 GO SUB 800: LET na=0: LET i=0: LET px=34: LET bx=15: FOR n=1 TO 6: LET s(n)=0: NEXT n: PRINT AT 20,bx;b$: GO SUB 10
906 PRINT #0; AT 1,0; PAPER 1; INK 6; FLASH 1;"           PREPARADO            ";: FOR n=0 TO 12 STEP 4: BEEP .08,n: NEXT n: GO SUB 11: GO TO 100
6999 REM pantalla de presentacion
7000 GO SUB 800: LET px=34: PRINT AT 20,15;b$
7005 FOR n=5 TO 15: PRINT AT n,3; PAPER 7;"                          ": NEXT n
7010 PRINT AT 6,7; PAPER 7; INK 2;"P A R A C H U T E";AT 8,4; INK 0;"SALVA A LOS PARACAIDISTAS";AT 9,5;"QUE NO CAIGAN AL AGUA"
7014 REM FN dentro de PRINT pierde los colores temporales: se calcula antes
7015 LET a$=FN p$(hs): PRINT AT 11,8; PAPER 7; INK 1;"MUEVE LA BARCA:";AT 12,6;"O/P  o  CURSORES 5/8";AT 13,9; INK 2;"RECORD ";a$
7020 PRINT AT 6,5; PAPER 7; INK 2;"\a";AT 7,5; INK 0;"\b";AT 6,26; INK 3;"\a";AT 7,26; INK 0;"\c"
7025 PRINT AT 15,3; PAPER 7; INK 2; FLASH 1;"PULSA UNA TECLA PARA JUGAR": GO SUB 10
7090 IF INKEY$<>"" THEN GO TO 7090
7091 GO SUB 30: GO SUB 35: PAUSE 3: IF INKEY$="" THEN GO TO 7091
7092 GO TO 900
7999 REM inicializacion: las variables del bucle principal se crean primero porque el BASIC las busca en orden
8000 CLEAR 65199: BORDER 0: PAPER 0: INK 7: CLS : PRINT AT 11,9;"UN MOMENTO..."
8001 LET k=0: LET bx=15: LET t=0: LET i=0: LET r=0: LET c=0
8002 DIM p(256): DIM q(256): DIM z(256): DIM s(6): DIM x(6): DIM y(6): DIM u(6): DIM o(6): DIM j(6)
8003 LET jv=10: LET ex=10000: LET na=0: LET mx=1: LET dr=0: LET px=34: LET sc=0: LET gc=0: LET lv=1: LET vi=3: LET pd=.2: LET n=0: LET hs=0: LET wf=1
8005 RESTORE 9000: FOR n=0 TO 167: READ a: POKE USR "a"+n,a: NEXT n: FOR n=0 TO 167: READ a: POKE 65200+n,a: NEXT n
8009 REM tablas de teclado: valor de IN puerto+1 -> direccion (p: P/O, q: 8 y joystick Sinclair 7/6, z: 5); los bits 5 y 7 del puerto siempre valen 1, asi que solo hacen falta las entradas 161-192 y 225-256
8010 FOR k=0 TO 31: LET e=k-2*INT (k/2): LET f=INT (k/2)-2*INT (k/4): LET g=INT (k/4)-2*INT (k/8): LET a=INT (k/8)-2*INT (k/16): LET h=INT (k/16)
8011 LET e=(e=0)-(f=0): LET g=(g=0)+(a=0)-(h=0): LET h=(h=0): LET t=k+161: LET p(t)=e: LET q(t)=g: LET z(t)=h: LET t=k+225: LET p(t)=e: LET q(t)=g: LET z(t)=h: NEXT k
8019 REM cadenas: avion, barca (con colores dentro) y mar
8020 LET w$="\d\e\f ": LET b$="\{17}\{1}\{19}\{1}\{16}\{6}\g\h\i": LET v$="\{17}\{1}\{19}\{0}\{16}\{5}\j": LET r$=v$+b$: LET l$=b$+v$
8021 LET f$="": DIM h$(4,29): FOR n=1 TO 29: LET f$=f$+"\j": LET h$(1,n)="\q": LET h$(2,n)="\s": LET h$(3,n)="\t": LET h$(4,n)="\u": NEXT n: LET m$="\b\c\b\c\b\c\b\c\b\c\b\c\b\c\b\c\b\c"
8090 GO TO 7000
8999 REM graficos UDG A-U: lona, hombre (2), avion (3), barca (3), ola, chapuzon, aleta, palmera (2), tronco, copa, mar (y sus 3 fases desplazadas S-U), corazon
9000 DATA 60,126,255,165,129,66,36,36
9001 DATA 36,60,24,24,24,36,66,0
9002 DATA 36,60,24,24,24,36,36,0
9003 DATA 0,0,64,71,255,79,64,0
9004 DATA 0,0,56,255,255,255,62,0
9005 DATA 3,7,15,255,252,224,0,0
9006 DATA 0,0,0,0,255,127,63,31
9007 DATA 24,24,126,24,255,255,255,255
9008 DATA 0,0,0,0,255,254,252,248
9009 DATA 0,48,72,135,0,0,12,18
9010 DATA 0,73,42,28,73,42,28,127
9011 DATA 8,24,56,120,120,124,254,0
9012 DATA 0,7,31,127,227,193,128,0
9013 DATA 0,224,248,254,199,131,1,0
9014 DATA 24,24,60,24,24,24,60,24
9015 DATA 0,24,255,255,255,102,102,24
9016 DATA 0,0,6,9,0,96,144,0
9017 DATA 0,108,254,254,124,56,16,0
9018 DATA 0,0,129,66,0,24,36,0
9019 DATA 0,0,96,144,0,6,9,0
9020 DATA 0,0,24,36,0,129,66,0
9099 REM segundo juego de UDG (65200): sol 3x2 (A-F), nube 5x2 (G-P) y nubecilla (Q-U, sin la esquina de arriba a la izquierda)
9100 DATA 0,4,2,0,0,1,1,51
9101 DATA 24,24,0,126,255,255,255,255
9102 DATA 0,32,64,0,0,128,128,204
9103 DATA 51,1,1,0,0,2,4,0
9104 DATA 255,255,255,255,126,0,24,24
9105 DATA 204,128,128,0,0,64,32,0
9106 DATA 0,0,0,0,0,0,0,7
9107 DATA 0,0,15,31,63,127,127,255
9108 DATA 0,3,207,255,255,255,255,255
9109 DATA 0,192,240,248,248,252,255,255
9110 DATA 0,0,0,0,0,0,192,224
9111 DATA 15,31,31,63,31,31,10,0
9112 DATA 255,255,255,255,255,255,170,0
9113 DATA 255,255,255,255,255,255,170,0
9114 DATA 255,255,255,255,255,255,170,0
9115 DATA 240,240,252,254,254,254,168,0
9116 DATA 0,0,0,0,15,63,127,127
9117 DATA 0,0,0,0,0,192,224,224
9118 DATA 0,7,15,15,15,15,2,0
9119 DATA 127,255,255,255,255,255,170,0
9120 DATA 224,240,252,254,254,254,168,0

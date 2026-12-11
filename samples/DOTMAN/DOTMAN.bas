10 REM *** DOTMAN ***
20 REM @zxdev speed=2.5
30 REM (c) 2026 Javier Urrutia Martinez. Version mejorada.
40 REM Teclas: Q arriba, A abajo, O izquierda, P derecha (o 7,6,5,8)
50 REM Dotman no se para: gira o choca contra el muro de ladrillos.
60 REM Come todos los puntos y huye del gusano. El gusano no come
70 REM puntos, pero a veces se come una fruta y crece.
80 REM Cada nivel el gusano es mas rapido y te sigue mejor.
90 GO TO 9000
100 LET a=f(CODE INKEY$+1): IF a THEN LET w=a
110 LET b=y+u(w): LET a=x+v(w): LET z=ATTR (b,a): IF z<>23 THEN LET d=w: GO TO 130
120 LET b=y+u(d): LET a=x+v(d): LET z=ATTR (b,a): IF z=23 THEN GO TO 190
130 IF z=33 THEN GO TO 700
140 LET bl=0: LET an=4-an: PRINT AT y,x;" ";AT b,a; INK 6;c$(d+an): LET y=b: LET x=a: IF m(y,x) THEN GO SUB 500: IF nd=0 THEN GO TO 800
150 GO TO 200
190 IF NOT bl THEN LET bl=1: BEEP .02,-15
195 REM --- El gusano: va hacia Dotman (o sigue recto si se despista) ---
200 LET q=q+1: IF q=sp THEN LET q=0: GO TO 100
210 IF PEEK 23672>ac THEN GO TO 250
220 LET s=4-2*(x>j): LET g=1+2*(y>i): IF ABS (y-i)>ABS (x-j) THEN LET a=s: LET s=g: LET g=a
230 IF ATTR (i+u(s),j+v(s))>33 THEN GO TO 300
240 LET s=g: IF ATTR (i+u(s),j+v(s))>33 THEN GO TO 300
250 LET s=e: IF ATTR (i+u(s),j+v(s))>33 THEN GO TO 300
260 LET s=o(e): IF ATTR (i+u(s),j+v(s))>33 THEN GO TO 300
270 LET s=k(e): IF ATTR (i+u(s),j+v(s))>33 THEN GO TO 300
280 IF LEN w$>6 THEN GO SUB 400
290 GO TO 100
295 REM Avanza: la cabeza deja cuerpo detras. A veces se come la fruta y crece
300 LET b=i+u(s): LET a=j+v(s): IF b=y AND a=x THEN GO TO 700
310 PRINT AT i,j; INK 1;"\j";AT b,a;"\i": LET e=s: LET i=b: LET j=a: LET w$=w$+CHR$ b+CHR$ a: IF m(b,a)>1 THEN IF PEEK 23672<128 THEN LET m(b,a)=0: LET nf=nf-1: LET gr=gr+2*(LEN w$<100): BEEP .03,-5: BEEP .03,-10
320 IF gr THEN LET gr=gr-1: GO TO 100
330 LET a=CODE w$(1): LET b=CODE w$(2): LET w$=w$(3 TO ): PRINT AT a,b;t$(m(a,b)+1): GO TO 100
395 REM --- Quita la cola del gusano y repone lo que habia debajo ---
400 LET a=CODE w$(1): LET b=CODE w$(2): LET w$=w$(3 TO ): PRINT AT a,b;t$(m(a,b)+1): RETURN
445 REM --- Aparece una fruta al azar (las que mas valen salen menos) ---
450 LET b=INT (RND*18)+3: LET a=INT (RND*30)+1: IF m(b,a) OR ATTR (b,a)<>39 OR (b=19 AND a=15) THEN GO TO 450
460 LET r=RND: LET z=2+(r>.5)+(r>.7)+(r>.83)+(r>.92)+(r>.97): LET m(b,a)=z: LET nf=nf+1: PRINT AT b,a;t$(z+1): RETURN
495 REM --- Dotman come un punto o una fruta ---
500 LET a=m(y,x): LET m(y,x)=0: IF a>1 THEN GO TO 520
510 LET sc=sc+10: LET nd=nd-1: LET a$=FN z$(sc): PRINT AT 1,0; PAPER 0; INK 7;a$: BEEP .004,36: IF nf<3 THEN IF PEEK 23672<40 THEN GO SUB 450
515 RETURN
520 LET sc=sc+h(a): LET nf=nf-1: LET a$=FN z$(sc): PRINT AT 1,0; PAPER 0; INK 7;a$: PRINT #0;AT 0,8; INK 6;q$(a);: FOR z=12 TO 12+6*a STEP 6: BEEP .01,z: NEXT z: RETURN
695 REM --- El gusano atrapa a Dotman ---
700 FOR n=1 TO 8: PRINT AT y,x; INK 6;c$(n-4*INT ((n-1)/4)): BEEP .04,24-3*n: NEXT n: PRINT AT y,x; INK 6;"\f": BEEP .3,-12: PRINT AT y,x;" "
710 LET vi=vi-1: GO SUB 1600: IF vi=0 THEN GO TO 3000
720 FOR n=1 TO LEN w$/2: GO SUB 400: NEXT n: GO SUB 1500: GO TO 100
795 REM --- Nivel superado ---
800 LET z=2000*lv: LET sc=sc+z: PRINT #0;AT 0,6; INK 5;"NIVEL SUPERADO! +";z;: FOR n=0 TO 24 STEP 4: BEEP .06,n: NEXT n: PAUSE 75
810 LET lv=lv+1: IF lv/3=INT (lv/3) AND vi<5 THEN LET vi=vi+1
820 PRINT #0;AT 0,0;e$;: GO TO 1000
995 REM --- Prepara un nivel: campo de hierba, muros de ladrillo, puntos y frutas ---
1000 PAPER 4: INK 7: BORDER 0: CLS: DIM m(20,30): LET nf=0
1005 LET sp=(lv+2)*(lv<6): LET ac=120+20*lv: IF ac>245 THEN LET ac=245
1010 PRINT AT 0,0; PAPER 0; INK 5;"PUNTOS   RECORD   NIVEL  VIDAS  ";e$
1020 PRINT AT 2,0; INK 7; PAPER 2;b$;AT 21,0;b$;: FOR n=3 TO 20: PRINT AT n,0; INK 7; PAPER 2;"\h";AT n,31;"\h": NEXT n
1030 FOR n=2 TO lv-(lv-9)*(lv>9): GO SUB 1700: NEXT n
1040 LET nd=40+10*lv: IF nd>150 THEN LET nd=150
1045 FOR n=1 TO nd
1050 LET b=INT (RND*18)+3: LET a=INT (RND*30)+1: IF m(b,a) OR ATTR (b,a)=23 OR (b=19 AND a=15) THEN GO TO 1050
1055 LET m(b,a)=1: PRINT AT b,a;"\g": BEEP .001,b: NEXT n
1060 FOR n=1 TO 3: GO SUB 450: NEXT n
1070 GO SUB 1600: IF lv=1 THEN BEEP .3,0: BEEP .3,4: BEEP .3,0: BEEP .3,2: BEEP .3,-5: PAUSE 5: BEEP .3,-5: BEEP .3,2: BEEP .3,-1: BEEP .5,0
1080 GO SUB 1500: GO TO 100
1495 REM --- Coloca a Dotman y al gusano en la salida ---
1500 LET y=19: LET x=15: LET d=2: LET w=2: LET bl=0: LET an=0: LET q=0: LET gr=0
1510 IF m(y,x) THEN GO SUB 500
1520 PRINT AT y,x; INK 6;c$(d)
1530 LET g=2+lv: IF g>12 THEN LET g=12
1540 LET w$="": LET e=2: LET i=4: LET j=g: FOR n=1 TO g: LET w$=w$+CHR$ 4+CHR$ n: PRINT AT 4,n; INK 1;"\j": NEXT n: PRINT AT 4,g; INK 1;"\i"
1550 PRINT #0;AT 0,11; INK 6;"PREPARADO!";: BEEP .1,12: BEEP .1,19: PAUSE 60: PRINT #0;AT 0,11;"          ";: RETURN
1595 REM --- Marcador ---
1600 LET a$=FN z$(sc): LET k$=FN z$(hs): PRINT AT 1,0; PAPER 0; INK 7;a$;AT 1,9;k$;AT 1,20;lv;AT 1,25; INK 6;l$(1+vi TO 5+vi): RETURN
1695 REM --- Un muro de ladrillos dentro del campo, sin tocar otros muros ---
1700 FOR z=1 TO 30: LET s=INT (RND*2): LET g=2+INT (RND*3): LET b=5+INT (RND*(14+s*(1-g))): LET a=3+INT (RND*(26+(1-s)*(1-g)))
1710 LET ok=1: FOR i=b-1 TO b+s*(g-1)+1: FOR j=a-1 TO a+(1-s)*(g-1)+1: IF ATTR (i,j)=23 THEN LET ok=0
1720 NEXT j: NEXT i: IF NOT ok THEN NEXT z: RETURN
1730 FOR i=b TO b+s*(g-1): FOR j=a TO a+(1-s)*(g-1): PRINT AT i,j; INK 7; PAPER 2;"\h": NEXT j: NEXT i: RETURN
1995 REM --- Graficos UDG A-O ---
2000 RESTORE 2010: FOR n=0 TO 119: READ a: POKE USR "a"+n,a: NEXT n: RETURN
2010 DATA 66,129,129,195,231,255,126,60: REM A Dotman arriba
2020 DATA 62,121,240,224,224,240,121,62: REM B Dotman derecha
2030 DATA 124,158,15,7,7,15,158,124: REM C Dotman izquierda
2040 DATA 60,126,255,231,195,129,129,66: REM D Dotman abajo
2050 DATA 8,16,108,254,254,254,124,40: REM E manzana
2060 DATA 60,126,255,255,255,255,126,60: REM F Dotman boca cerrada
2070 DATA 0,0,0,24,24,0,0,0: REM G punto
2080 DATA 255,128,128,128,255,8,8,8: REM H ladrillo
2090 DATA 60,126,219,219,255,195,126,60: REM I cabeza del gusano
2100 DATA 0,60,126,255,255,126,60,0: REM J cuerpo del gusano
2110 DATA 36,24,126,219,255,110,60,24: REM K fresa
2120 DATA 4,8,60,126,255,255,126,60: REM L naranja
2130 DATA 12,20,34,66,66,231,231,66: REM M cerezas
2140 DATA 24,60,90,126,189,255,126,24: REM N alcachofa
2150 DATA 0,112,136,143,141,117,0,0: REM O llave
2995 REM --- Fin de la partida ---
3000 PRINT AT 11,10; PAPER 0; INK 2; FLASH 1;" GAME OVER ": FOR n=-30 TO 30 STEP 2: BEEP .03,n: NEXT n: PAUSE 50
3010 IF sc>hs THEN LET hs=sc: PRINT AT 13,8; PAPER 0; INK 6;" NUEVO RECORD! ": FOR n=0 TO 24 STEP 6: BEEP .08,n: NEXT n: PAUSE 100
3020 GO TO 4000
3995 REM --- Presentacion ---
4000 BORDER 0: PAPER 0: INK 7: CLS
4010 PRINT AT 2,0; INK 6;"\::\::\::   \::\::  \::\::\::\::\:: \::  \::  \::\::  \::  \::"; AT 3,0;"\::  \:: \::  \::   \::   \::\: \ :\:: \::  \:: \::\:: \::"; AT 4,0;"\::  \:: \::  \::   \::   \::\ :\: \:: \::  \:: \:: \::\::"; AT 5,0;"\::  \:: \::  \::   \::   \::  \:: \::\::\::\:: \::  \::"; AT 6,0;"\::\::\::   \::\::    \::   \::  \:: \::  \:: \::  \::"
4020 PRINT AT 8,6; INK 5;"\j\j\j\j\i   "; INK 6;"\b"; INK 7;" \g \g \g "; INK 2;"\e"
4030 PRINT AT 10,1;"Come todos los puntos y huye";AT 11,1;"del gusano, que te persigue.";AT 12,1;"Las frutas dan puntos, pero el";AT 13,1;"gusano tambien se las come!"
4035 PRINT AT 15,3; INK 2;"\e"; INK 7;" 100  "; INK 3;"\k"; INK 7;" 300  "; INK 6;"\l"; INK 7;" 500";AT 16,3; INK 2;"\m"; INK 7;" 1000 "; INK 5;"\n"; INK 7;" 3000 \o 5000"
4040 PRINT AT 18,5; INK 5;"O-P-Q-A (o cursores)"
4060 PRINT AT 21,3; INVERSE 1;"\* JAVIER URRUTIA MARTINEZ";
4070 PRINT #0;AT 1,8; FLASH 1;"PULSA UNA TECLA";
4080 PAUSE 0: LET sc=0: LET lv=1: LET vi=3: GO TO 1000
8995 REM --- Inicio: variables (las mas usadas primero), tablas y graficos ---
9000 BORDER 0: PAPER 0: INK 7: CLS
9010 LET y=0: LET x=0: LET a=0: LET b=0: LET z=0: LET d=0: LET w=0: LET i=0: LET j=0: LET s=0: LET g=0: LET e=0: LET q=0: LET sp=0: LET ac=0: LET an=0: LET bl=0: LET gr=0: LET nd=0: LET nf=0
9020 DIM f(256): DIM u(4): DIM v(4): DIM o(4): DIM k(4): DIM m(20,30): LET w$=""
9030 LET u(1)=-1: LET u(3)=1: LET v(2)=1: LET v(4)=-1: RESTORE 9110: FOR n=1 TO 4: READ o(n),k(n): NEXT n
9040 RESTORE 9100: FOR n=1 TO 12: READ a$,s: LET f(CODE a$+1)=s: NEXT n
9050 GO SUB 2000
9060 DIM t$(8,5): DIM q$(7,16): DIM h(7): RESTORE 9120: FOR n=1 TO 8: READ a,b,a$: LET t$(n)=CHR$ 16+CHR$ a+CHR$ 19+CHR$ b+a$: NEXT n: FOR n=2 TO 7: READ q$(n),h(n): NEXT n
9070 LET c$="\a\b\d\c\f\f\f\f": LET l$="     \b\b\b\b\b": LET b$="": LET e$="": FOR n=1 TO 32: LET b$=b$+"\h": LET e$=e$+" ": NEXT n
9075 DEF FN z$(n)=("00000"+STR$ n)(LEN STR$ n TO ): REM puntos con 6 cifras (000120). Se calcula antes del PRINT: STR$ borra sus colores
9080 LET hs=0: GO TO 4000
9100 DATA "q",1,"Q",1,"7",1,"p",2,"P",2,"8",2,"a",3,"A",3,"6",3,"o",4,"O",4,"5",4
9110 DATA 2,4,3,1,4,2,1,3
9115 REM Casillas: vacia, punto y frutas (tinta, brillo, grafico). Frutas: nombre y puntos
9120 DATA 7,0," ",7,0,"\g",2,0,"\e",3,0,"\k",6,0,"\l",2,0,"\m",5,0,"\n",7,0,"\o"
9130 DATA "MANZANA +100",100,"FRESA +300",300,"NARANJA +500",500,"CEREZAS +1000",1000,"ALCACHOFA +3000",3000,"LLAVE +5000",5000

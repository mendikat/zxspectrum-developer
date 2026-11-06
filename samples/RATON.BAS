10 REM *** RATON GLOTON ***
11 REM Laberinto para ZX Spectrum 48K
12 REM Teclas: Q arriba, A abajo, O izquierda, P derecha (o 5-8)
13 REM Come las migas y huye de los fantasmas. El queso los asusta.
14 REM Las frutas que salen en el centro dan puntos extra.
20 GO TO 1000
90 REM --- Bucle principal: el raton ---
100 LET h=1-h: LET q=(q+3)*(q+3<qp): LET a=f(CODE INKEY$+1): IF a THEN LET w=a
105 IF z+ft THEN GO SUB 500
110 LET a=x+u(w): LET b=y+v(w): IF m$(b,a)>"-" THEN LET d=w: GO TO 130
120 LET a=x+u(d): LET b=y+v(d): IF m$(b,a)<"." THEN GO TO 200
130 LET a=a+31*(a=1)-31*(a=33): LET e=ATTR (b,a-1): IF e>63 AND e<>134 THEN GO SUB 650: IF dd THEN GO TO 700
140 PRINT AT y,x-1;" ";AT b,a-1;p$(d+4*h): LET x=a: LET y=b: IF m$(y,x)<>"/" THEN GO SUB 540: IF n=0 THEN GO TO 800
190 REM --- Los fantasmas ---
200 FOR i=1 TO 3
210 IF NOT n(sr,q+i) THEN NEXT i: GO TO 100
220 IF t(i) THEN GO SUB 280: NEXT i: GO TO 100
230 LET c=c(i): LET r=r(i): LET a=CODE q$(r,c): LET s=y(a,e(i)): IF s THEN GO TO 260
235 REM Cruce: va hacia el objetivo (o huye si esta asustado)
240 LET s=e(i): LET o=s+2-4*(s>2): LET m=1-2*k(i): LET g=(x+l(i)*u(d)-c)*m: LET j=(y+l(i)*v(d)-r)*m: IF i=3 THEN IF RND<.4 THEN LET g=RND*30-15: LET j=RND*20-10
245 LET b=4-2*(g<0): LET m=3-2*(j<0): IF ABS j>ABS g THEN LET m=b: LET b=3-2*(j<0)
250 IF z(a,b) AND b<>o THEN LET s=b: GO TO 260
252 IF z(a,m) AND m<>o THEN LET s=m: GO TO 260
255 IF NOT z(a,s) THEN LET k$=x$(a): LET s=CODE k$-48+(CODE k$(2)-CODE k$)*(CODE k$-48=o)
260 LET a=c+u(s): LET b=r+v(s): LET c(i)=a: LET r(i)=b: LET e(i)=s: PRINT AT r,c-1;t$(CODE m$(r,c)-44);AT b,a-1;g$(s(i)+3*h): IF a=x AND b=y THEN GO SUB 600: IF dd THEN GO TO 700
270 NEXT i: GO TO 100
280 LET t(i)=t(i)-1+(t(i)=1 AND x=17 AND y=8): IF t(i)=0 THEN PRINT AT 10,12+2*i;" ";AT 8,16;g$(s(i)+3*h): LET c(i)=17: LET r(i)=8: LET e(i)=2+2*(RND>.5)
290 RETURN
490 REM --- Relojes: fruta y efecto del queso ---
500 IF ft THEN LET ft=ft-1: IF ft=0 THEN LET m$(15,17)="/": PRINT AT 15,16;" "
505 IF z=0 THEN RETURN
510 LET z=z-1: IF z=8 THEN FOR i=1 TO 3: LET s(i)=s(i)+k(i): NEXT i
515 IF z=0 THEN FOR i=1 TO 3: LET k(i)=0: LET s(i)=i: NEXT i: LET sr=nr: LET qp=n(sr,13): LET q=0
520 RETURN
530 REM --- Come una miga, un queso o una fruta ---
540 LET a$=m$(y,x): LET m$(y,x)="/": IF a$="0" THEN GO TO 550
542 IF a$="1" THEN LET p=p+fp: LET ft=0: PRINT AT 0,7;p: PRINT #1;AT 0,10; INK 6;"FRUTA +";fp: BEEP .05,24: BEEP .05,31: RETURN
545 LET p=p+10: LET n=n-1: PRINT AT 0,7;p: OUT 254,16*h: IF n=nf THEN LET m$(15,17)="1": PRINT AT 15,16;t$(5): LET ft=60: LET nf=nf-100
547 RETURN
550 LET p=p+50: PRINT AT 0,7;p: LET z=zz: LET pv=100: LET sr=5: LET qp=9: LET q=0: BEEP .02,12: BEEP .02,24: FOR i=1 TO 3: IF t(i)=0 THEN LET k(i)=1: LET s(i)=7: LET e(i)=e(i)+2-4*(e(i)>2)
560 NEXT i: RETURN
590 REM --- Choque con el fantasma i ---
600 IF NOT k(i) THEN LET dd=1: RETURN
610 LET pv=pv*2: LET p=p+pv: PRINT AT 0,7;p;AT r(i),c(i)-1;p$(d+4*h);AT 10,12+2*i;g$(i): FOR o=0 TO 36 STEP 6: BEEP .008,o: NEXT o
620 LET k(i)=0: LET s(i)=i: LET t(i)=rl: LET c(i)=13+2*i: LET r(i)=10: RETURN
650 FOR i=1 TO 3: IF c(i)<>a OR r(i)<>b THEN NEXT i: RETURN
660 GO TO 600
690 REM --- El raton cae ---
700 LET dd=0: FOR o=1 TO 8: PRINT AT y,x-1;p$(o-4*INT ((o-1)/4)): BEEP .03,20-2*o: NEXT o: PRINT AT y,x-1;CHR$ 160: BEEP .2,-10: PRINT AT y,x-1;" ": PAUSE 25
710 FOR i=1 TO 3: PRINT AT r(i),c(i)-1;t$(CODE m$(r(i),c(i))-44): NEXT i: LET ft=0: LET m$(15,17)="/": PRINT AT 15,16;" ": LET l=l-1: IF l=0 THEN GO TO 900
720 GO SUB 1600: GO TO 1500
790 REM --- Laberinto limpio: nivel siguiente ---
800 FOR o=1 TO 12: BORDER 7*(o-2*INT (o/2)): BEEP .04,12+2*o: NEXT o: BORDER 0: PAUSE 25
810 LET lv=lv+1: IF p>=xl AND l<6 THEN LET l=l+1: LET xl=xl+10000
820 GO SUB 1400: GO TO 1500
890 REM --- Fin de la partida ---
900 PRINT AT 13,9; INK 2;"FIN DE PARTIDA": IF p>hi THEN LET hi=p: PRINT AT 15,9; INK 6; FLASH 1;"NUEVO RECORD!"
910 FOR o=12 TO 0 STEP -3: BEEP .15,o: NEXT o: PAUSE 150: GO TO 2000
990 REM --- Preparacion (una sola vez) ---
1000 CLEAR 64999: BORDER 0: PAPER 0: INK 7: BRIGHT 0: FLASH 0: INVERSE 0: OVER 0: CLS
1005 REM Las variables mas usadas se crean primero: asi se encuentran antes
1010 LET a=0: LET b=0: LET x=0: LET y=0: LET i=0: LET c=0: LET r=0: LET s=0: LET o=0: LET h=0: LET q=0: LET qp=6: LET sr=1: LET z=0: LET ft=0: LET d=0: LET w=0: LET e=0: LET g=0: LET j=0: LET m=0: LET k$="": LET p=0: LET n=0: LET dd=0
1020 DIM u(4): DIM v(4): DIM c(3): DIM r(3): DIM e(3): DIM t(3): DIM k(3): DIM s(3): DIM l(3): DIM n(5,13): DIM y(79,4): DIM z(79,4): DIM f(256)
1030 LET u(2)=-1: LET u(4)=1: LET v(1)=-1: LET v(3)=1: LET l(2)=4
1040 LET hi=0: LET lv=1: LET l=3: LET pv=0: LET zz=40: LET xl=10000: LET rl=10: LET nd=0: LET nr=1: LET nf=0: LET fp=100
1045 REM n(fila,turno*3+fantasma) = 1 si ese fantasma se mueve; n(fila,13) = 3 x turnos del ciclo
1046 RESTORE 9700: FOR i=1 TO 5: FOR j=1 TO 13: READ n(i,j): NEXT j: NEXT i
1050 PRINT #1;AT 0,0;"Un momento..."
1055 REM Graficos definidos por el usuario (GDU) A-U, en las lineas DATA 9100-9200
1060 RESTORE 9100: FOR i=0 TO 167: READ a: POKE USR "a"+i,a: NEXT i
1065 REM Fuente propia para dibujar el laberinto de golpe: # - . / 0
1066 FOR i=0 TO 7: POKE 65000+i,PEEK (USR "m"+i): POKE 65080+i,PEEK (USR "p"+i): POKE 65088+i,PEEK (USR "n"+i): POKE 65096+i,0: POKE 65104+i,PEEK (USR "o"+i): NEXT i
1070 LET p$="": FOR i=144 TO 151: LET p$=p$+CHR$ i: NEXT i: LET e$=p$(4)+p$(4)+p$(4)+p$(4)+p$(4)
1080 RESTORE 9300: FOR i=1 TO 12: READ a$,a: LET f(CODE a$+1)=a: NEXT i
1090 DIM t$(5,9): DIM g$(11,9): RESTORE 9400: FOR i=1 TO 14: READ a$,j,a,b,c,e,g: LET k$=CHR$ 16+CHR$ a+CHR$ 17+CHR$ b+CHR$ 19+CHR$ c+CHR$ 18+CHR$ e+CHR$ g: IF a$="t" THEN LET t$(j)=k$
1095 IF a$="g" THEN LET g$(j)=k$
1096 NEXT i
1100 DIM m$(21,33): DIM q$(21,33): DIM x$(79,4): RESTORE 9050: FOR r=1 TO 21: READ a$: LET q$(r)="@"+a$+"@": NEXT r: READ nd
1105 REM Casilla con codigo n (64-79): x$(n) = sus salidas, z(n,s) = 1 si se puede ir hacia s, y(n,s) = por donde sigue un pasillo (0 si es un cruce)
1110 FOR i=0 TO 15: LET z(i+64,1)=i-2*INT (i/2): LET z(i+64,2)=INT (i/2)-2*INT (i/4): LET z(i+64,3)=INT (i/4)-2*INT (i/8): LET z(i+64,4)=(i>7): LET x$(i+64)=("1" AND z(i+64,1))+("2" AND z(i+64,2))+("3" AND z(i+64,3))+("4" AND i>7): NEXT i
1112 FOR m=64 TO 79: LET k$=x$(m): IF k$(3)=" " AND k$(1)<>" " THEN FOR s=1 TO 4: LET o=s+2-4*(s>2): LET a=CODE k$-48: LET b=CODE k$(2)-48: LET y(m,s)=a+(b-a)*(a=o OR b=s): NEXT s
1113 NEXT m
1115 REM Letras A-P de la fuente propia = los 16 graficos de bloques (para el rotulo)
1120 FOR i=0 TO 15: LET a=240*(INT (i/2)-2*INT (i/4))+15*(i-2*INT (i/2)): LET b=240*INT (i/8)+15*(INT (i/4)-2*INT (i/8)): FOR j=0 TO 3: POKE 65240+8*i+j,a: POKE 65244+8*i+j,b: NEXT j: NEXT i
1130 GO TO 2000
1390 REM --- Empieza un nivel ---
1400 CLS: POKE 23606,208: POKE 23607,252: RESTORE 9000: FOR r=1 TO 21: READ a$: LET m$(r)=a$(1)+a$+a$(31): PRINT AT r,1; INK 5;a$;: NEXT r: POKE 23606,0: POKE 23607,60
1405 PRINT AT 2,2;t$(4);AT 2,30;t$(4);AT 17,2;t$(4);AT 17,30;t$(4);AT 9,16;t$(1): LET n=nd: LET nf=nd-70: LET ft=0
1410 PRINT AT 0,0;"PUNTOS";AT 0,7;p;AT 0,14;"MAX";AT 0,18;hi: GO SUB 1600: LET zz=50-5*lv: IF zz<12 THEN LET zz=12
1415 REM Fruta del nivel: puntos y color
1420 RESTORE 9600: FOR i=1 TO lv-(lv-4)*(lv>4): READ fp,a: NEXT i: LET t$(5)=CHR$ 16+CHR$ a+CHR$ 17+CHR$ 0+CHR$ 19+CHR$ 0+CHR$ 18+CHR$ 0+CHR$ (160+i-1)
1425 REM Velocidad de los fantasmas: fila de la tabla n() segun el nivel
1426 LET rl=12-lv: IF rl<3 THEN LET rl=3
1427 LET nr=4: IF lv<7 THEN LET nr=3
1428 IF lv<5 THEN LET nr=2-(lv<3)
1430 RETURN
1490 REM --- Empieza una vida ---
1500 LET x=17: LET y=15: LET d=2: LET w=2: LET z=0: LET q=0: LET sr=nr: LET qp=n(sr,13): LET dd=0
1510 FOR i=1 TO 3: LET k(i)=0: LET s(i)=i: LET c(i)=13+2*i: LET r(i)=10: LET e(i)=2: LET t(i)=(i-1)*rl+1: PRINT AT 10,12+2*i;g$(i): NEXT i
1520 PRINT AT y,x-1;p$(4): PRINT #1;AT 0,0;TAB 31;" ";AT 0,9; INK 6;"NIVEL ";lv;" - LISTO!";AT 1,27;t$(5): BEEP .1,7: BEEP .1,11: BEEP .1,14: BEEP .2,19: BEEP .1,14: BEEP .3,19
1530 PRINT #1;AT 0,0;TAB 31;" ": GO TO 100
1590 REM --- Vidas en pantalla ---
1600 PRINT AT 0,26;"     ";AT 0,26;e$( TO l-1): RETURN
1990 REM --- Pantalla de presentacion ---
2000 BORDER 0: PAPER 0: INK 7: CLS: POKE 23606,208: POKE 23607,252: RESTORE 9500: FOR w=0 TO 7: READ a$: PRINT AT 1+w+(w>3),6-2*(w>3); INK 6-(w>3);a$: NEXT w: POKE 23606,0: POKE 23607,60
2020 PRINT AT 11,3;p$(4);"  TU, EL RATON GLOTON"
2030 PRINT AT 12,3; INK 5;CHR$ 157; INK 7;"  MIGA .............  10"
2040 PRINT AT 13,3; INK 6; FLASH 1;CHR$ 158; FLASH 0; INK 7;"  QUESO ............  50"
2050 PRINT AT 14,6; INK 5;"(asusta a los fantasmas)"
2060 PRINT AT 15,3; INK 2;CHR$ 161; INK 2;CHR$ 162; INK 6;CHR$ 163; INK 4;CHR$ 164; INK 7;" FRUTAS ..  100-1000"
2070 PRINT AT 17,3;g$(1); INK 2;"  BRUMA: te persigue"
2080 PRINT AT 18,3;g$(2); INK 3;"  SOMBRA: se adelanta"
2090 PRINT AT 19,3;g$(3); INK 4;"  ECO: va a su aire"
2095 PRINT AT 21,1;"Q A O P / 5-8";AT 21,19;"MAX ";hi
2100 PRINT #1;AT 1,8; FLASH 1;"PULSA UNA TECLA": PAUSE 0
2110 LET p=0: LET l=3: LET lv=1: LET xl=10000: GO SUB 1400: GO TO 1500
8990 REM --- Laberinto: # muro, - puerta, . miga, 0 queso, / vacio ---
9000 DATA "###############################"
9002 DATA "#0.............#.............0#"
9004 DATA "#.####.###.###.#.###.###.####.#"
9006 DATA "#.............................#"
9008 DATA "#.####.###.#########.###.####.#"
9010 DATA "#......###...........###......#"
9012 DATA "######.###.#########.###.######"
9014 DATA "######...................######"
9016 DATA "######.###.####-####.###.######"
9018 DATA "//////.###.#///////#.###.//////"
9020 DATA "######.###.#///////#.###.######"
9022 DATA "######.###.#########.###.######"
9024 DATA "######...................######"
9026 DATA "######.###.###.#.###.###.######"
9028 DATA "#............../..............#"
9030 DATA "#.###.#.#####.###.#####.#.###.#"
9032 DATA "#0...........................0#"
9034 DATA "#.#####.#####.###.#####.#####.#"
9036 DATA "#.#####.#####.###.#####.#####.#"
9038 DATA "#.............................#"
9040 DATA "###############################"
9048 REM --- Salidas de cada casilla para los fantasmas (@ + 1 arriba, 2 izq, 4 abajo, 8 der) ---
9050 DATA "@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@"
9052 DATA "@LJJJJNJJJNJJJF@LJJJNJJJNJJJJF@"
9054 DATA "@E@@@@E@@@E@@@E@E@@@E@@@E@@@@E@"
9056 DATA "@MJJJJOJJJOJJJKJKJJJOJJJOJJJJG@"
9058 DATA "@E@@@@E@@@E@@@@@@@@@E@@@E@@@@E@"
9060 DATA "@IJJJJG@@@MJJJJJJJJJG@@@MJJJJC@"
9062 DATA "@@@@@@E@@@E@@@@@@@@@E@@@E@@@@@@"
9064 DATA "@@@@@@MJJJOJJJJJJJJJOJJJG@@@@@@"
9066 DATA "@@@@@@E@@@E@@@@@@@@@E@@@E@@@@@@"
9068 DATA "@@@@@@E@@@E@LNNNNNF@E@@@E@@@@@@"
9070 DATA "@@@@@@E@@@E@IKKKKKC@E@@@E@@@@@@"
9072 DATA "@@@@@@E@@@E@@@@@@@@@E@@@E@@@@@@"
9074 DATA "@@@@@@MJJJOJJJNJNJJJOJJJG@@@@@@"
9076 DATA "@@@@@@E@@@E@@@E@E@@@E@@@E@@@@@@"
9078 DATA "@LJJJNKNJJKJJNKJKNJJKJJNKNJJJF@"
9080 DATA "@E@@@E@E@@@@@E@@@E@@@@@E@E@@@E@"
9082 DATA "@MJJJKJOJJJJJOJJJOJJJJJOJKJJJG@"
9084 DATA "@E@@@@@E@@@@@E@@@E@@@@@E@@@@@E@"
9086 DATA "@E@@@@@E@@@@@E@@@E@@@@@E@@@@@E@"
9088 DATA "@IJJJJJKJJJJJKJJJKJJJJJKJJJJJC@"
9090 DATA "@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@"
9095 DATA 260
9098 REM --- GDU: A-H raton, I-L fantasma, M muro, N miga, O queso, P puerta, Q estrella, R-U frutas ---
9100 DATA 24,60,126,189,60,60,24,8
9105 DATA 0,48,252,222,255,127,37,0
9110 DATA 8,24,60,60,189,126,60,24
9115 DATA 0,12,63,123,255,254,164,0
9120 DATA 24,60,126,189,60,60,24,16
9125 DATA 0,48,252,222,255,127,20,1
9130 DATA 16,24,60,60,189,126,60,24
9135 DATA 0,12,63,123,255,254,40,128
9140 DATA 60,126,153,153,255,255,255,182
9145 DATA 60,126,153,153,255,255,255,109
9150 DATA 60,126,255,219,255,171,213,182
9155 DATA 60,126,255,219,255,171,213,109
9160 DATA 255,16,16,16,255,128,128,128
9165 DATA 0,0,0,24,24,0,0,0
9170 DATA 0,3,15,55,255,190,239,255
9175 DATA 0,0,0,255,255,0,0,0
9180 DATA 16,84,56,238,56,84,16,0
9185 DATA 12,18,33,99,247,247,99,0
9190 DATA 36,24,110,255,187,126,44,24
9195 DATA 8,24,60,126,253,255,126,60
9200 DATA 8,16,110,255,253,255,126,36
9295 REM --- Teclas y direccion (1 arriba, 2 izquierda, 3 abajo, 4 derecha) ---
9300 DATA "q",1,"Q",1,"7",1,"o",2,"O",2,"5",2,"a",3,"A",3,"6",3,"p",4,"P",4,"8",4
9395 REM --- Colores: tipo,num,tinta,papel,brillo,parpadeo,caracter ---
9400 DATA "t",1,3,0,0,0,159,"t",2,5,0,0,0,157,"t",3,7,0,0,0,32,"t",4,6,0,0,1,158
9410 DATA "g",1,2,0,1,0,152,"g",2,3,0,1,0,152,"g",3,4,0,1,0,152
9420 DATA "g",4,2,0,1,0,153,"g",5,3,0,1,0,153,"g",6,4,0,1,0,153
9430 DATA "g",7,1,0,1,0,154,"g",8,7,0,1,1,154,"g",10,1,0,1,0,155,"g",11,7,0,1,1,155
9490 REM --- Rotulo RATON GLOTON ---
9500 DATA "EMMAAMMAMMMIAMMAEAAI"
9502 DATA "FAAKFAAKAFAAFAAKFGAK"
9504 DATA "FDHAFDDKAFAAFAAKFAGK"
9506 DATA "BAACBAACABAAADDABAAC"
9508 DATA "AMMAEAAAAMMAMMMIAMMAEAAI"
9510 DATA "FAACFAAAFAAKAFAAFAAKFGAK"
9512 DATA "FADKFAAAFAAKAFAAFAAKFAGK"
9514 DATA "ADDABDDCADDAABAAADDABAAC"
9595 REM --- Frutas por nivel: puntos, color (cereza, fresa, naranja, manzana) ---
9600 DATA 100,2,300,2,500,6,1000,4
9695 REM --- Velocidad: 1/2, 2/3, 3/4, completa y asustados (1/3) ---
9700 DATA 1,0,1,0,1,0,0,0,0,0,0,0,6
9710 DATA 0,1,1,1,0,1,1,1,0,0,0,0,9
9720 DATA 0,1,1,1,0,1,1,1,0,1,1,1,12
9730 DATA 1,1,1,0,0,0,0,0,0,0,0,0,3
9740 DATA 1,0,0,0,1,0,0,0,1,0,0,0,9

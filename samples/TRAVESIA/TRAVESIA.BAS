5 REM (c) Javi Urrutia, 1985-2026
10 DEF FN s$(w)=("00000"+STR$ w)(LEN STR$ w TO)
15 DEF FN v$(w)=("0"+STR$ w)(LEN STR$ w TO)
20 CLEAR 64999: LET hi=0: GO TO 40
25 BEEP .1,b-a
30 PRINT OVER 1; PAPER 8; INK 8; AT a,y2;"": RETURN
40 PRINT AT 1,9;"###TRAVESIA###"; AT 11,5; INK 2; FLASH 1;"UN MOMENTO, POR FAVOR"; INK 0; FLASH 0
41 PRINT AT 21,0;" © 1985 JAVIER URRUTIA MARTINEZ "
50 FOR a=65000 TO 65250
60 READ b: POKE a,b: NEXT a
70 DATA 14,8,229,17,31,0,25,126,237,82,31,6,32,126,31,119,35,16,250,225,36,13,32,234,201
80 DATA 14,8,175,229,17,31,0,237,82,126,25,23,6,32,126,23,119,43,16,250,225,36,13,32,233,201
90 DATA 33,95,64,205,1,254,33,128,64,205,232,253,33,128,64,205,232,253,33,223,64,205,1,254,33,0,72,205,232,253,33,0,72,205,232,253,33,0,72,205,232,253
100 DATA 58,121,92,0,0,0,0,0,0,0,230,2,40,20,33,64,72,205,232,253,33,64,72,205,232,253,33,64,72,205,232,253,24,18,33,95,72,205,1,254,33,95,72,205,1,254,33,95,72,205,1,254
110 DATA 33,128,72,205,232,253,33,192,72,205,232,253,33,192,72,205,232,253,33,31,80,205,1,254,33,31,80,205,1,254,33,95,80,205,1,254,201
120 DATA 33,128,72,205,232,253,33,192,72,205,232,253,33,31,60,205,1,254,33,95,80,205,1,254,201
130 DATA 33,95,64,205,1,254,33,128,64,205,232,253,33,0,72,205,232,253,201
140 DATA 33,95,64,205,1,254,33,223,64,205,1,254,33,128,72,205,232,253,33,192,72,205,232,253,201
150 LET a=PEEK 23675+256*PEEK 23676
160 FOR b=a TO a+167
170 READ c: POKE b,c: NEXT b
180 DATA 15,18,34,127,255,255,40,16,128,64,32,254,254,255,40,16
190 DATA 127,127,127,127,127,255,21,8,254,254,254,254,255,255,64,128
200 DATA 0,248,196,196,254,254,40,16,24,24,36,126,60,90,165,66
210 DATA 56,40,146,124,56,56,40,108,1,2,4,127,127,255,20,8
220 DATA 240,72,68,254,255,255,20,8,0,31,35,35,127,127,20,8
230 DATA 127,127,127,127,255,255,2,1,254,254,254,254,254,255,168,16
240 DATA 16,41,199,0,38,0,0,0,0,68,255,68,68,255,68,0
250 DATA 0,34,85,143,151,163,160,0,0,68,170,241,233,197,5,0
260 DATA 16,16,16,254,63,31,15,7,0,0,0,0,30,255,255,255
270 DATA 96,124,84,120,127,255,254,252,0,0,3,2,15,63,255,0,6,12,152,240,224,85,255,0
280 GO SUB 2000
400 BRIGHT 1: PAPER 5: INK 0: BORDER 5: CLS
420 PRINT PAPER 4; AT 10,0;"          \o\p               "
430 LET lives=3: LET score=0: LET home=0
440 POKE 65181,201: POKE 65206,201: POKE 65225,201
450 PRINT AT 0,0; PAPER 4;"\n\n\n\n"; PAPER 7;" "; PAPER 4;"\n\n\n\n\n\n"; PAPER 7;" "; PAPER 4;"\n\n\n\n\n\n\n"; PAPER 7;" "; PAPER 4;"\n\n\n\n\n\n\n"; PAPER 7;" "; PAPER 4;"\n\n\n\n"
455 IF home<>0 THEN GO TO 660
460 PRINT PAPER 4; INK 5;"\{20}\{1}\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\''\{20}\{0}"
470 PRINT " \q\r\r\r\s   \q\r\r\r\s    \q\r\r\s   \q\r\r\s   "
480 PRINT INK 7;"    \m\m\m     \m\m\m\m\m     \m\m\m      \m"
490 PRINT INK 2;"  \t\u     \t\u     \t\u   \t\u      \t\u"
500 PRINT INK 7;"\m\m   \m      \m\m\m\m\m        \m\m\m    "
510 PRINT INK 1;"\r\s     \q\r\r\s      \q\r\r\r\r\s     \q\r\r\r"
520 PRINT INK 7;"   \m\m  \m\m\m\m\m   \m\m      \m\m\m      "
530 PRINT "\u         \t\u     \t\u      \t\u    \t"
540 PRINT PAPER 4;"\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n"
550 PRINT PAPER 0; INK 7; AT 11,0;"\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n"
560 PRINT PAPER 0; INK 3;" \a\b \f  \a\b  \c\d\c\d\e \f \f   \c\d\e      "
570 PRINT PAPER 0; INK 7;"--------------------------------"
580 PRINT PAPER 0; INK 5;" \a\b    \a\b    \a\b  \a\b        \a\b   "
590 PRINT PAPER 0; INK 7;"================================"
600 PRINT PAPER 0; INK 4;"\i     \h\i   \h\i       \h\i         \h"
610 PRINT PAPER 0; INK 7;"--------------------------------"
620 PRINT PAPER 0; INK 6;"\k\l   \h\i  \h\i \f  \f  \j\k\l\k\l   \f    \j"
630 PRINT PAPER 4;"\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n"
640 PRINT PAPER 4;"                                "
650 PRINT AT 21,0; PAPER 1; INK 7;" PUNTOS      VIDAS      RECORD  ";
655 PRINT #1; AT 0,0; PAPER 1; INK 6;"                                "; AT 0,1;FN s$(score); AT 0,14;FN v$(lives); AT 0,24;FN s$(hi);
660 LET x1=20: LET y1=16: LET x2=x1: LET y2=y1: LET m=0
670 PRINT PAPER 8; INK 8; AT x1,y1;" "
680 RANDOMIZE USR 65051
690 IF SCREEN$(x2,y2)=" " THEN GO TO 880
700 LET a=x2: FOR b=25 TO 35: GO SUB 25: GO SUB 25: NEXT b
730 FOR a=x2 TO 20 STEP 2: GO SUB 25: GO SUB 25: NEXT a
740 LET lives=lives-1: PRINT #1; AT 0,14; PAPER 1; INK 6;FN v$(lives);
750 LET x2=20: LET m=0
760 IF lives<>0 THEN GO TO 680
770 IF score>hi THEN LET hi=score
790 PRINT FLASH 1; PAPER 7; BRIGHT 1; AT 12,0;"              FIN               "
800 PAUSE 150: GO TO 280
880 IF x2<>0 THEN GO TO 1050
890 PRINT PAPER 8; INK 8; AT x1,y1;" ": PRINT AT x2,y2;"\g"
900 RESTORE 920
910 FOR a=1 TO 6: READ b,c: BEEP b,c: NEXT a
920 DATA .1,11,.1,11,.8,16,.05,11,.05,16,.05,11,.05,16,1,20
930 LET home=home+1: LET score=score+1000: PRINT #1; AT 0,1; PAPER 1; INK 6;FN s$(score);
950 IF home/4<>INT(home/4) THEN GO TO 660
953 REM nivel completado (cada 4 casas): bonus de 5000*nivel
955 LET nv=home/4: LET score=score+5000*nv: PRINT #1; AT 0,1; PAPER 1; INK 6;FN s$(score);: PRINT #1; AT 1,0; PAPER 2; INK 7; FLASH 1;"   NIVEL ";FN v$(nv);"   BONUS ";FN s$(5000*nv);"   ";
957 PAUSE 150: PRINT #1; AT 1,0; PAPER 5; INK 0; FLASH 0;"                               ";
960 IF home=4 THEN POKE 65181,0
970 IF home=8 THEN POKE 65206,0
980 IF home=12 THEN POKE 65225,0
985 IF home>36 THEN GO TO 450
990 LET a=RND*31
1000 LET a=a+1
1005 IF a>31 THEN LET a=0
1010 IF SCREEN$(10,a)="" THEN GO TO 1000
1030 PRINT PAPER 4; AT 10,a;"\o\p"
1035 RESTORE 920: FOR a=1 TO 8: READ b,c: BEEP b,c: NEXT a
1040 GO TO 450
1050 PRINT PAPER 8; INK 8; AT x2,y2;"\g"
1060 LET x1=x2: LET y1=y2
1070 REM teclas: Q/7 arriba, A/6 abajo, O/5 izquierda, P/8 derecha (cursores con o sin CAPS SHIFT)
1075 LET k$=INKEY$: IF k$="" THEN GO TO 670
1080 LET k=CODE k$: IF NOT (k=113 OR k=81 OR k=55 OR k=11) THEN GO TO 1090
1082 REM paso p (1..10): solo puntua si es una fila nueva (p>m), y suma 10*p
1085 BEEP .001,33: LET x2=x2-2: LET p=(20-x2)/2: IF p>m THEN LET m=p: LET score=score+10*p: PRINT #1; AT 0,1; PAPER 1; INK 6;FN s$(score);
1088 GO TO 670
1090 IF k=97 OR k=65 OR k=54 OR k=10 THEN IF x2<20 THEN LET x2=x2+2: GO TO 670
1100 LET y2=y2+((k=112 OR k=80 OR k=56 OR k=9) AND y2<>31)-((k=111 OR k=79 OR k=53 OR k=8) AND y2<>0)
1110 GO TO 670
2000 REM pantalla de presentacion
2010 BORDER 0: PAPER 0: INK 7: BRIGHT 0: FLASH 0: OVER 0: CLS
2020 PRINT AT 0,0; PAPER 4; INK 0;"\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n"
2030 PRINT BRIGHT 1; INK 6; AT 2,0;"\..\..\..\. \ .\..\..  \..\.. \ .  \. \ .\..\..\.  \..\..  \..\..\.  \..\.. "; AT 3,0;" \ :  \ :  \: \ :  \: \ :  \: \ :\..\.. \ '\..\..   \:  \ :  \: "
2040 PRINT BRIGHT 1; INK 2; AT 4,0;" \ :  \ :\''\': \ :\''\''\: \ '\. \ .\' \ :   \ .  \:   \:  \ :\''\''\: "; AT 5,0;" \ '  \ '  \' \ '  \'  \ '\'  \ '\''\''\'  \''\''  \''\''\' \ '  \' "
2050 PRINT AT 7,2; INK 5;"CRUZA LA CARRETERA Y EL RIO"
2060 PRINT AT 9,0; PAPER 5; INK 1;" \q\r\r\s    \q\r\r\r\s     \q\r\r\s    \q\r\s  "
2070 PRINT AT 10,0; PAPER 5; INK 7;"   \m\m\m      \m\m\m\m     \m\m\m     "
2080 PRINT AT 11,0; PAPER 4; INK 0;"\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n"
2090 PRINT AT 12,0; PAPER 0; INK 7;"                                "
2100 PRINT AT 13,0; PAPER 0; INK 7;"--------------------------------"
2110 PRINT AT 14,0; PAPER 0; INK 6;"   \k\l      \j\k\l       \f      \j"
2120 PRINT AT 15,0; PAPER 4; INK 0;"                                "; AT 15,15;"\g"
2130 PRINT AT 17,2; INK 4;"TECLAS:  O-P-Q-A  o  CURSORES"
2140 PRINT AT 18,2;"Q/7 ARRIBA    A/6 ABAJO"; AT 19,2;"O/5 IZQUIERDA P/8 DERECHA"
2150 PRINT AT 20,2; INK 5;"VIDAS: 3      RECORD: "; INK 6;FN s$(hi)
2160 PRINT AT 21,0; INK 3;" © 1985 JAVIER URRUTIA MARTINEZ "
2170 LET cx=0: LET t=1
2180 IF INKEY$<>"" THEN GO TO 2180
2190 PRINT AT 12,cx; PAPER 0; INK 3;" \a\b": LET cx=cx+1: IF cx>29 THEN PRINT AT 12,29; PAPER 0;"   ": LET cx=0
2200 LET t=t+1-6*(t=7): PRINT AT 16,2; BRIGHT 1; INK t;"PULSA UNA TECLA PARA EMPEZAR"
2210 IF INKEY$="" THEN GO TO 2190
2220 PRINT AT 16,2; FLASH 1; INK 7;"PULSA UNA TECLA PARA EMPEZAR"
2230 RESTORE 920: FOR a=1 TO 6: READ b,c: BEEP b,c: NEXT a
2240 RETURN

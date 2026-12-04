namespace ZxSpectrum.Ide;

public static class Samples
{
    public static string Demo => Loc.IsEnglish ? DemoEnglish : DemoSpanish;

    private const string DemoEnglish = """
        10 REM ZX Developer demo
        20 BORDER 1: PAPER 1: INK 7: CLS
        30 PRINT AT 1,3; BRIGHT 1;"Hello from ZX Developer"
        40 FOR i=0 TO 7
        50 PRINT AT 4+i,3; PAPER i; INK 9;"  Colour ";i;"  "
        60 NEXT i
        70 PLOT 140,10: DRAW 60,0: DRAW 0,25: DRAW -60,0: DRAW 0,-25
        80 CIRCLE 220,100,25
        90 DEF FN c(x)=x*x
        100 PRINT AT 14,3;"The square of 12 is ";FN c(12)
        110 PRINT AT 21,0; FLASH 1;"Press a key"
        120 PAUSE 0
        130 GO TO 20

        """;

    private const string DemoSpanish = """
        10 REM Demo de ZX Developer
        20 BORDER 1: PAPER 1: INK 7: CLS
        30 PRINT AT 1,3; BRIGHT 1;"Hola desde ZX Developer"
        40 FOR i=0 TO 7
        50 PRINT AT 4+i,3; PAPER i; INK 9;"  Color ";i;"  "
        60 NEXT i
        70 PLOT 140,10: DRAW 60,0: DRAW 0,25: DRAW -60,0: DRAW 0,-25
        80 CIRCLE 220,100,25
        90 DEF FN c(x)=x*x
        100 PRINT AT 14,3;"El cuadrado de 12 es ";FN c(12)
        110 PRINT AT 21,0; FLASH 1;"Pulsa una tecla"
        120 PAUSE 0
        130 GO TO 20

        """;
}

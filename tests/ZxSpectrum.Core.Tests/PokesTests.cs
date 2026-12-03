using ZxSpectrum.Core.Cheats;

namespace ZxSpectrum.Core.Tests;

public class PokesTests
{
    [Fact]
    public void ParsePokFile_ReadsTrainersAndStopsAtY()
    {
        var trainers = Pokes.ParsePokFile("""
            NVidas infinitas
            M  8 35136   0  53
            Z  8 35137   0  61
            NEmpezar en el nivel
            Z  8 40000 256   1
            NSolo 128K
            Z  1 50000   0   0
            Y
            NDespues de Y
            Z  8 30000   0   0
            """);

        Assert.Equal(3, trainers.Count);
        Assert.Equal("Vidas infinitas", trainers[0].Name);
        Assert.Equal([new Poke(8, 35136, 0, 53), new Poke(8, 35137, 0, 61)], trainers[0].Pokes);
        Assert.False(trainers[0].AsksValue);
        Assert.True(trainers[1].AsksValue);
        Assert.True(trainers[0].Works48K);
        Assert.False(trainers[2].Works48K);
    }

    [Fact]
    public void ParsePokFile_BadNumber_Throws()
    {
        Assert.Throws<FormatException>(() => Pokes.ParsePokFile("NX\nZ 8 abc 0 0\n"));
    }

    [Fact]
    public void ParseTyped_AcceptsSeveralForms()
    {
        var pokes = Pokes.ParseTyped("""
            POKE 35136,0: POKE 35137,1
            ; comentario
            #8940 2
            0x8941, 3
            $8942,4
            """, out var errors);

        Assert.Empty(errors);
        Assert.Equal([(35136, (byte)0), (35137, (byte)1), (0x8940, (byte)2), (0x8941, (byte)3), (0x8942, (byte)4)], pokes);
    }

    [Fact]
    public void ParseTyped_ReportsBadLines()
    {
        var pokes = Pokes.ParseTyped("POKE 100,0\nPOKE 40000,300\nhola\nPOKE 40000,7", out var errors);

        Assert.Equal([(40000, (byte)7)], pokes);
        Assert.Equal(3, errors.Count);
        Assert.StartsWith("Línea 1:", errors[0]);
        Assert.StartsWith("Línea 3:", errors[2]);
    }
}

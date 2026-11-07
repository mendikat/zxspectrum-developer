using ZxSpectrum.Core.Assistant;

namespace ZxSpectrum.Core.Tests;

public class BasicPatchTests
{
    private const string Program = "10 REM hola\n20 PRINT \"A\"\n\n40 GO TO 20\n";

    [Fact]
    public void Extract_ReadsOnlyBasicBlocks()
    {
        string reply = """
            Cambio la línea 20 y añado la 30:

            ```zxbasic
            20 PRINT "B"
            30 BEEP .1,0
            ```

            Ejemplo en Python (no es un cambio):
            ```python
            10 print(1)
            ```
            """;
        var patch = BasicPatch.Extract(reply);
        Assert.Equal([new PatchLine(20, "PRINT \"B\""), new PatchLine(30, "BEEP .1,0")], patch);
    }

    [Fact]
    public void Extract_NoBlock_NoChanges() =>
        Assert.Empty(BasicPatch.Extract("La línea 20 imprime una A en pantalla."));

    [Fact]
    public void Apply_ReplacesAddsAndDeletes()
    {
        var patch = BasicPatch.Parse("20 PRINT \"B\"\n30 BEEP .1,0\n10\n5 CLS");
        var result = BasicPatch.Apply(Program, patch);

        Assert.Equal("5 CLS\n20 PRINT \"B\"\n\n30 BEEP .1,0\n40 GO TO 20\n", result.NewSource);
        Assert.Equal(
            [PatchChangeKind.Added, PatchChangeKind.Deleted, PatchChangeKind.Changed, PatchChangeKind.Added],
            result.Changes.Select(c => c.Kind));
        Assert.Equal([5, 10, 20, 30], result.Changes.Select(c => c.Number));
    }

    [Fact]
    public void Apply_UnchangedLineIsNotReported()
    {
        var result = BasicPatch.Apply(Program, BasicPatch.Parse("20 PRINT \"A\""));
        Assert.Equal(Program, result.NewSource);
        Assert.Empty(result.Changes);
    }

    [Fact]
    public void Apply_DeleteRange()
    {
        var result = BasicPatch.Apply(Program, BasicPatch.Parse("BORRAR 15-40"));
        Assert.Equal("10 REM hola\n\n", result.NewSource);
        Assert.Equal([20, 40], result.Changes.Select(c => c.Number));
    }

    [Fact]
    public void Apply_ToEmptyProgram()
    {
        var result = BasicPatch.Apply("", BasicPatch.Parse("20 GO TO 10\n10 PRINT 1"));
        Assert.Equal("10 PRINT 1\n20 GO TO 10\n", result.NewSource);
    }
}

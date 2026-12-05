using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Help;
using ZxSpectrum.Core.Localization;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Tests;

public class HelpTests
{
    private static BasicHelp Help => BasicHelp.Instance;

    [Fact]
    public void EveryKeyword_HasAHelpPage()
    {
        var missing = BasicKeywords.All.Where(k => Help.ForKeyword(k) == null).ToList();
        Assert.True(missing.Count == 0, "Sin ayuda: " + string.Join(", ", missing));
    }

    [Fact]
    public void EveryRomReport_HasAnExplanation()
    {
        for (int code = 0; code < 28; code++)
        {
            var error = Help.FindError(code);
            Assert.NotNull(error);
            Assert.Equal(Reports.RomMessage(code), $"{error!.Code} {error.Message}");
        }
    }

    [Fact]
    public void Ids_AreUnique_AndLinksPointToExistingPages()
    {
        var ids = Help.Entries.Select(e => e.Id).ToList();
        Assert.Equal(ids.Count, ids.Distinct(StringComparer.OrdinalIgnoreCase).Count());

        foreach (var entry in Help.Entries)
        {
            foreach (var related in entry.Related)
                Assert.True(Help.Find(related) != null, $"{entry.Id}: enlace roto a «{related}»");
            foreach (var code in entry.Errors)
                Assert.True(Help.FindError(code) != null, $"{entry.Id}: error desconocido «{code}»");
            Assert.False(string.IsNullOrWhiteSpace(entry.Summary), $"{entry.Id}: sin resumen");
            Assert.NotEmpty(entry.Description);
        }
        foreach (var error in Help.Errors)
            foreach (var related in error.Related)
                Assert.True(Help.Find(related) != null, $"error {error.Code}: enlace roto a «{related}»");
    }

    public static TheoryData<string, string> AllExamples()
    {
        var data = new TheoryData<string, string>();
        foreach (var entry in BasicHelp.Instance.Entries)
            foreach (var example in entry.Examples)
                data.Add($"{entry.Id}: {example.Title}", example.Code);
        foreach (var error in BasicHelp.Instance.Errors)
            if (error.Example is { } example)
                data.Add($"error {error.Code}: {example.Title}", example.Code);
        return data;
    }

    [Theory]
    [MemberData(nameof(AllExamples))]
    public void EveryExample_IsValidBasic(string name, string code)
    {
        var compilation = BasicCompiler.Analyze(code);
        Assert.False(compilation.HasErrors, name + "\n" + string.Join("\n", compilation.Diagnostics));
    }

    [Theory]
    [InlineData("2", "10 PRINT puntos")]
    [InlineData("3", null)]
    [InlineData("6", null)]
    [InlineData("A", null)]
    [InlineData("B", null)]
    [InlineData("C", null)]
    [InlineData("E", null)]
    [InlineData("K", null)]
    [InlineData("P", null)]
    [InlineData("Q", null)]
    public void ErrorExamples_ReallyProduceThatReport(string code, string? expectedSource)
    {
        var error = Help.FindError(code)!;
        if (expectedSource != null) Assert.Equal(expectedSource, error.Example!.Code);

        var zx = new Spectrum48();
        zx.Boot();
        zx.LoadBasicProgram(BasicCompiler.Analyze(error.Example!.Code).ToProgramBytes());
        zx.TypeRun();
        for (int i = 0; i < 150 && !(zx.IsWaitingForCommand && !zx.Injector.IsBusy && i > 20); i++) zx.RunFrame();

        Assert.Equal(error.Number, zx.LastReportCode);
    }

    [Fact]
    public void Search_FindsByKeywordAndByMeaning()
    {
        Assert.Equal("print", ((HelpEntry)Help.Search("print")[0]).Id);
        Assert.Contains(Help.Search("aleatorio"), r => r is HelpEntry { Id: "rnd" });
        Assert.Contains(Help.Search("division cero"), r => r is HelpError { Code: "6" });
        Assert.Contains(Help.Search("tecla pulsada"), r => r is HelpEntry { Id: "inkey" });
    }

    [Theory]
    [InlineData(Language.Spanish, "velocidad juego")]
    [InlineData(Language.Spanish, "@zxdev")]
    [InlineData(Language.English, "speed game")]
    [InlineData(Language.English, "@zxdev")]
    public void ZxdevSpeed_IsExplainedAndItsExamplesSetTheSpeed(Language language, string query)
    {
        var help = BasicHelp.Load(language);
        Assert.Contains(help.Search(query), r => r is HelpEntry { Id: "velocidad" });

        var entry = help.Search("@zxdev").OfType<HelpEntry>().First(e => e.Id == "velocidad");
        double[] speeds = [.. entry.Examples.Select(e => BasicCompiler.Analyze(e.Code))
            .Select(c => { Assert.Empty(c.Diagnostics); return c.Directives.Speed!.Value; })];
        Assert.Equal([3, 0.2], speeds);
    }
}

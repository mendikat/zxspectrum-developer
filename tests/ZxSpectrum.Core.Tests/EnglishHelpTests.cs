using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Help;
using ZxSpectrum.Core.Localization;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Tests;

/// <summary>The English BASIC reference (Help/en) must cover the same pages as the Spanish one.</summary>
public class EnglishHelpTests
{
    private static readonly BasicHelp English = BasicHelp.Load(Language.English);
    private static readonly BasicHelp Spanish = BasicHelp.Load(Language.Spanish);

    [Fact]
    public void HasTheSamePagesAndErrorsAsSpanish()
    {
        Assert.Equal(Spanish.Entries.Select(e => e.Id), English.Entries.Select(e => e.Id));
        Assert.Equal(Spanish.Errors.Select(e => e.Code), English.Errors.Select(e => e.Code));
        foreach (var entry in English.Entries)
        {
            var spanish = Spanish.Find(entry.Id)!;
            Assert.Equal(spanish.Names, entry.Names);
            Assert.Equal(spanish.Related, entry.Related);
            Assert.Equal(spanish.Errors, entry.Errors);
            Assert.Equal(spanish.Examples.Count, entry.Examples.Count);
        }
    }

    [Fact]
    public void EveryKeywordAndReport_IsExplained()
    {
        Assert.All(BasicKeywords.All, k => Assert.NotNull(English.ForKeyword(k)));
        for (int code = 0; code < 28; code++)
            Assert.Equal(Reports.RomMessage(code), $"{English.FindError(code)!.Code} {English.FindError(code)!.Message}");
    }

    public static TheoryData<string, string> AllExamples()
    {
        var data = new TheoryData<string, string>();
        foreach (var entry in English.Entries)
            foreach (var example in entry.Examples)
                data.Add($"{entry.Id}: {example.Title}", example.Code);
        foreach (var error in English.Errors)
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

    [Fact]
    public void Search_FindsByMeaning()
    {
        Assert.Equal("print", ((HelpEntry)English.Search("print")[0]).Id);
        Assert.Contains(English.Search("random"), r => r is HelpEntry { Id: "rnd" });
        Assert.Contains(English.Search("division zero"), r => r is HelpError { Code: "6" });
        Assert.Contains(English.Search("key pressed"), r => r is HelpEntry { Id: "inkey" });
    }
}

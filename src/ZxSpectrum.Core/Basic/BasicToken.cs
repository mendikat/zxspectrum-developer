namespace ZxSpectrum.Core.Basic;

public enum BasicTokenKind { Keyword, Number, String, Identifier, Symbol, RemText }

public sealed class BasicToken
{
    public required BasicTokenKind Kind { get; init; }

    /// <summary>0-based column of the token in its source line.</summary>
    public required int Start { get; init; }

    public required int Length { get; init; }

    /// <summary>Source text. Identifiers: the name; numbers: the digits as written; symbols: the character.</summary>
    public string Text { get; init; } = "";

    /// <summary>Token code for keywords.</summary>
    public byte Code { get; init; }

    /// <summary>Value of numeric literals.</summary>
    public double Value { get; init; }

    /// <summary>String contents or REM text, already in the Spectrum character set.</summary>
    public byte[] Bytes { get; init; } = [];

    public int End => Start + Length;

    public bool IsSymbol(char c) => Kind == BasicTokenKind.Symbol && Text[0] == c;
    public bool IsKeyword(byte code) => Kind == BasicTokenKind.Keyword && Code == code;
    public bool IsStringIdentifier => Kind == BasicTokenKind.Identifier && Text.EndsWith('$');

    public string Display => Kind switch
    {
        BasicTokenKind.Keyword => BasicKeywords.NameOf(Code),
        BasicTokenKind.String => "\"…\"",
        _ => Text,
    };

    public override string ToString() => $"{Kind} '{Display}' @{Start}";
}

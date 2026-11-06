namespace ZxSpectrum.Core.Basic;

/// <summary>Converts lexed tokens into the bytes of a line as stored in memory.</summary>
public static class BasicTokenizer
{
    private const byte NumberMarker = 0x0E;
    private const byte EndOfLine = 0x0D;

    /// <summary>Returns the line body (tokens + 0x0D), without number and length.</summary>
    public static byte[] TokenizeLine(IReadOnlyList<BasicToken> tokens)
    {
        var bytes = new List<byte>();
        var defFnParameters = FindDefFnParameters(tokens);

        for (int i = 0; i < tokens.Count; i++)
        {
            var t = tokens[i];
            switch (t.Kind)
            {
                case BasicTokenKind.Keyword:
                    bytes.Add(t.Code);
                    break;

                case BasicTokenKind.Number:
                    foreach (char c in t.Text) bytes.Add((byte)c);
                    bytes.Add(NumberMarker);
                    bytes.AddRange(SpectrumNumber.Encode(t.Value));
                    break;

                case BasicTokenKind.String:
                    bytes.Add((byte)'"');
                    foreach (byte b in t.Bytes)
                    {
                        bytes.Add(b);
                        if (b == '"') bytes.Add(b);
                    }
                    bytes.Add((byte)'"');
                    break;

                case BasicTokenKind.Identifier:
                    foreach (char c in t.Text) bytes.Add((byte)c);
                    if (defFnParameters.Contains(i))
                    {
                        // The ROM reserves 5 bytes after each DEF FN parameter for its value.
                        bytes.Add(NumberMarker);
                        bytes.AddRange(new byte[5]);
                    }
                    break;

                case BasicTokenKind.Symbol:
                    bytes.Add((byte)t.Text[0]);
                    break;

                case BasicTokenKind.RemText:
                    bytes.AddRange(t.Bytes);
                    break;
            }
        }

        bytes.Add(EndOfLine);
        return [.. bytes];
    }

    /// <summary>Token indexes of the parameters in "DEF FN f(a,b)=...".</summary>
    private static HashSet<int> FindDefFnParameters(IReadOnlyList<BasicToken> tokens)
    {
        var result = new HashSet<int>();
        for (int i = 0; i < tokens.Count; i++)
        {
            if (!tokens[i].IsKeyword(BasicKeywords.DefFn)) continue;
            int j = i + 2; // skip DEF FN and the function name
            if (j >= tokens.Count || !tokens[j].IsSymbol('(')) continue;
            for (j++; j < tokens.Count && !tokens[j].IsSymbol(')'); j++)
                if (tokens[j].Kind == BasicTokenKind.Identifier) result.Add(j);
        }
        return result;
    }
}

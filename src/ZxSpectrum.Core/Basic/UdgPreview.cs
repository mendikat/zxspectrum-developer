using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Basic;

/// <summary>
/// Works out the UDG shapes a program will define, without running it, so the editor can draw
/// \a..\u as soon as the program is opened. Recognises the usual ways of defining them:
/// <code>
/// RESTORE 9000: FOR i=0 TO 167: READ a: POKE USR "a"+i,a: NEXT i
/// POKE USR "b"+3,BIN 01111110
/// </code>
/// Anything else (computed values, other loops) is ignored.
/// </summary>
public static class UdgPreview
{
    /// <summary>
    /// Returns <paramref name="baseUdgs"/> with the UDGs defined in the source applied,
    /// or null if the source defines none in a recognisable way.
    /// </summary>
    public static byte[]? FromSource(BasicCompilation compilation, ReadOnlySpan<byte> baseUdgs)
    {
        var data = CollectData(compilation);
        var udgs = baseUdgs.ToArray();
        bool found = false;

        foreach (var line in compilation.Lines)
        {
            int? restore = null;
            var statements = SplitStatements(line.Tokens);
            for (int s = 0; s < statements.Count; s++)
            {
                var st = statements[s];
                if (st.Count == 2 && st[0].IsKeyword(BasicKeywords.Restore) && st[1].Kind == BasicTokenKind.Number)
                {
                    restore = (int)st[1].Value;
                }
                else if (st.Count == 1 && st[0].IsKeyword(BasicKeywords.Restore))
                {
                    restore = 0;
                }
                else if (restore is { } from && TryReadLoop(statements, s, out int first, out int last, out int letter))
                {
                    int index = data.FindIndex(d => d.Line >= from);
                    if (index < 0) continue;
                    for (int v = first; v <= last; v++, index++)
                    {
                        if (index >= data.Count || data[index].Value is not { } value) break;
                        found |= Poke(udgs, letter, v, value);
                    }
                    restore = null; // the DATA pointer has moved on: don't guess for a second loop
                    s += 3;
                }
                else if (TryDirectPoke(st, out letter, out int offset, out int b))
                {
                    found |= Poke(udgs, letter, offset, b);
                }
            }
        }
        return found ? udgs : null;
    }

    /// <summary>
    /// Runs the program on a separate, invisible Spectrum for up to <paramref name="maxFrames"/> frames
    /// and returns the UDGs it has defined (null if it changed none). Works however the program defines
    /// them; it stops early when the program ends or the UDGs stay the same for two seconds.
    /// </summary>
    public static byte[]? ByRunning(byte[] program, MachineSnapshot bootedEditor, CancellationToken cancel, int maxFrames = 750)
    {
        var zx = new Spectrum48();
        zx.RestoreSnapshot(bootedEditor);
        try
        {
            zx.LoadBasicProgram(program);
        }
        catch (InvalidOperationException)
        {
            return null; // doesn't fit in memory
        }

        var last = zx.ReadUdgs();
        bool changed = false;
        int stableFrames = 0, framesRunning = 0;
        zx.TypeRun();
        for (int frame = 0; frame < maxFrames; frame++)
        {
            cancel.ThrowIfCancellationRequested();
            zx.RunFrame();
            if (zx.Injector.IsBusy || ++framesRunning % 5 != 0) continue;

            var now = zx.ReadUdgs();
            if (!now.AsSpan().SequenceEqual(last))
            {
                last = now;
                changed = true;
                stableFrames = 0;
            }
            else if (changed && (stableFrames += 5) >= 100) break;

            if (framesRunning > 10 && zx.IsWaitingForCommand) break; // program ended or stopped with an error
        }
        return changed ? last : null;
    }

    private static bool Poke(byte[] udgs, int letter, int offset, int value)
    {
        int address = letter * 8 + offset;
        if (address < 0 || address >= udgs.Length || value is < 0 or > 255) return false;
        udgs[address] = (byte)value;
        return true;
    }

    /// <summary>All DATA items in program order; Value is null for strings or expressions.</summary>
    private static List<(int Line, int? Value)> CollectData(BasicCompilation compilation)
    {
        var items = new List<(int, int?)>();
        foreach (var line in compilation.Lines.OrderBy(l => l.Number))
        {
            foreach (var st in SplitStatements(line.Tokens))
            {
                if (st.Count == 0 || !st[0].IsKeyword(BasicKeywords.Data)) continue;
                var item = new List<BasicToken>();
                for (int i = 1; i <= st.Count; i++)
                {
                    if (i < st.Count && !st[i].IsSymbol(',')) { item.Add(st[i]); continue; }
                    items.Add((line.Number, NumberOf(item, 0, item.Count)));
                    item.Clear();
                }
            }
        }
        return items;
    }

    /// <summary>FOR v=a TO b : READ x : POKE USR "l"+v,x : NEXT v, starting at statement s.</summary>
    private static bool TryReadLoop(List<List<BasicToken>> statements, int s, out int first, out int last, out int letter)
    {
        first = last = letter = 0;
        if (s + 3 >= statements.Count) return false;
        var f = statements[s];
        var r = statements[s + 1];
        var p = statements[s + 2];
        var n = statements[s + 3];

        // FOR v = a TO b
        if (f.Count != 6 || !f[0].IsKeyword(BasicKeywords.For) || f[1].Kind != BasicTokenKind.Identifier ||
            !f[2].IsSymbol('=') || f[3].Kind != BasicTokenKind.Number || !f[4].IsKeyword(BasicKeywords.To) ||
            f[5].Kind != BasicTokenKind.Number) return false;
        string v = f[1].Text.ToLowerInvariant();
        first = (int)f[3].Value;
        last = (int)f[5].Value;

        // READ x
        if (r.Count != 2 || !r[0].IsKeyword(BasicKeywords.Read) || r[1].Kind != BasicTokenKind.Identifier) return false;
        string x = r[1].Text.ToLowerInvariant();

        // POKE USR "l" + v , x
        if (p.Count != 7 || !p[0].IsKeyword(BasicKeywords.Poke) || !TryUsrLetter(p, 1, out letter) || !p[3].IsSymbol('+') ||
            !IsIdentifier(p[4], v) || !p[5].IsSymbol(',') || !IsIdentifier(p[6], x)) return false;

        // NEXT v
        return n.Count == 2 && n[0].IsKeyword(BasicKeywords.Next) && IsIdentifier(n[1], v);
    }

    /// <summary>POKE USR "l"[+n], value  — with a literal value.</summary>
    private static bool TryDirectPoke(List<BasicToken> st, out int letter, out int offset, out int value)
    {
        letter = offset = value = 0;
        if (st.Count < 5 || !st[0].IsKeyword(BasicKeywords.Poke) || !TryUsrLetter(st, 1, out letter)) return false;
        int i = 3;
        if (st[i].IsSymbol('+'))
        {
            if (i + 1 >= st.Count || st[i + 1].Kind != BasicTokenKind.Number) return false;
            offset = (int)st[i + 1].Value;
            i += 2;
        }
        if (i >= st.Count || !st[i].IsSymbol(',')) return false;
        if (NumberOf(st, i + 1, st.Count) is not { } v) return false;
        value = v;
        return true;
    }

    /// <summary>USR "a".."u" at position i.</summary>
    private static bool TryUsrLetter(List<BasicToken> st, int i, out int letter)
    {
        letter = 0;
        if (i + 1 >= st.Count || !st[i].IsKeyword(BasicKeywords.Usr) || st[i + 1].Kind != BasicTokenKind.String ||
            st[i + 1].Bytes.Length != 1) return false;
        int c = st[i + 1].Bytes[0] | 0x20; // USR accepts upper or lower case
        letter = c - 'a';
        return letter is >= 0 and < Spectrum48.UdgCount;
    }

    /// <summary>A literal integer written as n or BIN n; null for anything else.</summary>
    private static int? NumberOf(List<BasicToken> tokens, int start, int end)
    {
        int count = end - start;
        if (count == 1 && tokens[start].Kind == BasicTokenKind.Number) return ToInt(tokens[start].Value);
        if (count == 2 && tokens[start].IsKeyword(BasicKeywords.Bin) && tokens[start + 1].Kind == BasicTokenKind.Number)
            return ToInt(tokens[start + 1].Value);
        return null;
    }

    private static int? ToInt(double value) => value == Math.Floor(value) && value is >= 0 and <= 65535 ? (int)value : null;

    private static bool IsIdentifier(BasicToken token, string name) =>
        token.Kind == BasicTokenKind.Identifier && token.Text.Equals(name, StringComparison.OrdinalIgnoreCase);

    /// <summary>Splits a line at ':' and THEN.</summary>
    private static List<List<BasicToken>> SplitStatements(List<BasicToken> tokens)
    {
        var result = new List<List<BasicToken>> { new() };
        foreach (var t in tokens)
        {
            if (t.IsSymbol(':') || t.IsKeyword(BasicKeywords.Then)) result.Add([]);
            else result[^1].Add(t);
        }
        return result;
    }
}

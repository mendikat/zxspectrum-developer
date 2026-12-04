using System.Text;

namespace ZxSpectrum.Core.Tapes;

/// <summary>.tzx tape images (version 1.20), as documented at worldofspectrum.org/TZXformat.html.</summary>
internal static class TzxReader
{
    private static readonly byte[] Signature = "ZXTape!\x1A"u8.ToArray();

    public static bool HasSignature(byte[] data) => data.AsSpan().StartsWith(Signature);

    public static TapeFile Read(byte[] data)
    {
        if (!HasSignature(data) || data.Length < 10) throw new InvalidDataException(Loc.T("El archivo no tiene la firma de un .tzx.", "The file does not have a .tzx signature."));

        var blocks = new List<TapeBlock>();
        var r = new Reader(data) { Position = 10 };
        try
        {
            while (!r.AtEnd) blocks.Add(ReadBlock(ref r));
        }
        catch (EndOfStreamException)
        {
            throw new InvalidDataException(Loc.T("El archivo .tzx está incompleto.", "The .tzx file is incomplete."));
        }
        if (blocks.Count == 0) throw new InvalidDataException(Loc.T("El archivo .tzx no contiene ningún bloque.", "The .tzx file does not contain any block."));
        return new TapeFile { Blocks = blocks, Format = $".tzx {data[8]}.{data[9]:00}" };
    }

    private static TapeBlock ReadBlock(ref Reader r)
    {
        int id = r.Byte();
        switch (id)
        {
            case 0x10:
            {
                int pause = r.Word();
                return TapeBlock.Standard(r.Bytes(r.Word()), pause);
            }
            case 0x11:
            {
                int pilot = r.Word(), sync1 = r.Word(), sync2 = r.Word(), zero = r.Word(), one = r.Word();
                int pilotCount = r.Word(), usedBits = r.Byte(), pause = r.Word();
                var bytes = r.Bytes(r.Triple());
                return new TapeBlock
                {
                    Kind = TapeBlockKind.Turbo,
                    Description = TapeBlock.DescribeRomBlock(bytes) + " (turbo)",
                    PilotPulse = pilot, PilotCount = pilotCount, Sync1 = sync1, Sync2 = sync2,
                    ZeroPulse = zero, OnePulse = one, UsedBitsInLastByte = UsedBits(usedBits),
                    Data = bytes, PauseMs = pause,
                };
            }
            case 0x12:
                return new TapeBlock { Description = Loc.T("Tono", "Tone"), PilotPulse = r.Word(), PilotCount = r.Word() };
            case 0x13:
            {
                var pulses = new (int, TapeEdge)[r.Byte()];
                for (int i = 0; i < pulses.Length; i++) pulses[i] = (r.Word(), TapeEdge.Toggle);
                return new TapeBlock { Description = Loc.T("Secuencia de pulsos", "Pulse sequence"), Pulses = pulses };
            }
            case 0x14:
            {
                int zero = r.Word(), one = r.Word(), usedBits = r.Byte(), pause = r.Word();
                var bytes = r.Bytes(r.Triple());
                return new TapeBlock
                {
                    Description = Loc.T($"Datos sin cabecera: {bytes.Length} bytes", $"Headerless data: {bytes.Length} bytes"),
                    ZeroPulse = zero, OnePulse = one, UsedBitsInLastByte = UsedBits(usedBits), Data = bytes, PauseMs = pause,
                };
            }
            case 0x15:
            {
                int sampleLength = r.Word(), pause = r.Word(), usedBits = r.Byte();
                var samples = r.Bytes(r.Triple());
                return new TapeBlock
                {
                    Description = Loc.T("Grabación directa", "Direct recording"),
                    Samples = samples, SampleLength = sampleLength, UsedBitsInLastByte = UsedBits(usedBits), PauseMs = pause,
                };
            }
            case 0x19:
                return ReadGeneralizedData(ref r);
            case 0x20:
            {
                int pause = r.Word();
                return pause == 0
                    ? new TapeBlock { Kind = TapeBlockKind.Stop, Description = Loc.T("Parar la cinta", "Stop the tape") }
                    : new TapeBlock { Description = Loc.T($"Pausa de {pause} ms", $"Pause of {pause} ms"), PauseMs = pause };
            }
            case 0x21:
            {
                string name = r.Text(r.Byte());
                return new TapeBlock { Kind = TapeBlockKind.Info, Description = Loc.T("Grupo: ", "Group: ") + name, Text = name };
            }
            case 0x22:
                return Info(Loc.T("Fin de grupo", "Group end"));
            case 0x23:
                return new TapeBlock { Kind = TapeBlockKind.Jump, Description = Loc.T("Salto", "Jump"), Count = (short)r.Word() };
            case 0x24:
                return new TapeBlock { Kind = TapeBlockKind.LoopStart, Description = Loc.T("Inicio de bucle", "Loop start"), Count = r.Word() };
            case 0x25:
                return new TapeBlock { Kind = TapeBlockKind.LoopEnd, Description = Loc.T("Fin de bucle", "Loop end") };
            case 0x26:
                r.Skip(r.Word() * 2);
                return Info(Loc.T("Secuencia de llamadas (no soportada)", "Call sequence (not supported)"));
            case 0x27:
                return Info(Loc.T("Retorno de secuencia", "Return from sequence"));
            case 0x28:
                r.Skip(r.Word());
                return Info(Loc.T("Menú de selección", "Select menu"));
            case 0x2A:
                r.Skip(r.DWord());
                return new TapeBlock { Kind = TapeBlockKind.Stop, Description = Loc.T("Parar la cinta en 48K", "Stop the tape in 48K mode") };
            case 0x2B:
            {
                int length = r.DWord();
                int level = length > 0 ? r.Byte() : 0;
                r.Skip(length - 1);
                return new TapeBlock { Description = Loc.T("Nivel de la señal", "Signal level"), Pulses = [(0, level != 0 ? TapeEdge.High : TapeEdge.Low)] };
            }
            case 0x30:
                return Text(r.Text(r.Byte()));
            case 0x31:
                r.Skip(1);
                return Text(r.Text(r.Byte()));
            case 0x32:
                r.Skip(r.Word());
                return Info(Loc.T("Información del archivo", "Archive info"));
            case 0x33:
                r.Skip(r.Byte() * 3);
                return Info("Hardware");
            case 0x34:
                r.Skip(8);
                return Info(Loc.T("Información de emulación", "Emulation info"));
            case 0x35:
                r.Skip(16);
                r.Skip(r.DWord());
                return Info(Loc.T("Información a medida", "Custom info"));
            case 0x40:
                r.Skip(1);
                r.Skip(r.Triple());
                return Info("Snapshot");
            case 0x5A:
                r.Skip(9);
                return Info(Loc.T("Unión de archivos", "Glue block"));
            default:
                // 0x16-0x18 (C64 and CSW recordings) and any future block start with their length.
                r.Skip(r.DWord());
                return Info(Loc.T($"Bloque {id:X2} (no soportado)", $"Block {id:X2} (not supported)"));
        }
    }

    private static TapeBlock Info(string text) => new() { Kind = TapeBlockKind.Info, Description = text };

    private static TapeBlock Text(string text) => new() { Kind = TapeBlockKind.Info, Description = text, Text = text };

    private static int UsedBits(int value) => value is >= 1 and <= 8 ? value : 8;

    /// <summary>Block 0x19: pilot and data streams made of symbols, each a short list of pulses.</summary>
    private static TapeBlock ReadGeneralizedData(ref Reader r)
    {
        int length = r.DWord();
        int end = r.Position + length;
        if (length < 14 || end > r.Length) throw new EndOfStreamException();

        int pause = r.Word();
        int pilotSymbols = r.DWord(), pilotMaxPulses = r.Byte(), pilotAlphabet = Alphabet(r.Byte());
        int dataSymbols = r.DWord(), dataMaxPulses = r.Byte(), dataAlphabet = Alphabet(r.Byte());
        var pulses = new List<(int, TapeEdge)>();

        if (pilotSymbols > 0)
        {
            var symbols = ReadSymbols(ref r, pilotAlphabet, pilotMaxPulses);
            for (int i = 0; i < pilotSymbols; i++)
            {
                int symbol = r.Byte(), repeat = r.Word();
                if (symbol >= symbols.Length) throw new InvalidDataException(Loc.T("Símbolo desconocido en un bloque de datos generalizado del .tzx.", "Unknown symbol in a generalized data block of the .tzx."));
                for (int n = 0; n < repeat; n++) pulses.AddRange(symbols[symbol]);
            }
        }

        if (dataSymbols > 0)
        {
            var symbols = ReadSymbols(ref r, dataAlphabet, dataMaxPulses);
            int bitsPerSymbol = 1;
            while (1 << bitsPerSymbol < dataAlphabet) bitsPerSymbol++;
            var stream = r.Bytes((int)(((long)bitsPerSymbol * dataSymbols + 7) / 8));
            long bit = 0;
            for (int i = 0; i < dataSymbols; i++)
            {
                int symbol = 0;
                for (int b = 0; b < bitsPerSymbol; b++, bit++)
                    symbol = symbol << 1 | (stream[bit >> 3] >> (int)(7 - (bit & 7)) & 1);
                if (symbol >= symbols.Length) throw new InvalidDataException(Loc.T("Símbolo desconocido en un bloque de datos generalizado del .tzx.", "Unknown symbol in a generalized data block of the .tzx."));
                pulses.AddRange(symbols[symbol]);
            }
        }

        r.Position = end;
        return new TapeBlock { Description = Loc.T("Datos generalizados", "Generalized data"), Pulses = pulses.ToArray(), PauseMs = pause };
    }

    private static int Alphabet(int size) => size == 0 ? 256 : size;

    private static (int, TapeEdge)[][] ReadSymbols(ref Reader r, int count, int maxPulses)
    {
        var symbols = new (int, TapeEdge)[count][];
        for (int s = 0; s < count; s++)
        {
            var first = (r.Byte() & 3) switch
            {
                0 => TapeEdge.Toggle,
                1 => TapeEdge.Keep,
                2 => TapeEdge.Low,
                _ => TapeEdge.High,
            };
            var pulses = new List<(int, TapeEdge)>(maxPulses);
            bool ended = false;
            for (int p = 0; p < maxPulses; p++)
            {
                int length = r.Word();
                if (length == 0) ended = true; // the rest of the slots are padding
                if (!ended) pulses.Add((length, pulses.Count == 0 ? first : TapeEdge.Toggle));
            }
            symbols[s] = pulses.ToArray();
        }
        return symbols;
    }

    private ref struct Reader(byte[] data)
    {
        private readonly byte[] _data = data;

        public int Position { get; set; }
        public readonly int Length => _data.Length;
        public readonly bool AtEnd => Position >= _data.Length;

        public int Byte()
        {
            Need(1);
            return _data[Position++];
        }

        public int Word() => Byte() | Byte() << 8;
        public int Triple() => Word() | Byte() << 16;

        public int DWord()
        {
            long value = (uint)Word() | (long)Word() << 16;
            if (value > int.MaxValue) throw new EndOfStreamException();
            return (int)value;
        }

        public byte[] Bytes(int count)
        {
            Need(count);
            var result = _data.AsSpan(Position, count).ToArray();
            Position += count;
            return result;
        }

        public string Text(int count) => Encoding.Latin1.GetString(Bytes(count)).Replace('\r', ' ').Trim();

        public void Skip(int count)
        {
            if (count <= 0) return;
            Need(count);
            Position += count;
        }

        private readonly void Need(int count)
        {
            if (count < 0 || Position + (long)count > _data.Length) throw new EndOfStreamException();
        }
    }
}

using System.Reflection;
using ZxSpectrum.Core.Cpu;
using ZxSpectrum.Core.Tapes;

namespace ZxSpectrum.Core.Machine;

/// <summary>ZX Spectrum 48K: Z80 + 16K ROM + 48K RAM + ULA (screen, border, keyboard, beeper).</summary>
public sealed class Spectrum48 : IZ80Bus
{
    public const int TStatesPerFrame = 69888;
    public const int ClockHz = 3_500_000;

    private const ushort RunningProgramStart = 0x5CCB; // PROG with no Interface 1

    private readonly byte[] _keyRows = [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF];
    private long _frameStart;

    public Spectrum48(byte[]? rom = null)
    {
        rom ??= LoadEmbeddedRom();
        if (rom.Length != 0x4000)
            throw new ArgumentException(Loc.T("La ROM del Spectrum 48K debe ocupar 16384 bytes.", "The Spectrum 48K ROM must be 16384 bytes long."), nameof(rom));
        Array.Copy(rom, Memory, rom.Length);
        Cpu = new Z80(this);
        Reset();
    }

    public byte[] Memory { get; } = new byte[0x10000];
    public Z80 Cpu { get; }
    public KeyInjector Injector { get; } = new();
    public int BorderColor { get; private set; } = 7;

    /// <summary>
    /// Border of the last completed frame: its colour when the frame started and every change with its
    /// T-state, so that the stripes of the tape loaders can be drawn (see <see cref="ScreenRenderer"/>).
    /// </summary>
    public BorderTimeline LastFrameBorder { get; private set; } = new(7, []);

    private readonly List<(int TState, int Color)> _borderChanges = new(256);
    private int _frameStartBorder = 7;
    private const int MaxBorderChanges = 20_000;

    /// <summary>
    /// Load the standard tape blocks like a real Spectrum: the ROM reads the signal at its real speed,
    /// with the stripes on the border and the sound of the tape. Otherwise they load instantly.
    /// </summary>
    public bool RealTapeLoading { get; set; }
    public bool BeeperLevel { get; private set; }
    public long FrameCount { get; private set; }

    /// <summary>Sound of the speaker; its samples are refreshed at the end of every frame.</summary>
    public Beeper Beeper { get; } = new();

    /// <summary>Joystick interface connected to the machine.</summary>
    public JoystickType Joystick { get; set; } = JoystickType.None;

    /// <summary>Directions and fire currently held on the joystick.</summary>
    public JoystickInput JoystickState { get; set; }

    public static byte[] LoadEmbeddedRom()
    {
        using var stream = Assembly.GetExecutingAssembly()
            .GetManifestResourceStream("ZxSpectrum.Core.Roms.48.rom")
            ?? throw new InvalidOperationException(Loc.T("No se encuentra la ROM 48K embebida.", "The embedded 48K ROM cannot be found."));
        var rom = new byte[stream.Length];
        stream.ReadExactly(rom);
        return rom;
    }

    public void Reset()
    {
        Array.Clear(Memory, 0x4000, 0xC000);
        Cpu.Reset();
        _frameStart = 0;
        FrameCount = 0;
        BorderColor = 7;
        StartBorderFrame();
        Injector.Clear();
        ClearKeyboard();
    }

    /// <summary>Resets and runs the ROM start-up until the © 1982 message is shown.</summary>
    public void Boot()
    {
        Reset();
        for (int i = 0; i < 400; i++)
        {
            RunFrame();
            bool sysVarsReady = ReadWord(SystemVariables.Prog) == RunningProgramStart;
            if (sysVarsReady && Cpu.Halted && i > 20) break;
        }
        // Let the ROM finish printing the copyright message.
        for (int i = 0; i < 5; i++) RunFrame();
    }

    /// <summary>Runs one 50 Hz frame (69888 T-states) starting with the ULA interrupt.</summary>
    public void RunFrame()
    {
        Injector.Tick();
        long end = _frameStart + TStatesPerFrame;
        bool interruptTaken = false;
        while (Cpu.TStates < end)
        {
            if (!interruptTaken && Cpu.TStates - _frameStart < 32)
                interruptTaken = Cpu.Interrupt();
            if (Cpu.PC == LdBytes)
            {
                if (Tape != null && !RealTapeLoading && TryTrapTapeBlock()) continue;
                if (TapeSource != null && TryTrapTapeLoad()) continue;
            }
            Cpu.Step();
        }
        Beeper.EndFrame(TStatesPerFrame);
        LastFrameBorder = new BorderTimeline(_frameStartBorder, _borderChanges.ToArray());
        StartBorderFrame();
        _frameStart = end;
        FrameCount++;
        AgeMinimumHolds();
    }

    private void StartBorderFrame()
    {
        _borderChanges.Clear();
        _frameStartBorder = BorderColor;
    }

    // ----- Keyboard ------------------------------------------------------------

    /// <summary>
    /// The ROM scans the keyboard once per frame, so a tap shorter than 20 ms could be lost.
    /// Every press is therefore kept down for at least this many frames.
    /// </summary>
    private const int MinimumHoldFrames = 3;

    private readonly int[] _holdFrames = new int[64]; // indexed by SpectrumKey (row * 8 + bit)
    private readonly byte[] _heldRows = new byte[8]; // bit = 1: kept pressed by the minimum hold

    public void SetKey(SpectrumKey key, bool pressed)
    {
        lock (_keyRows)
        {
            bool wasPressed = (_keyRows[key.Row()] & key.Mask()) == 0;
            if (pressed)
            {
                _keyRows[key.Row()] &= (byte)~key.Mask();
                if (!wasPressed)
                {
                    _holdFrames[(int)key] = MinimumHoldFrames;
                    _heldRows[key.Row()] |= (byte)key.Mask();
                }
            }
            else
            {
                _keyRows[key.Row()] |= (byte)key.Mask();
            }
        }
    }

    private void AgeMinimumHolds()
    {
        lock (_keyRows)
        {
            for (int i = 0; i < _holdFrames.Length; i++)
            {
                if (_holdFrames[i] == 0 || --_holdFrames[i] > 0) continue;
                var key = (SpectrumKey)i;
                _heldRows[key.Row()] &= (byte)~key.Mask();
            }
        }
    }

    public void ReleaseAllKeys()
    {
        lock (_keyRows) Array.Fill(_keyRows, (byte)0xFF);
    }

    /// <summary>Releases every key immediately, including minimum holds (used on reset).</summary>
    private void ClearKeyboard()
    {
        lock (_keyRows)
        {
            Array.Fill(_keyRows, (byte)0xFF);
            Array.Clear(_heldRows);
            Array.Clear(_holdFrames);
        }
    }

    private byte ReadKeyboard(int highByte)
    {
        int result = 0x1F;
        bool injectedOnly = Injector.IsHolding;
        for (int row = 0; row < 8; row++)
        {
            if ((highByte & (1 << row)) != 0) continue;
            int rowState = Injector.Rows[row];
            if (!injectedOnly) rowState &= _keyRows[row] & ~_heldRows[row] & ~SinclairJoystickRow(row);
            result &= rowState;
        }
        return (byte)(result | (ReadEar() ? 0xE0 : 0xA0));
    }

    // ----- Tape (.tap / .tzx) ---------------------------------------------------

    private const int LoaderMaxGap = 2000; // T-states between two port reads of a loader
    private const int LoaderMinReads = 24;

    private long _lastEarRead;
    private int _earReads;

    /// <summary>
    /// Tape in the cassette player. Blocks asked for through the ROM's LD-BYTES load instantly;
    /// loaders with their own routine get the EAR signal, which only moves while they listen.
    /// </summary>
    public TapePlayer? Tape { get; set; }

    /// <summary>True while a loader is reading the tape signal (not the instant ROM loads).</summary>
    public bool IsTapeLoading =>
        Tape is { AtEnd: false } && _earReads >= LoaderMinReads && Cpu.TStates - _lastEarRead < TStatesPerFrame;

    /// <summary>
    /// EAR bit. There is no play button: the tape runs while the program reads the port in a tight
    /// loop, as loaders do, and waits otherwise (a keyboard scan is not enough to move it).
    /// </summary>
    private bool ReadEar()
    {
        var tape = Tape;
        if (tape == null) return false;
        if (Cpu.PC is >= 0x028E and < 0x02C0) return tape.Level; // the ROM's KEY-SCAN

        long now = Cpu.TStates, gap = now - _lastEarRead;
        _lastEarRead = now;
        if (gap > LoaderMaxGap)
        {
            _earReads = 0;
            return tape.Level;
        }
        if (_earReads < LoaderMinReads)
        {
            if (++_earReads < LoaderMinReads) return tape.Level;
            tape.Start();
        }
        tape.Advance(gap);
        // What a real Spectrum lets you hear while loading: the tape signal at the EAR socket.
        Beeper.SetTapeLevel((int)(now - _frameStart), tape.Level);
        return tape.Level;
    }

    /// <summary>
    /// Called at LD-BYTES: A = flag, IX = destination, DE = length, carry set to load (reset to verify).
    /// Does what the ROM would do with the next block of the tape, without waiting for it.
    /// </summary>
    private bool TryTrapTapeBlock()
    {
        var block = Tape!.TakeRomBlock();
        if (block == null) return false; // end of tape or a block for a custom loader: let the ROM listen

        bool load = (Cpu.F & Z80.FlagC) != 0, ok = false;
        if (block.Length > 0 && block[0] == Cpu.A)
        {
            int length = Cpu.DE, available = Math.Min(length, block.Length - 1);
            ushort ix = Cpu.IX;
            byte parity = block[0];
            ok = true;
            for (int i = 0; i < available; i++, ix++)
            {
                byte value = block[1 + i];
                parity ^= value;
                if (load) WriteMemory(ix, value);
                else if (Memory[ix] != value) { ok = false; available = i; break; }
            }
            // The byte after the contents is the checksum; a block of another size fails like on tape.
            ok = ok && available == length && block.Length > length + 1 && (parity ^ block[length + 1]) == 0;
            Cpu.IX = ix;
            Cpu.DE = (ushort)(length - available);
        }
        // A block with another flag (data when a header was expected...) is skipped with an error.

        if (ok) Cpu.F |= Z80.FlagC;
        else Cpu.F &= unchecked((byte)~Z80.FlagC);
        Cpu.IFF1 = Cpu.IFF2 = true; // the ROM leaves through SA/LD-RET, which enables interrupts
        Cpu.ForceReturn();
        return true;
    }

    /// <summary>Keys of a half-row held by a Sinclair or Cursor joystick (bit = 1: pressed).</summary>
    private int SinclairJoystickRow(int row)
    {
        var state = JoystickState;
        if (state == JoystickInput.None || !Joysticks.PressesKeys(Joystick)) return 0;
        int mask = 0;
        foreach (var (input, key) in Joysticks.SinclairKeys(Joystick))
            if ((state & input) != 0 && key.Row() == row) mask |= key.Mask();
        return mask;
    }

    // ----- Tape trap (LOAD "" CODE from a snapshot's memory) -----------------

    private const ushort LdBytes = 0x0556;
    private bool _trapDataPending;

    /// <summary>
    /// When set, LOAD/VERIFY of CODE blocks (including SCREEN$) succeed instantly, taking the bytes
    /// from this 64 KB image instead of a tape. Other block types still wait for a tape.
    /// </summary>
    public byte[]? TapeSource { get; set; }

    /// <summary>Called at LD-BYTES: A = flag (0 header, FF data), IX = destination, DE = length.</summary>
    private bool TryTrapTapeLoad()
    {
        int ix = Cpu.IX, length = Cpu.DE;
        if (Cpu.A == 0x00 && length == 17)
        {
            // LD-LOOK-H: the requested header is at IX-17, the "loaded" one goes to IX.
            int requested = ix - 17;
            if (Memory[requested] != 3) return false; // only CODE blocks
            for (int i = 0; i < 17; i++) WriteMemory((ushort)(ix + i), Memory[requested + i]);
            if (Memory[ix + 1] == 0xFF) // LOAD "" (any name)
            {
                foreach (var (c, i) in "snapshot  ".Select((c, i) => (c, i)))
                    WriteMemory((ushort)(ix + 1 + i), (byte)c);
            }
            _trapDataPending = true;
        }
        else if (Cpu.A == 0xFF && _trapDataPending)
        {
            for (int i = 0; i < length; i++)
            {
                var address = (ushort)(ix + i);
                WriteMemory(address, TapeSource![address]);
            }
            _trapDataPending = false;
        }
        else
        {
            return false;
        }

        Cpu.F |= Z80.FlagC; // success
        Cpu.ForceReturn();
        return true;
    }

    /// <summary>
    /// Prepares the idle editor so that programs run with a snapshot's machine code and UDGs:
    /// sets RAMTOP like the snapshot (typing CLEAR n) and copies everything above it.
    /// Returns the RAMTOP used.
    /// </summary>
    public int AttachSnapshotMemory(byte[] image)
    {
        SetRamTop(image[SystemVariables.RamTop] | image[SystemVariables.RamTop + 1] << 8);

        int start = ReadWord(SystemVariables.RamTop) + 1;
        Array.Copy(image, start, Memory, start, 0x10000 - start);
        WriteWord(SystemVariables.Udg, (ushort)(image[SystemVariables.Udg] | image[SystemVariables.Udg + 1] << 8));
        return start - 1;
    }

    /// <summary>
    /// Types CLEAR n in the idle editor so that memory above n is reserved (machine code, data).
    /// Values the ROM would reject are ignored. Returns the RAMTOP in effect afterwards.
    /// </summary>
    public int SetRamTop(int ramTop)
    {
        int current = ReadWord(SystemVariables.RamTop);
        if (ramTop is >= 0x5D00 and < 0xFFFF && ramTop != current)
        {
            Injector.Enqueue(SpectrumKey.X); // CLEAR in K mode
            foreach (char digit in ramTop.ToString())
                Injector.Enqueue(Enum.Parse<SpectrumKey>("D" + digit));
            Injector.Enqueue(SpectrumKey.Enter);
            while (Injector.IsBusy) RunFrame();
            for (int i = 0; i < 10; i++) RunFrame();
        }
        return ReadWord(SystemVariables.RamTop);
    }

    /// <summary>Writes bytes into RAM (writes to the ROM area are ignored, like on the real machine).</summary>
    public void Poke(int address, ReadOnlySpan<byte> bytes)
    {
        for (int i = 0; i < bytes.Length; i++) WriteMemory((ushort)(address + i), bytes[i]);
    }

    // ----- BASIC program loading ---------------------------------------------

    /// <summary>
    /// Copies a tokenized program into the BASIC area and fixes the system variables,
    /// the same way the ROM does after LOAD. The machine must be idle in the editor.
    /// </summary>
    public void LoadBasicProgram(byte[] program)
    {
        ushort prog = ReadWord(SystemVariables.Prog);
        ushort ramTop = ReadWord(SystemVariables.RamTop);
        int free = ramTop - prog - 512; // keep room for the edit line, workspace and stacks
        if (program.Length > free)
            throw new InvalidOperationException(
                Loc.T($"El programa ocupa {program.Length} bytes y solo hay {free} libres.", $"The program takes {program.Length} bytes and only {free} are free."));

        Array.Copy(program, 0, Memory, prog, program.Length);
        ushort vars = (ushort)(prog + program.Length);
        Memory[vars] = 0x80; // no variables
        ushort eLine = (ushort)(vars + 1);
        Memory[eLine] = 0x0D; // empty edit line
        Memory[eLine + 1] = 0x80;
        ushort workSp = (ushort)(eLine + 2);

        WriteWord(SystemVariables.Vars, vars);
        WriteWord(SystemVariables.ELine, eLine);
        WriteWord(SystemVariables.KCur, eLine);
        WriteWord(SystemVariables.ChAdd, eLine);
        WriteWord(SystemVariables.XPtr, 0);
        WriteWord(SystemVariables.WorkSp, workSp);
        WriteWord(SystemVariables.StkBot, workSp);
        WriteWord(SystemVariables.StkEnd, workSp);
        WriteWord(SystemVariables.DatAdd, (ushort)(prog - 1));
    }

    /// <summary>Types RUN + ENTER (in K mode the R key produces the RUN keyword).</summary>
    public void TypeRun()
    {
        Injector.Enqueue(SpectrumKey.R);
        Injector.Enqueue(SpectrumKey.Enter);
    }

    /// <summary>Types LOAD "" + ENTER (in K mode the J key produces LOAD).</summary>
    public void TypeLoad()
    {
        Injector.Enqueue(SpectrumKey.J);
        Injector.Enqueue(SpectrumKey.SymbolShift, SpectrumKey.P);
        Injector.Enqueue(SpectrumKey.SymbolShift, SpectrumKey.P);
        Injector.Enqueue(SpectrumKey.Enter);
    }

    /// <summary>Presses CAPS SHIFT + SPACE (BREAK).</summary>
    public void TypeBreak()
    {
        Injector.Clear();
        Injector.Enqueue(SpectrumKey.CapsShift, SpectrumKey.Space);
    }

    // ----- User-defined graphics -------------------------------------------------

    public const int UdgCount = 21; // A..U
    public const int UdgBytes = UdgCount * 8;

    /// <summary>The 21 UDGs (8 bytes each) at the address held in the UDG system variable of a memory image.</summary>
    public static byte[] ReadUdgs(byte[] memory)
    {
        int address = memory[SystemVariables.Udg] | memory[SystemVariables.Udg + 1] << 8;
        var result = new byte[UdgBytes];
        for (int i = 0; i < UdgBytes; i++) result[i] = memory[(ushort)(address + i)];
        return result;
    }

    public byte[] ReadUdgs() => ReadUdgs(Memory);

    /// <summary>POKEs UDG bytes, starting at UDG number <paramref name="firstIndex"/> (0 = A).</summary>
    public void WriteUdgs(ReadOnlySpan<byte> data, int firstIndex = 0)
    {
        int address = ReadWord(SystemVariables.Udg) + firstIndex * 8;
        for (int i = 0; i < data.Length; i++) WriteMemory((ushort)(address + i), data[i]);
    }

    /// <summary>Line and statement currently executing (PPC / SUBPPC).</summary>
    public (int Line, int Statement) CurrentLine =>
        (ReadWord(SystemVariables.Ppc), Memory[SystemVariables.SubPpc]);

    /// <summary>
    /// True when the ROM is waiting for a command in the editor (program finished or stopped).
    /// The editor routines are also used by INPUT, which sets FLAGX bit 5.
    /// WAIT-KEY and INPUT-AD (0x15D4-0x15EE) belong to the editor only; OUT-CODE, PRINT-A-2 and CALL-SUB, just after
    /// them, are run by every PRINT, so a program printing in a loop must not look finished.
    /// </summary>
    public bool IsWaitingForCommand =>
        (Memory[SystemVariables.FlagX] & 0x20) == 0 &&
        Cpu.PC is (>= 0x0F38 and < 0x111D) or (>= 0x15D4 and < 0x15EF);

    /// <summary>Code of the last report (0 = OK, 1..27 = 1..9, A..R).</summary>
    public int LastReportCode => (Memory[SystemVariables.ErrNr] + 1) & 0xFF;

    // ----- Snapshots -----------------------------------------------------------

    public MachineSnapshot SaveSnapshot() => new(
        (byte[])Memory.Clone(),
        Cpu.AF, Cpu.BC, Cpu.DE, Cpu.HL, Cpu.AFAlt, Cpu.BCAlt, Cpu.DEAlt, Cpu.HLAlt,
        Cpu.IX, Cpu.IY, Cpu.SP, Cpu.PC, Cpu.I, Cpu.R, Cpu.IFF1, Cpu.IFF2,
        Cpu.InterruptMode, Cpu.Halted, BorderColor);

    public void RestoreSnapshot(MachineSnapshot s)
    {
        Array.Copy(s.Memory, Memory, Memory.Length);
        Cpu.AF = s.AF; Cpu.BC = s.BC; Cpu.DE = s.DE; Cpu.HL = s.HL;
        Cpu.AFAlt = s.AFAlt; Cpu.BCAlt = s.BCAlt; Cpu.DEAlt = s.DEAlt; Cpu.HLAlt = s.HLAlt;
        Cpu.IX = s.IX; Cpu.IY = s.IY; Cpu.SP = s.SP; Cpu.PC = s.PC;
        Cpu.I = s.I; Cpu.R = s.R; Cpu.IFF1 = s.IFF1; Cpu.IFF2 = s.IFF2;
        Cpu.InterruptMode = s.InterruptMode; Cpu.Halted = s.Halted;
        BorderColor = s.BorderColor;
        StartBorderFrame();
        LastFrameBorder = new BorderTimeline(BorderColor, []);
        _frameStart = Cpu.TStates;
        _earReads = 0;
        Injector.Clear();
    }

    // ----- IZ80Bus -------------------------------------------------------------

    public ushort ReadWord(ushort address) => (ushort)(Memory[address] | Memory[(ushort)(address + 1)] << 8);

    public void WriteWord(ushort address, ushort value)
    {
        Memory[address] = (byte)value;
        Memory[(ushort)(address + 1)] = (byte)(value >> 8);
    }

    public byte ReadMemory(ushort address) => Memory[address];

    public void WriteMemory(ushort address, byte value)
    {
        if (address >= 0x4000) Memory[address] = value;
    }

    public byte ReadPort(ushort port)
    {
        if ((port & 1) == 0) return ReadKeyboard(port >> 8);
        // Kempston interface: decoded by A5 = 0 (port 31). Bits set = pressed. Without it, 0 (nothing pressed).
        if ((port & 0x20) == 0)
            return Joystick == JoystickType.Kempston ? (byte)(JoystickState & (JoystickInput)0x1F) : (byte)0;
        return 0xFF;
    }

    public void WritePort(ushort port, byte value)
    {
        if ((port & 1) != 0) return;
        int color = value & 7;
        if (color != BorderColor)
        {
            BorderColor = color;
            if (_borderChanges.Count < MaxBorderChanges) _borderChanges.Add(((int)(Cpu.TStates - _frameStart), color));
        }
        bool level = (value & 0x10) != 0;
        if (level != BeeperLevel)
        {
            BeeperLevel = level;
            Beeper.SetLevel((int)(Cpu.TStates - _frameStart), level);
        }
    }
}

/// <summary>Border colour at the start of a frame and its changes (T-state from the start of the frame, colour).</summary>
public sealed record BorderTimeline(int StartColor, (int TState, int Color)[] Changes);

public sealed record MachineSnapshot(
    byte[] Memory,
    ushort AF, ushort BC, ushort DE, ushort HL,
    ushort AFAlt, ushort BCAlt, ushort DEAlt, ushort HLAlt,
    ushort IX, ushort IY, ushort SP, ushort PC,
    byte I, byte R, bool IFF1, bool IFF2,
    int InterruptMode, bool Halted, int BorderColor);

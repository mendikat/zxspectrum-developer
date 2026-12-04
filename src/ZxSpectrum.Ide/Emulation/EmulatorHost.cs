using System.Diagnostics;
using System.Runtime.InteropServices;
using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Core.Tapes;

namespace ZxSpectrum.Ide.Emulation;

public readonly record struct CpuState(
    ushort PC, ushort SP, ushort AF, ushort BC, ushort DE, ushort HL, ushort IX, ushort IY,
    ushort AFAlt, ushort BCAlt, ushort DEAlt, ushort HLAlt, byte I, byte R, int InterruptMode,
    bool InterruptsEnabled, bool Halted, long Frames);

public readonly record struct EmulatorStatus(bool Typing, bool WaitingForCommand, int ReportCode, int Line, int Statement);

/// <summary>Runs the Spectrum on a background thread at 50 frames per second.</summary>
public sealed class EmulatorHost : IDisposable
{
    private const double FrameMilliseconds = 1000.0 / 50;

    private readonly Spectrum48 _machine = new();
    private readonly MachineSnapshot _bootState;
    private readonly object _sync = new();
    private readonly int[] _backBuffer = new int[ScreenRenderer.Width * ScreenRenderer.Height];
    private readonly int[] _frontBuffer = new int[ScreenRenderer.Width * ScreenRenderer.Height];
    private readonly Thread _thread;
    private volatile bool _running = true;
    private MachineSnapshot? _snapshotBase; // booted editor + RAMTOP and memory of an imported snapshot
    private byte[]? _snapshotImage;
    private TapeFile? _tape;
    private int _tapeStart;      // block the tape head was put at
    private int _tapeProgramEnd; // block after the BASIC program shown in the editor

    public EmulatorHost()
    {
        _machine.Boot();
        _bootState = _machine.SaveSnapshot();
        _thread = new Thread(Loop) { IsBackground = true, Name = "ZX Spectrum", Priority = ThreadPriority.AboveNormal };
        _thread.Start();
    }

    /// <summary>Raised on the emulation thread after each frame.</summary>
    public event Action? FrameReady;

    public const double MinSpeed = 0.1;
    public const double MaxSpeed = 10;
    private const int MaxFramesPerTick = 12;
    private const double TapeBurstMilliseconds = 12; // of every 20 ms tick, while a tape is loading
    private double _speed = 1;

    /// <summary>CPU speed multiplier: 1 = real Spectrum (3.5 MHz, 50 frames per second).</summary>
    public double Speed
    {
        get => Volatile.Read(ref _speed);
        set => Volatile.Write(ref _speed, Math.Clamp(value, MinSpeed, MaxSpeed));
    }

    /// <summary>Receives the beeper samples of each frame (emulation thread).</summary>
    public Action<short[]>? AudioFrame { get; set; }

    public void CopyFrame(int[] target)
    {
        lock (_frontBuffer) Array.Copy(_frontBuffer, target, _frontBuffer.Length);
    }

    /// <summary>
    /// Restarts, loads the program and types RUN. With <paramref name="useSnapshotMemory"/> the
    /// machine code, UDGs and RAMTOP of the imported snapshot are kept and LOAD "" CODE reads from it.
    /// </summary>
    public void RunProgram(byte[] program, bool useSnapshotMemory = false)
    {
        lock (_sync)
        {
            bool withSnapshot = useSnapshotMemory && _snapshotBase != null;
            _machine.RestoreSnapshot(withSnapshot ? _snapshotBase! : _bootState);
            _machine.TapeSource = withSnapshot ? _snapshotImage : null;
            // The editor holds the tape's first program: its LOADs go on from the block after it.
            MountTape(_tapeProgramEnd);
            _machine.LoadBasicProgram(program);
            _machine.TypeRun();
            // Type RUN at full speed so the user doesn't watch the keystrokes.
            while (_machine.Injector.IsBusy) _machine.RunFrame();
        }
    }

    /// <summary>Prepares (or with null, forgets) the memory of an imported 48K snapshot. Returns its RAMTOP.</summary>
    public int? SetSnapshotMemory(byte[]? image)
    {
        lock (_sync)
        {
            _snapshotImage = image;
            _snapshotBase = null;
            if (image == null) return null;

            _machine.RestoreSnapshot(_bootState);
            int ramTop = _machine.AttachSnapshotMemory(image);
            _snapshotBase = _machine.SaveSnapshot();
            _machine.RestoreSnapshot(_bootState); // keep the TV showing a clean machine
            return ramTop;
        }
    }

    /// <summary>
    /// Puts a tape in the cassette player (or with null, takes it out), with its head at the block
    /// <paramref name="start"/>. <paramref name="programEnd"/> is the block after the BASIC program
    /// that <see cref="RunProgram"/> replaces.
    /// </summary>
    public void SetTape(TapeFile? tape, int start = 0, int programEnd = 0)
    {
        lock (_sync)
        {
            _tape = tape;
            _tapeStart = start;
            _tapeProgramEnd = programEnd;
            MountTape();
        }
    }

    /// <summary>Restarts, takes the tape back to where its head was put and types LOAD "".</summary>
    public void LoadTape()
    {
        lock (_sync)
        {
            _machine.TapeSource = null;
            _machine.RestoreSnapshot(_bootState);
            MountTape();
            _machine.TypeLoad();
            while (_machine.Injector.IsBusy) _machine.RunFrame();
        }
    }

    /// <summary>
    /// Load the tapes like a real Spectrum: at their real speed, with the stripes on the border and
    /// the sound of the tape. Otherwise the ROM blocks load instantly and the rest at full speed.
    /// </summary>
    public bool RealTapeLoading
    {
        get { lock (_sync) return _machine.RealTapeLoading; }
        set { lock (_sync) _machine.RealTapeLoading = value; }
    }

    /// <summary>True while a loader is reading the tape signal (it is wound at full speed meanwhile, unless loading in real time).</summary>
    public bool IsTapeLoading
    {
        get { lock (_sync) return _machine.IsTapeLoading; }
    }

    /// <summary>Block the tape head is at (0-based).</summary>
    public int TapeBlock
    {
        get { lock (_sync) return _machine.Tape?.BlockIndex ?? 0; }
    }

    private void MountTape(int? block = null) =>
        _machine.Tape = _tape != null ? new TapePlayer(_tape, block ?? _tapeStart) : null;

    /// <summary>Continues a snapshot exactly where it was saved.</summary>
    public void ResumeSnapshot(MachineSnapshot state)
    {
        lock (_sync)
        {
            MountTape();
            _machine.TapeSource = null;
            _machine.RestoreSnapshot(state);
        }
    }

    // ----- Machine code ----------------------------------------------------------

    /// <summary>Copy of the whole 64 KB memory (for the disassembler).</summary>
    public byte[] CopyMemory()
    {
        lock (_sync) return (byte[])_machine.Memory.Clone();
    }

    /// <summary>POKEs code into the running machine without stopping it.</summary>
    public void LoadMachineCode(IEnumerable<(int Address, byte[] Bytes)> blocks)
    {
        lock (_sync)
            foreach (var (address, bytes) in blocks) _machine.Poke(address, bytes);
    }

    /// <summary>
    /// Restarts the Spectrum, reserves memory with CLEAR when the code is above the BASIC area,
    /// POKEs the code and runs it with RANDOMIZE USR <paramref name="entry"/>. Returns RAMTOP.
    /// </summary>
    public int RunMachineCode(IEnumerable<(int Address, byte[] Bytes)> blocks, int lowestAddress, int entry)
    {
        lock (_sync)
        {
            _machine.TapeSource = null;
            MountTape();
            _machine.RestoreSnapshot(_bootState);
            int ramTop = lowestAddress is >= 0x5D00 and < 0xFF58 ? _machine.SetRamTop(lowestAddress - 1) : _machine.ReadWord(SystemVariables.RamTop);
            foreach (var (address, bytes) in blocks) _machine.Poke(address, bytes);
            _machine.LoadBasicProgram(BasicCompiler.Analyze($"10 RANDOMIZE USR {entry}").ToProgramBytes());
            _machine.TypeRun();
            while (_machine.Injector.IsBusy) _machine.RunFrame();
            return ramTop;
        }
    }

    public CpuState GetCpuState()
    {
        lock (_sync)
        {
            var c = _machine.Cpu;
            return new CpuState(c.PC, c.SP, c.AF, c.BC, c.DE, c.HL, c.IX, c.IY,
                c.AFAlt, c.BCAlt, c.DEAlt, c.HLAlt, c.I, c.R, c.InterruptMode, c.IFF1, c.Halted, _machine.FrameCount);
        }
    }

    /// <summary>Current UDG shapes in the running machine.</summary>
    public byte[] ReadUdgs()
    {
        lock (_sync) return _machine.ReadUdgs();
    }

    /// <summary>State of a freshly booted Spectrum waiting in the editor (its memory must not be modified).</summary>
    public MachineSnapshot BootState => _bootState;

    /// <summary>UDG shapes of a freshly booted Spectrum (copies of the letters A-U).</summary>
    public byte[] DefaultUdgs() => Spectrum48.ReadUdgs(_bootState.Memory);

    public void WriteUdgs(byte[] data, int firstIndex)
    {
        lock (_sync) _machine.WriteUdgs(data, firstIndex);
    }

    public void Break()
    {
        lock (_sync) _machine.TypeBreak();
    }

    public void ResetMachine()
    {
        lock (_sync)
        {
            _machine.TapeSource = null;
            MountTape(); // rewound, so LOAD "" can be typed by hand
            _machine.RestoreSnapshot(_bootState);
        }
    }

    public void TypeChord(SpectrumKey[] chord)
    {
        lock (_sync) _machine.Injector.Enqueue(chord);
    }

    public JoystickType Joystick
    {
        get { lock (_sync) return _machine.Joystick; }
        set
        {
            lock (_sync)
            {
                _machine.Joystick = value;
                _machine.JoystickState = JoystickInput.None;
            }
        }
    }

    public void SetJoystickState(JoystickInput state)
    {
        lock (_sync) _machine.JoystickState = state;
    }

    public void SetKeys(IEnumerable<SpectrumKey> pressed)
    {
        lock (_sync)
        {
            _machine.ReleaseAllKeys();
            foreach (var key in pressed) _machine.SetKey(key, true);
        }
    }

    public EmulatorStatus GetStatus()
    {
        lock (_sync)
        {
            var (line, statement) = _machine.CurrentLine;
            return new EmulatorStatus(_machine.Injector.IsBusy, _machine.IsWaitingForCommand,
                _machine.LastReportCode, line, statement);
        }
    }

    private void Loop()
    {
        TimeBeginPeriod(1);
        try
        {
            var clock = Stopwatch.StartNew();
            long frame = 0;
            double budget = 0; // emulated frames owed (fractional at slow speeds)
            while (_running)
            {
                // Every 20 ms of real time the Spectrum advances Speed frames: at x0.5 one frame
                // every other tick, at x4 four frames per tick (the screen shows the last one).
                double speed = Speed;
                budget = Math.Min(budget + speed, MaxFramesPerTick);
                int frames = (int)budget;
                budget -= frames;

                if (frames > 0)
                {
                    bool realTime = Math.Abs(speed - 1) < 0.001;
                    lock (_sync)
                    {
                        for (int i = 0; i < frames; i++)
                        {
                            _machine.RunFrame();
                            // Sound only makes sense at real speed; otherwise it would be chopped up.
                            if (realTime) AudioFrame?.Invoke(_machine.Beeper.Samples);
                        }
                        // A loader reading the tape signal: wind it as fast as this PC allows, in silence.
                        if (_machine.IsTapeLoading && !_machine.RealTapeLoading)
                        {
                            double until = clock.Elapsed.TotalMilliseconds + TapeBurstMilliseconds;
                            while (_machine.IsTapeLoading && clock.Elapsed.TotalMilliseconds < until) _machine.RunFrame();
                        }
                        bool flash = (_machine.FrameCount & 16) != 0;
                        ScreenRenderer.Render(_machine.Memory, _machine.LastFrameBorder, flash, _backBuffer);
                    }
                    lock (_frontBuffer) Array.Copy(_backBuffer, _frontBuffer, _backBuffer.Length);
                    FrameReady?.Invoke();
                }

                frame++;
                double target = frame * FrameMilliseconds;
                double now = clock.Elapsed.TotalMilliseconds;
                if (now - target > 250) // fell far behind (debugger, sleep...): resynchronise
                {
                    frame = (long)(now / FrameMilliseconds);
                    continue;
                }
                while ((now = clock.Elapsed.TotalMilliseconds) < target)
                {
                    if (target - now > 2) Thread.Sleep(1);
                    else Thread.SpinWait(100);
                }
            }
        }
        finally
        {
            TimeEndPeriod(1);
        }
    }

    public void Dispose()
    {
        _running = false;
        _thread.Join(500);
    }

    [DllImport("winmm.dll", EntryPoint = "timeBeginPeriod")]
    private static extern uint TimeBeginPeriod(uint milliseconds);

    [DllImport("winmm.dll", EntryPoint = "timeEndPeriod")]
    private static extern uint TimeEndPeriod(uint milliseconds);
}

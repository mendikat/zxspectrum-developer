namespace ZxSpectrum.Core.Tapes;

/// <summary>
/// A tape in the cassette player: produces the EAR signal as emulated time goes by and hands
/// over whole blocks to the ROM loader trap.
/// </summary>
public sealed class TapePlayer
{
    private const long StopTimeout = 2 * 3_500_000; // a loader that keeps listening restarts a stopped tape

    private readonly TapeFile _tape;
    private IEnumerator<TapePulse> _signal;
    private long _remaining; // T-states left of the current pulse
    private bool _stopped;
    private long _stoppedFor;

    public TapePlayer(TapeFile tape, int startBlock = 0)
    {
        _tape = tape;
        _signal = null!;
        Seek(startBlock);
    }

    public TapeFile Tape => _tape;

    /// <summary>Signal level at the EAR socket.</summary>
    public bool Level { get; private set; }

    /// <summary>Block the tape is at (a block's trailing pause already counts as the next one).</summary>
    public int BlockIndex { get; private set; }

    public bool AtEnd { get; private set; }

    public void Seek(int block)
    {
        _signal?.Dispose();
        BlockIndex = Math.Clamp(block, 0, _tape.Blocks.Count);
        _signal = _tape.Signal(BlockIndex).GetEnumerator();
        _remaining = 0;
        _stopped = false;
        Level = false;
        AtEnd = BlockIndex >= _tape.Blocks.Count;
    }

    /// <summary>The program starts listening again: a tape stopped by a "stop the tape" block goes on.</summary>
    public void Start() => _stopped = false;

    /// <summary>Plays the tape for some T-states.</summary>
    public void Advance(long tStates)
    {
        if (AtEnd) return;
        if (_stopped)
        {
            _stoppedFor += tStates;
            if (_stoppedFor < StopTimeout) return;
            _stopped = false;
        }

        while (tStates >= _remaining)
        {
            tStates -= _remaining;
            _remaining = 0;
            if (!_signal.MoveNext())
            {
                AtEnd = true;
                Level = false;
                BlockIndex = _tape.Blocks.Count;
                return;
            }

            var pulse = _signal.Current;
            BlockIndex = pulse.Block;
            switch (pulse.Edge)
            {
                case TapeEdge.Toggle: Level = !Level; break;
                case TapeEdge.Low: Level = false; break;
                case TapeEdge.High: Level = true; break;
                case TapeEdge.Stop:
                    _stopped = true;
                    _stoppedFor = 0;
                    return;
            }
            _remaining = pulse.Length;
        }
        _remaining -= tStates;
    }

    /// <summary>
    /// If the next thing on the tape is a block the ROM loader can read, returns its bytes
    /// (flag + contents + checksum) and moves the tape past it. Otherwise returns null.
    /// </summary>
    public byte[]? TakeRomBlock()
    {
        int i = BlockIndex;
        while (i < _tape.Blocks.Count && _tape.Blocks[i].IsSilent) i++;
        if (i >= _tape.Blocks.Count || !_tape.Blocks[i].IsRomBlock) return null;
        Seek(i + 1);
        return _tape.Blocks[i].Data;
    }
}

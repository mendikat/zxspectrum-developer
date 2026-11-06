namespace ZxSpectrum.Core.Machine;

/// <summary>
/// Types key chords automatically, one per few frames, as if a person pressed them.
/// Used to send RUN, BREAK and symbols typed on the PC keyboard.
/// </summary>
public sealed class KeyInjector
{
    private const int HoldFrames = 4;
    private const int ReleaseFrames = 6;

    private readonly Queue<SpectrumKey[]> _queue = new();
    private SpectrumKey[]? _current;
    private int _framesLeft;
    private bool _holding;

    /// <summary>Injected matrix state (bit = 0 means pressed).</summary>
    public byte[] Rows { get; } = [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF];

    /// <summary>True while a chord is being held; physical keys are ignored meanwhile.</summary>
    public bool IsHolding => _holding;

    public bool IsBusy => _current != null || _queue.Count > 0;

    public void Enqueue(params SpectrumKey[] chord) => _queue.Enqueue(chord);

    public void Clear()
    {
        _queue.Clear();
        _current = null;
        _holding = false;
        Array.Fill(Rows, (byte)0xFF);
    }

    /// <summary>Advances one frame.</summary>
    public void Tick()
    {
        if (_current != null && --_framesLeft > 0) return;

        if (_current != null && _holding)
        {
            // Release phase.
            _holding = false;
            _framesLeft = ReleaseFrames;
            Array.Fill(Rows, (byte)0xFF);
            return;
        }

        _current = null;
        if (_queue.Count == 0) return;

        _current = _queue.Dequeue();
        _holding = true;
        _framesLeft = HoldFrames;
        Array.Fill(Rows, (byte)0xFF);
        foreach (var key in _current)
            Rows[key.Row()] &= (byte)~key.Mask();
    }
}

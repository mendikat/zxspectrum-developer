namespace ZxSpectrum.Core.Machine;

/// <summary>
/// Converts the speaker bit (port 0xFE, bit 4) into 16-bit PCM, one frame at a time.
/// Each sample is the average speaker level over its slice of the frame, so tones keep
/// their exact pitch; a DC-blocking filter removes the offset of a speaker left on.
/// The tape signal at the EAR socket is mixed in too, softer, as a real Spectrum lets it be heard while loading.
/// </summary>
public sealed class Beeper
{
    public const int SampleRate = 44100;
    public const int SamplesPerFrame = SampleRate / 50; // 882
    private const double Volume = 7000;
    private const double TapeVolume = 0.35; // relative to the speaker

    private readonly Channel _speaker = new();
    private readonly Channel _tape = new();
    private double _previousInput = double.NaN;
    private double _previousOutput;

    /// <summary>Samples of the last completed frame.</summary>
    public short[] Samples { get; } = new short[SamplesPerFrame];

    /// <summary>Speaker changes since start-up (useful for tests and activity indicators).</summary>
    public long EdgeCount { get; private set; }

    /// <summary>True if the last frame contained any sound.</summary>
    public bool LastFrameHadSound { get; private set; }

    public void SetLevel(int tStateInFrame, bool level)
    {
        _speaker.Add(tStateInFrame, level);
        EdgeCount++;
    }

    /// <summary>Level of the tape signal heard through the EAR socket (only changes are recorded).</summary>
    public void SetTapeLevel(int tStateInFrame, bool level) => _tape.Add(tStateInFrame, level);

    public void EndFrame(int frameTStates)
    {
        double tPerSample = (double)frameTStates / SamplesPerFrame;
        LastFrameHadSound = _speaker.HasEdges || _tape.HasEdges;
        _speaker.BeginFrame();
        _tape.BeginFrame();

        for (int s = 0; s < SamplesPerFrame; s++)
        {
            double start = s * tPerSample;
            bool last = s == SamplesPerFrame - 1;
            double input = _speaker.Average(start, tPerSample, last) * 2 - 1     // -1 .. +1
                         + (_tape.Average(start, tPerSample, last) * 2 - 1) * TapeVolume;
            if (double.IsNaN(_previousInput)) _previousInput = input;
            double output = input - _previousInput + 0.995 * _previousOutput; // DC blocker
            _previousInput = input;
            _previousOutput = output;
            Samples[s] = (short)Math.Clamp(output * Volume, short.MinValue, short.MaxValue);
        }

        _speaker.EndFrame();
        _tape.EndFrame();
    }

    /// <summary>A square signal described by its changes of level within the frame.</summary>
    private sealed class Channel
    {
        private readonly List<(int TState, bool Level)> _edges = new(256);
        private bool _level, _sampleLevel, _lastAdded;
        private int _next;

        public bool HasEdges => _edges.Count > 0;

        public void Add(int tState, bool level)
        {
            if (level == _lastAdded) return;
            _lastAdded = level;
            _edges.Add((tState, level));
        }

        public void BeginFrame()
        {
            _sampleLevel = _level;
            _next = 0;
        }

        /// <summary>Fraction of the slice [start, start + length) with the signal high.</summary>
        public double Average(double start, double length, bool lastSample)
        {
            double end = lastSample ? double.MaxValue : start + length;
            double t = start, high = 0;
            while (_next < _edges.Count && _edges[_next].TState < end)
            {
                double at = Math.Max(start, _edges[_next].TState);
                if (_sampleLevel) high += at - t;
                t = at;
                _sampleLevel = _edges[_next].Level;
                _next++;
            }
            if (_sampleLevel) high += Math.Min(end, start + length) - t;
            return high / length;
        }

        public void EndFrame()
        {
            _level = _sampleLevel;
            _edges.Clear();
        }
    }
}

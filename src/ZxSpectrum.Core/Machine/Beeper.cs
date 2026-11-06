namespace ZxSpectrum.Core.Machine;

/// <summary>
/// Converts the speaker bit (port 0xFE, bit 4) into 16-bit PCM, one frame at a time.
/// Each sample is the average speaker level over its slice of the frame, so tones keep
/// their exact pitch; a DC-blocking filter removes the offset of a speaker left on.
/// </summary>
public sealed class Beeper
{
    public const int SampleRate = 44100;
    public const int SamplesPerFrame = SampleRate / 50; // 882
    private const double Volume = 7000;

    private readonly List<(int TState, bool Level)> _edges = new(256);
    private bool _level;
    private double _previousInput = -1;
    private double _previousOutput;

    /// <summary>Samples of the last completed frame.</summary>
    public short[] Samples { get; } = new short[SamplesPerFrame];

    /// <summary>Speaker changes since start-up (useful for tests and activity indicators).</summary>
    public long EdgeCount { get; private set; }

    /// <summary>True if the last frame contained any sound.</summary>
    public bool LastFrameHadSound { get; private set; }

    public void SetLevel(int tStateInFrame, bool level)
    {
        _edges.Add((tStateInFrame, level));
        EdgeCount++;
    }

    public void EndFrame(int frameTStates)
    {
        double tPerSample = (double)frameTStates / SamplesPerFrame;
        bool level = _level;
        int edge = 0;
        LastFrameHadSound = _edges.Count > 0;

        for (int s = 0; s < SamplesPerFrame; s++)
        {
            double start = s * tPerSample;
            double end = s == SamplesPerFrame - 1 ? double.MaxValue : start + tPerSample;
            double t = start;
            double high = 0;
            while (edge < _edges.Count && _edges[edge].TState < end)
            {
                double at = Math.Max(start, _edges[edge].TState);
                if (level) high += at - t;
                t = at;
                level = _edges[edge].Level;
                edge++;
            }
            if (level) high += Math.Min(end, start + tPerSample) - t;

            double input = high / tPerSample * 2 - 1;                   // -1 .. +1
            double output = input - _previousInput + 0.995 * _previousOutput; // DC blocker
            _previousInput = input;
            _previousOutput = output;
            Samples[s] = (short)Math.Clamp(output * Volume, short.MinValue, short.MaxValue);
        }

        _level = level;
        _edges.Clear();
    }
}

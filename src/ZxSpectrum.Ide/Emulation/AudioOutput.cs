using NAudio.Wave;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Ide.Emulation;

/// <summary>Plays the beeper samples produced by the emulator, one frame at a time.</summary>
public sealed class AudioOutput : IDisposable
{
    private static readonly TimeSpan MaxLatency = TimeSpan.FromMilliseconds(150);

    private readonly BufferedWaveProvider _buffer;
    private readonly WaveOut? _device;
    private readonly byte[] _bytes = new byte[Beeper.SamplesPerFrame * 2];

    public AudioOutput()
    {
        _buffer = new BufferedWaveProvider(new WaveFormat(Beeper.SampleRate, 16, 1), TimeSpan.FromMilliseconds(500))
        {
            DiscardOnBufferOverflow = true,
        };
        try
        {
            _device = new WaveOut { BufferMilliseconds = 30, NumberOfBuffers = 3 };
            _device.Init(_buffer);
            _device.Play();
        }
        catch (Exception ex) when (ex is NAudio.MmException or InvalidOperationException)
        {
            _device?.Dispose();
            _device = null; // no sound card: run silently
        }
    }

    public bool IsAvailable => _device != null;

    public bool Muted { get; set; }

    /// <summary>Called on the emulation thread after every frame.</summary>
    public void Push(short[] samples)
    {
        if (_device == null) return;
        // The emulator and the sound card run on different clocks: drop a frame now and then
        // rather than letting the delay grow.
        if (_buffer.BufferedDuration > MaxLatency) return;

        if (Muted) Array.Clear(_bytes);
        else Buffer.BlockCopy(samples, 0, _bytes, 0, _bytes.Length);
        _buffer.AddSamples(_bytes, 0, _bytes.Length);
    }

    public void Dispose()
    {
        _device?.Stop();
        _device?.Dispose();
    }
}

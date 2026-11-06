namespace ZxSpectrum.Core.Cpu;

/// <summary>Memory and I/O as seen by the Z80.</summary>
public interface IZ80Bus
{
    byte ReadMemory(ushort address);
    void WriteMemory(ushort address, byte value);
    byte ReadPort(ushort port);
    void WritePort(ushort port, byte value);
}

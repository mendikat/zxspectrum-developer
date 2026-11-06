namespace ZxSpectrum.Core.Machine;

/// <summary>Addresses of the 48K ROM system variables used by the IDE.</summary>
public static class SystemVariables
{
    public const ushort ErrNr = 23610;   // 1 byte: error code - 1 (255 = OK)
    public const ushort Flags = 23611;
    public const ushort LastK = 23560;
    public const ushort Ppc = 23621;     // line being executed
    public const ushort SubPpc = 23623;  // statement within the line
    public const ushort Vars = 23627;
    public const ushort Prog = 23635;
    public const ushort NxtLin = 23637;
    public const ushort DatAdd = 23639;
    public const ushort ELine = 23641;
    public const ushort KCur = 23643;
    public const ushort ChAdd = 23645;
    public const ushort XPtr = 23647;
    public const ushort WorkSp = 23649;
    public const ushort StkBot = 23651;
    public const ushort StkEnd = 23653;
    public const ushort FlagX = 23665;
    public const ushort Udg = 23675;
    public const ushort RamTop = 23730;
}

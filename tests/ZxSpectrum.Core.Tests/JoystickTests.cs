using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Tests;

public class JoystickTests
{
    private static readonly Lazy<MachineSnapshot> Booted = new(() =>
    {
        var zx = new Spectrum48();
        zx.Boot();
        return zx.SaveSnapshot();
    });

    /// <summary>Runs a program with the joystick held and returns the first screen line.</summary>
    private static string RunWithJoystick(string source, JoystickType type, JoystickInput held)
    {
        // The program starts while ENTER (of RUN) is still down: wait a moment before reading.
        source = "5 FOR n=1 TO 300: NEXT n\n" + source;
        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value);
        zx.LoadBasicProgram(BasicCompiler.Analyze(source).ToProgramBytes());
        zx.TypeRun();
        while (zx.Injector.IsBusy) zx.RunFrame(); // let RUN be typed before touching the joystick
        zx.Joystick = type;
        zx.JoystickState = held;
        for (int i = 0; i < 200; i++) zx.RunFrame();
        return ScreenText.Read(zx.Memory)[0];
    }

    [Theory]
    [InlineData(JoystickInput.Right, "1")]
    [InlineData(JoystickInput.Left | JoystickInput.Fire, "18")]
    [InlineData(JoystickInput.Up | JoystickInput.Down, "12")]
    [InlineData(JoystickInput.None, "0")]
    public void Kempston_IsReadOnPort31(JoystickInput held, string expected) =>
        Assert.Equal(expected, RunWithJoystick("10 PRINT IN 31", JoystickType.Kempston, held));

    [Fact]
    public void Kempston_NotConnected_ReadsNothing() =>
        Assert.Equal("0", RunWithJoystick("10 PRINT IN 31", JoystickType.None, JoystickInput.Fire));

    [Theory]
    [InlineData(JoystickType.Sinclair1, JoystickInput.Left, "6")]
    [InlineData(JoystickType.Sinclair1, JoystickInput.Right, "7")]
    [InlineData(JoystickType.Sinclair1, JoystickInput.Down, "8")]
    [InlineData(JoystickType.Sinclair1, JoystickInput.Up, "9")]
    [InlineData(JoystickType.Sinclair1, JoystickInput.Fire, "0")]
    [InlineData(JoystickType.Sinclair2, JoystickInput.Left, "1")]
    [InlineData(JoystickType.Sinclair2, JoystickInput.Right, "2")]
    [InlineData(JoystickType.Sinclair2, JoystickInput.Down, "3")]
    [InlineData(JoystickType.Sinclair2, JoystickInput.Up, "4")]
    [InlineData(JoystickType.Sinclair2, JoystickInput.Fire, "5")]
    [InlineData(JoystickType.Cursor, JoystickInput.Left, "5")]
    [InlineData(JoystickType.Cursor, JoystickInput.Down, "6")]
    [InlineData(JoystickType.Cursor, JoystickInput.Up, "7")]
    [InlineData(JoystickType.Cursor, JoystickInput.Right, "8")]
    [InlineData(JoystickType.Cursor, JoystickInput.Fire, "0")]
    public void Sinclair_PressesNumberKeys(JoystickType type, JoystickInput held, string key) =>
        Assert.Equal(key, RunWithJoystick("10 IF INKEY$=\"\" THEN GO TO 10\n20 PRINT INKEY$", type, held));
}

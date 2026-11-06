namespace ZxSpectrum.Core.Basic;

public enum DiagnosticSeverity { Error, Warning }

/// <summary>A problem found in the source.</summary>
/// <param name="Line">0-based line in the source text.</param>
/// <param name="Column">0-based column in that line.</param>
/// <param name="Length">Characters to underline (at least 1).</param>
public sealed record Diagnostic(int Line, int Column, int Length, string Message, DiagnosticSeverity Severity)
{
    public bool IsError => Severity == DiagnosticSeverity.Error;
}

using System.Windows.Markup;

namespace ZxSpectrum.Ide.Localization;

/// <summary>
/// A text in both languages, for XAML: <c>Header="{l:T 'Archivo', 'File'}"</c>. The language is fixed at start-up,
/// so the value is resolved once when the element is created.
/// </summary>
[MarkupExtensionReturnType(typeof(string))]
public sealed class TExtension(string spanish, string english) : MarkupExtension
{
    public string Spanish { get; } = spanish;
    public string English { get; } = english;

    public override object ProvideValue(IServiceProvider serviceProvider) => Loc.T(Spanish, English);
}

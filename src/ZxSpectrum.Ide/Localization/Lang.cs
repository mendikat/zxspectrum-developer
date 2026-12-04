using System.Windows;

namespace ZxSpectrum.Ide.Localization;

/// <summary>
/// For rich XAML text that cannot be a single string: the block is written once per language and
/// <c>l:Lang.Only="es"</c> / <c>l:Lang.Only="en"</c> hides the one that is not in the current language.
/// </summary>
public static class Lang
{
    public static readonly DependencyProperty OnlyProperty = DependencyProperty.RegisterAttached(
        "Only", typeof(string), typeof(Lang), new PropertyMetadata(null, OnOnlyChanged));

    public static string? GetOnly(DependencyObject element) => (string?)element.GetValue(OnlyProperty);

    public static void SetOnly(DependencyObject element, string? value) => element.SetValue(OnlyProperty, value);

    private static void OnOnlyChanged(DependencyObject d, DependencyPropertyChangedEventArgs e)
    {
        if (d is UIElement element && e.NewValue is string code)
            element.Visibility = Loc.FromCode(code) == Loc.Current ? Visibility.Visible : Visibility.Collapsed;
    }
}

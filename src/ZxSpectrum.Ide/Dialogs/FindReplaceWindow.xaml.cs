using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Input;
using ICSharpCode.AvalonEdit;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>Find / replace over the BASIC editor. Stays open while you keep editing.</summary>
public partial class FindReplaceWindow : Window
{
    private readonly TextEditor _editor;

    // Remembered between openings of the window.
    private static string _lastFind = "", _lastReplace = "";
    private static bool _lastMatchCase, _lastWholeWord, _lastRegex;

    public FindReplaceWindow(TextEditor editor)
    {
        _editor = editor;
        InitializeComponent();
        FindBox.Text = _lastFind;
        ReplaceBox.Text = _lastReplace;
        MatchCase.IsChecked = _lastMatchCase;
        WholeWord.IsChecked = _lastWholeWord;
        UseRegex.IsChecked = _lastRegex;
        Closed += (_, _) =>
        {
            _lastFind = FindBox.Text;
            _lastReplace = ReplaceBox.Text;
            _lastMatchCase = MatchCase.IsChecked == true;
            _lastWholeWord = WholeWord.IsChecked == true;
            _lastRegex = UseRegex.IsChecked == true;
            _editor.Focus();
        };
    }

    /// <summary>Shows the window in find-only or find-and-replace mode, seeded with the selection.</summary>
    public void Open(bool replace)
    {
        Title = replace ? Loc.T("Reemplazar", "Replace") : Loc.T("Buscar", "Find");
        var visibility = replace ? Visibility.Visible : Visibility.Collapsed;
        ReplaceLabel.Visibility = ReplaceBox.Visibility = ReplaceButton.Visibility = ReplaceAllButton.Visibility = visibility;

        string selected = _editor.SelectedText;
        if (selected.Length > 0 && !selected.Contains('\n')) FindBox.Text = selected;
        ResultText.Text = "";
        Show();
        Activate();
        FindBox.Focus();
        FindBox.SelectAll();
    }

    public bool HasSearch => FindBox.Text.Length > 0;

    private Regex? BuildRegex()
    {
        if (FindBox.Text.Length == 0) return null;
        string pattern = UseRegex.IsChecked == true ? FindBox.Text : Regex.Escape(FindBox.Text);
        if (WholeWord.IsChecked == true) pattern = $@"\b{pattern}\b";
        try
        {
            return new Regex(pattern, (MatchCase.IsChecked == true ? RegexOptions.None : RegexOptions.IgnoreCase) | RegexOptions.Multiline);
        }
        catch (ArgumentException ex)
        {
            ResultText.Text = Loc.T("Expresión regular no válida: ", "Invalid regular expression: ") + ex.Message;
            return null;
        }
    }

    /// <summary>Selects the next (or previous) match, wrapping around the document.</summary>
    public bool FindNext(bool backwards = false)
    {
        if (BuildRegex() is not { } regex) return false;
        string text = _editor.Text;
        Match? match = null;
        if (!backwards)
        {
            int from = _editor.SelectionStart + _editor.SelectionLength;
            match = regex.Match(text, Math.Min(from, text.Length));
            if (!match.Success) match = regex.Match(text, 0);
        }
        else
        {
            var all = regex.Matches(text).Where(m => m.Length > 0).ToList();
            match = all.LastOrDefault(m => m.Index < _editor.SelectionStart) ?? all.LastOrDefault();
        }

        if (match is not { Success: true })
        {
            ResultText.Text = Loc.T($"No se encuentra «{FindBox.Text}».", $"«{FindBox.Text}» not found.");
            return false;
        }
        _editor.Select(match.Index, match.Length);
        var location = _editor.Document.GetLocation(match.Index);
        _editor.ScrollTo(location.Line, location.Column);
        ResultText.Text = Loc.T($"Fila {location.Line}, columna {location.Column}.", $"Row {location.Line}, column {location.Column}.");
        return true;
    }

    private void FindNext_Click(object sender, RoutedEventArgs e) => FindNext();

    private void FindPrevious_Click(object sender, RoutedEventArgs e) => FindNext(backwards: true);

    private void Replace_Click(object sender, RoutedEventArgs e)
    {
        if (BuildRegex() is not { } regex) return;
        // Replace the current selection if it is a match, then move to the next one.
        var current = regex.Match(_editor.SelectedText);
        if (_editor.SelectionLength > 0 && current.Success && current.Length == _editor.SelectionLength)
        {
            string replacement = UseRegex.IsChecked == true ? current.Result(ReplaceBox.Text) : ReplaceBox.Text;
            _editor.Document.Replace(_editor.SelectionStart, _editor.SelectionLength, replacement);
        }
        FindNext();
    }

    private void ReplaceAll_Click(object sender, RoutedEventArgs e)
    {
        if (BuildRegex() is not { } regex) return;
        var matches = regex.Matches(_editor.Text).Where(m => m.Length > 0).ToList();
        if (matches.Count == 0)
        {
            ResultText.Text = Loc.T($"No se encuentra «{FindBox.Text}».", $"«{FindBox.Text}» not found.");
            return;
        }
        var document = _editor.Document;
        document.BeginUpdate(); // a single undo step
        try
        {
            foreach (var m in matches.OrderByDescending(m => m.Index))
                document.Replace(m.Index, m.Length, UseRegex.IsChecked == true ? m.Result(ReplaceBox.Text) : ReplaceBox.Text);
        }
        finally
        {
            document.EndUpdate();
        }
        ResultText.Text = Loc.T($"{matches.Count} {(matches.Count == 1 ? "reemplazo" : "reemplazos")}. Ctrl+Z en el editor los deshace.", $"{matches.Count} {(matches.Count == 1 ? "replacement" : "replacements")}. Ctrl+Z in the editor undoes them.");
    }

    private void Close_Executed(object sender, ExecutedRoutedEventArgs e) => Close();
}

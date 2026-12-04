using System.Windows;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using ZxSpectrum.Core.Help;
using ZxSpectrum.Ide.Editor;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>What the help window needs from the IDE.</summary>
public interface IHelpHost
{
    /// <summary>Runs an example program on the Spectrum without touching the user's program.</summary>
    void RunExample(string code);

    void OpenBasicManual();
}

public sealed record HelpListItem(string Id, string Title, string Subtitle, string Group);

/// <summary>Browser for the BASIC reference: index, search, history and nicely laid out pages.</summary>
public partial class HelpBrowserWindow : Window
{
    public const string HomeId = "";
    private static string ErrorsGroup => Loc.T("Informes de error", "Error reports");

    private static readonly string[] CategoryOrder =
    [
        Loc.T("Conceptos", "Concepts"), Loc.T("Pantalla y texto", "Screen and text"), Loc.T("Colores", "Colours"), Loc.T("Gráficos y sonido", "Graphics and sound"), Loc.T("Control del programa", "Program control"), Loc.T("Variables y datos", "Variables and data"),
        Loc.T("Funciones numéricas", "Numeric functions"), Loc.T("Cadenas", "Strings"), Loc.T("Memoria y código máquina", "Memory and machine code"), Loc.T("Cinta y periféricos", "Tape and peripherals"),
    ];

    private static readonly Brush TextBrush = Frozen(0xE2, 0xE2, 0xE6);
    private static readonly Brush MutedBrush = Frozen(0x9A, 0x9A, 0xA5);
    private static readonly Brush AccentBrush = Frozen(0x3C, 0xC8, 0xE0);
    private static readonly Brush LinkBrush = Frozen(0x5B, 0x9B, 0xFF);
    private static readonly Brush CodeBackground = Frozen(0x14, 0x14, 0x18);
    private static readonly Brush InlineCodeBackground = Frozen(0x2C, 0x2C, 0x34);
    private static readonly Brush InlineCodeBrush = Frozen(0xD7, 0xBA, 0x7D);
    private static readonly Brush NoteBackground = Frozen(0x26, 0x24, 0x1C);
    private static readonly Brush NoteBorder = Frozen(0xF2, 0xD2, 0x4B);
    private static readonly Brush ErrorBorder = Frozen(0xF0, 0x52, 0x4F);
    private static readonly Brush ChipBackground = Frozen(0x2A, 0x2A, 0x34);
    private static readonly FontFamily CodeFont = new("Consolas");

    private readonly IHelpHost _host;
    private readonly BasicHelp _help = BasicHelp.Instance;
    private readonly List<HelpListItem> _index;
    private readonly Stack<string> _back = new();
    private readonly Stack<string> _forward = new();
    private string _current = HomeId;
    private bool _syncingList;

    public HelpBrowserWindow(IHelpHost host)
    {
        _host = host;
        InitializeComponent();

        _index =
        [
            .. _help.Entries
                .OrderBy(e => Array.IndexOf(CategoryOrder, e.Category) is var i && i < 0 ? 99 : i)
                .ThenBy(e => e.Category == Loc.T("Conceptos", "Concepts") ? "" : e.Title, StringComparer.CurrentCulture)
                .Select(e => new HelpListItem(e.Id, e.Title, e.Summary, e.Category)),
            .. _help.Errors.Select(e => new HelpListItem(e.Id, $"{e.Code}  {e.Message}", e.Title, ErrorsGroup)),
        ];
        Pages.Source = _index;
        ResultCount.Text = Loc.T($"{_help.Entries.Count} fichas y {_help.Errors.Count} informes de error", $"{_help.Entries.Count} pages and {_help.Errors.Count} error reports");
        ShowPage(HomeId, record: false);
    }

    private CollectionViewSource Pages => (CollectionViewSource)FindResource("Pages");

    // ----- Navigation ------------------------------------------------------------

    /// <summary>Shows a page by id ("print", "error:2"...), or the home page.</summary>
    public void ShowPage(string id, bool record = true)
    {
        var document = id == HomeId ? HomePage()
            : id.StartsWith("error:", StringComparison.Ordinal) && _help.FindError(id[6..]) is { } error ? ErrorPage(error)
            : _help.Find(id) is { } entry ? EntryPage(entry)
            : null;
        if (document == null) return;

        if (record && id != _current)
        {
            _back.Push(_current);
            _forward.Clear();
        }
        _current = id;
        PageViewer.Document = document;
        PageViewer.Document.PagePadding = new Thickness(36, 26, 36, 40);
        UpdateNavigation();
        SelectInList(id);
    }

    private void UpdateNavigation()
    {
        BackButton.IsEnabled = _back.Count > 0;
        ForwardButton.IsEnabled = _forward.Count > 0;
        Breadcrumb.Text = _current == HomeId ? Loc.T("Referencia de BASIC", "BASIC Reference")
            : _current.StartsWith("error:", StringComparison.Ordinal) ? $"{ErrorsGroup}  ›  {_current[6..]}"
            : _help.Find(_current) is { } e ? $"{e.Category}  ›  {e.Title}" : "";
    }

    private void SelectInList(string id)
    {
        _syncingList = true;
        PageList.SelectedItem = PageList.Items.OfType<HelpListItem>().FirstOrDefault(i => i.Id == id);
        if (PageList.SelectedItem != null) PageList.ScrollIntoView(PageList.SelectedItem);
        _syncingList = false;
    }

    private void PageList_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!_syncingList && PageList.SelectedItem is HelpListItem item) ShowPage(item.Id);
    }

    private void Back_Click(object sender, RoutedEventArgs e)
    {
        if (_back.Count == 0) return;
        _forward.Push(_current);
        ShowPage(_back.Pop(), record: false);
    }

    private void Forward_Click(object sender, RoutedEventArgs e)
    {
        if (_forward.Count == 0) return;
        _back.Push(_current);
        ShowPage(_forward.Pop(), record: false);
    }

    private void Home_Click(object sender, RoutedEventArgs e) => ShowPage(HomeId);

    private void Manual_Click(object sender, RoutedEventArgs e) => _host.OpenBasicManual();

    private void Window_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        if (key == Key.Left && Keyboard.Modifiers == ModifierKeys.Alt) { Back_Click(sender, e); e.Handled = true; }
        else if (key == Key.Right && Keyboard.Modifiers == ModifierKeys.Alt) { Forward_Click(sender, e); e.Handled = true; }
        else if (key == Key.F && Keyboard.Modifiers == ModifierKeys.Control) { SearchBox.Focus(); SearchBox.SelectAll(); e.Handled = true; }
        else if (key == Key.Escape) { Close(); e.Handled = true; }
    }

    // ----- Search ----------------------------------------------------------------

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        string query = SearchBox.Text.Trim();
        SearchHint.Visibility = SearchBox.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
        if (query.Length == 0)
        {
            Pages.Source = _index;
            ResultCount.Text = Loc.T($"{_help.Entries.Count} fichas y {_help.Errors.Count} informes de error", $"{_help.Entries.Count} pages and {_help.Errors.Count} error reports");
            return;
        }

        var results = _help.Search(query).Select(r => r switch
        {
            HelpEntry entry => new HelpListItem(entry.Id, entry.Title, entry.Summary, Loc.T("Resultados", "Results")),
            HelpError error => new HelpListItem(error.Id, $"{error.Code}  {error.Message}", error.Title, Loc.T("Resultados", "Results")),
            _ => null,
        }).OfType<HelpListItem>().ToList();
        Pages.Source = results;
        ResultCount.Text = results.Count == 0 ? Loc.T($"Nada encontrado para «{query}»", $"Nothing found for «{query}»") : Loc.T($"{results.Count} resultados · Intro abre el primero", $"{results.Count} results · Enter opens the first one");
    }

    private void SearchBox_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter && PageList.Items.Count > 0 && PageList.Items[0] is HelpListItem first)
        {
            ShowPage(first.Id);
            e.Handled = true;
        }
        else if (e.Key == Key.Down && PageList.Items.Count > 0)
        {
            PageList.SelectedIndex = 0;
            (PageList.ItemContainerGenerator.ContainerFromIndex(0) as UIElement)?.Focus();
            e.Handled = true;
        }
    }

    // ----- Pages -------------------------------------------------------------------

    private FlowDocument HomePage()
    {
        var doc = NewDocument();
        doc.Blocks.Add(PageTitle(Loc.T("Referencia de BASIC", "BASIC Reference")));
        doc.Blocks.Add(Lead(Loc.T("Todas las órdenes y funciones del Sinclair BASIC del ZX Spectrum 48K, con ejemplos que puedes probar al momento.", "Every command and function of ZX Spectrum 48K Sinclair BASIC, with examples you can try right away.")));
        doc.Blocks.Add(Rich(Loc.T("Pulsa `F1` sobre cualquier palabra del editor para ir directo a su ficha. En la lista de problemas, el botón de ayuda explica cada error. Escribe en el buscador lo que quieras hacer: «color», «tecla», «aleatorio», «sonido»…", "Press `F1` on any word in the editor to go straight to its page. In the problem list, the help button explains each error. Type in the search box what you want to do: «colour», «key», «random», «sound»…")));

        foreach (var group in _help.Entries.GroupBy(e => e.Category)
                     .OrderBy(g => Array.IndexOf(CategoryOrder, g.Key) is var i && i < 0 ? 99 : i))
        {
            doc.Blocks.Add(SectionTitle(group.Key));
            var paragraph = new Paragraph { Margin = new Thickness(0, 0, 0, 4), LineHeight = 26 };
            bool first = true;
            foreach (var entry in group.OrderBy(e => group.Key == Loc.T("Conceptos", "Concepts") ? "" : e.Title, StringComparer.CurrentCulture))
            {
                if (!first) paragraph.Inlines.Add(new Run("   ·   ") { Foreground = MutedBrush });
                paragraph.Inlines.Add(Link(entry.Title, entry.Id));
                first = false;
            }
            doc.Blocks.Add(paragraph);
        }

        doc.Blocks.Add(SectionTitle(ErrorsGroup));
        var errors = new Paragraph { LineHeight = 26 };
        foreach (var error in _help.Errors)
        {
            errors.Inlines.Add(Link($"{error.Code} {error.Message}", error.Id));
            errors.Inlines.Add(new Run("   ") { Foreground = MutedBrush });
        }
        doc.Blocks.Add(errors);
        return doc;
    }

    private FlowDocument EntryPage(HelpEntry entry)
    {
        var doc = NewDocument();
        doc.Blocks.Add(Chip(entry.Category));
        doc.Blocks.Add(PageTitle(entry.Title));
        doc.Blocks.Add(Lead(entry.Summary));

        if (entry.Syntax.Count > 0)
        {
            doc.Blocks.Add(SectionTitle(Loc.T("Sintaxis", "Syntax")));
            doc.Blocks.Add(CodeBlock(string.Join("\n", entry.Syntax), hasLineNumbers: false));
        }

        doc.Blocks.Add(SectionTitle(Loc.T("Descripción", "Description")));
        foreach (string paragraph in entry.Description) doc.Blocks.Add(Rich(paragraph));

        if (entry.Parameters.Count > 0)
        {
            doc.Blocks.Add(SectionTitle(Loc.T("Parámetros", "Parameters")));
            doc.Blocks.Add(ParameterTable(entry.Parameters));
        }

        if (entry.Examples.Count > 0)
        {
            doc.Blocks.Add(SectionTitle(entry.Examples.Count == 1 ? Loc.T("Ejemplo", "Example") : Loc.T("Ejemplos", "Examples")));
            foreach (var example in entry.Examples) AddExample(doc, example);
        }

        if (entry.Notes.Count > 0) doc.Blocks.Add(Callout(Loc.T("A tener en cuenta", "Things to bear in mind"), entry.Notes, NoteBorder));

        if (entry.Errors.Count > 0)
        {
            doc.Blocks.Add(SectionTitle(Loc.T("Errores que puede dar", "Errors it can give")));
            var list = new Paragraph { LineHeight = 26 };
            foreach (string code in entry.Errors)
            {
                if (_help.FindError(code) is not { } error) continue;
                list.Inlines.Add(Link($"{error.Code} {error.Message}", error.Id));
                list.Inlines.Add(new Run($"  {error.Title}") { Foreground = MutedBrush });
                list.Inlines.Add(new LineBreak());
            }
            doc.Blocks.Add(list);
        }

        AddRelated(doc, entry.Related);
        return doc;
    }

    private FlowDocument ErrorPage(HelpError error)
    {
        var doc = NewDocument();
        doc.Blocks.Add(Chip(Loc.T("Informe de error del Spectrum", "Spectrum error report")));
        var title = PageTitle($"{error.Code} {error.Message}");
        title.FontFamily = CodeFont;
        doc.Blocks.Add(title);
        doc.Blocks.Add(Lead(error.Title));
        doc.Blocks.Add(Rich(error.Description));

        if (error.Causes.Count > 0) doc.Blocks.Add(Callout(Loc.T("Causas habituales", "Common causes"), error.Causes, ErrorBorder));
        if (error.Fixes.Count > 0) doc.Blocks.Add(Callout(Loc.T("Cómo arreglarlo", "How to fix it"), error.Fixes, Frozen(0x3D, 0xD6, 0x6B)));
        if (error.Example is { } example)
        {
            doc.Blocks.Add(SectionTitle(Loc.T("Ejemplo que lo provoca", "Example that causes it")));
            AddExample(doc, example);
        }
        doc.Blocks.Add(Rich(Loc.T("El Spectrum muestra el informe abajo con el número de línea y de sentencia donde ocurrió, por ejemplo `", "The Spectrum shows the report at the bottom with the line and statement number where it happened, for example `") +
                            Loc.T($"{error.Code} {error.Message}, 20:1`: línea 20, primera sentencia.", $"{error.Code} {error.Message}, 20:1`: line 20, first statement.")));
        AddRelated(doc, error.Related);
        return doc;
    }

    private void AddExample(FlowDocument doc, HelpExample example)
    {
        doc.Blocks.Add(new Paragraph(new Run(example.Title)) { FontSize = 15.5, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, 12, 0, 6) });
        doc.Blocks.Add(CodeBlock(example.Code, hasLineNumbers: true));

        var run = new Button { Margin = new Thickness(0, 0, 8, 0), Padding = new Thickness(12, 5, 12, 5) };
        run.Content = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Children =
            {
                new TextBlock { Text = "", FontFamily = (FontFamily)FindResource("IconFont"), Foreground = Frozen(0x3D, 0xD6, 0x6B), Margin = new Thickness(0, 0, 8, 0), VerticalAlignment = VerticalAlignment.Center },
                new TextBlock { Text = Loc.T("Probar en el Spectrum", "Try it on the Spectrum") },
            },
        };
        run.ToolTip = Loc.T("Ejecuta este ejemplo en la pantalla del Spectrum. Tu programa del editor no se toca.", "Runs this example on the Spectrum screen. Your program in the editor is not touched.");
        run.Click += (_, _) => _host.RunExample(example.Code);

        var copy = new Button { Content = Loc.T("Copiar", "Copy"), Padding = new Thickness(12, 5, 12, 5) };
        copy.Click += (_, _) =>
        {
            Clipboard.SetText(example.Code + "\n");
            copy.Content = Loc.T("Copiado ✓", "Copied ✓");
        };
        doc.Blocks.Add(new BlockUIContainer(new StackPanel { Orientation = Orientation.Horizontal, Children = { run, copy } })
        {
            Margin = new Thickness(0, 0, 0, 6),
        });

        if (example.Explanation != null)
        {
            var explanation = Rich(example.Explanation);
            explanation.Foreground = MutedBrush;
            explanation.FontStyle = FontStyles.Italic;
            doc.Blocks.Add(explanation);
        }
    }

    private void AddRelated(FlowDocument doc, IReadOnlyList<string> related)
    {
        var links = related.Select(id => _help.Find(id)).OfType<HelpEntry>().ToList();
        if (links.Count == 0) return;
        doc.Blocks.Add(SectionTitle(Loc.T("Ver también", "See also")));
        var paragraph = new Paragraph { LineHeight = 26 };
        for (int i = 0; i < links.Count; i++)
        {
            if (i > 0) paragraph.Inlines.Add(new Run("   ·   ") { Foreground = MutedBrush });
            paragraph.Inlines.Add(Link(links[i].Title, links[i].Id));
        }
        doc.Blocks.Add(paragraph);
    }

    // ----- Building blocks ---------------------------------------------------------

    private static FlowDocument NewDocument() => new()
    {
        FontFamily = new FontFamily("Segoe UI"),
        FontSize = 15,
        Foreground = TextBrush,
        Background = Brushes.Transparent,
        ColumnWidth = double.PositiveInfinity,
        TextAlignment = TextAlignment.Left,
        LineHeight = 23,
        MaxPageWidth = 980,
    };

    private static Paragraph PageTitle(string text) => new(new Run(text))
    {
        FontSize = 30, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, 2, 0, 6), LineHeight = 38,
    };

    private static Paragraph Lead(string text) => new(new Run(text))
    {
        FontSize = 18, Foreground = Frozen(0xC4, 0xC4, 0xCC), Margin = new Thickness(0, 0, 0, 14), LineHeight = 27,
    };

    private static Paragraph Chip(string text) => new(new Run($"  {text}  ")
    {
        Background = ChipBackground, Foreground = AccentBrush, FontSize = 12, FontWeight = FontWeights.SemiBold,
    })
    { Margin = new Thickness(0, 0, 0, 4) };

    private static Paragraph SectionTitle(string text) => new(new Run(text.ToUpperInvariant()))
    {
        FontSize = 12.5, FontWeight = FontWeights.Bold, Foreground = AccentBrush, Margin = new Thickness(0, 24, 0, 8),
    };

    /// <summary>Paragraph where `text between backticks` is shown as code.</summary>
    private static Paragraph Rich(string text)
    {
        var paragraph = new Paragraph { Margin = new Thickness(0, 0, 0, 10) };
        string[] parts = text.Split('`');
        for (int i = 0; i < parts.Length; i++)
        {
            if (parts[i].Length == 0) continue;
            paragraph.Inlines.Add(i % 2 == 1
                ? new Run(parts[i]) { FontFamily = CodeFont, Foreground = InlineCodeBrush, Background = InlineCodeBackground, FontSize = 14 }
                : new Run(parts[i]));
        }
        return paragraph;
    }

    private static Paragraph CodeBlock(string code, bool hasLineNumbers)
    {
        var paragraph = new Paragraph
        {
            FontFamily = CodeFont, FontSize = 14.5, LineHeight = 22, Background = CodeBackground,
            Padding = new Thickness(16, 12, 16, 12), Margin = new Thickness(0, 0, 0, 10),
            BorderBrush = AccentBrush, BorderThickness = new Thickness(3, 0, 0, 0),
        };
        paragraph.Inlines.AddRange(BasicCodeFormatter.Format(code, hasLineNumbers));
        return paragraph;
    }

    private static Section Callout(string heading, IEnumerable<string> items, Brush accent)
    {
        var section = new Section
        {
            Background = NoteBackground, BorderBrush = accent, BorderThickness = new Thickness(3, 0, 0, 0),
            Padding = new Thickness(16, 10, 16, 6), Margin = new Thickness(0, 18, 0, 8),
        };
        section.Blocks.Add(new Paragraph(new Run(heading)) { FontWeight = FontWeights.SemiBold, Foreground = accent, Margin = new Thickness(0, 0, 0, 6) });
        var list = new List { MarkerStyle = TextMarkerStyle.Disc, Margin = new Thickness(0), Padding = new Thickness(18, 0, 0, 0) };
        foreach (string item in items)
        {
            var paragraph = Rich(item);
            paragraph.Margin = new Thickness(0, 0, 0, 6);
            list.ListItems.Add(new ListItem(paragraph));
        }
        section.Blocks.Add(list);
        return section;
    }

    private static Table ParameterTable(IEnumerable<HelpParameter> parameters)
    {
        var table = new Table { CellSpacing = 0, Margin = new Thickness(0, 0, 0, 10) };
        table.Columns.Add(new TableColumn { Width = new GridLength(150) });
        table.Columns.Add(new TableColumn { Width = new GridLength(1, GridUnitType.Star) });
        var rows = new TableRowGroup();
        foreach (var parameter in parameters)
        {
            var row = new TableRow();
            row.Cells.Add(new TableCell(new Paragraph(new Run(parameter.Name) { FontFamily = CodeFont, Foreground = AccentBrush }))
            {
                Padding = new Thickness(0, 4, 12, 4),
            });
            var text = Rich(parameter.Text);
            text.Margin = new Thickness(0);
            row.Cells.Add(new TableCell(text) { Padding = new Thickness(0, 4, 0, 4) });
            rows.Rows.Add(row);
        }
        table.RowGroups.Add(rows);
        return table;
    }

    private Hyperlink Link(string text, string id)
    {
        var link = new Hyperlink(new Run(text)) { Foreground = LinkBrush, TextDecorations = null, Cursor = Cursors.Hand };
        link.Click += (_, _) => ShowPage(id);
        link.MouseEnter += (_, _) => link.TextDecorations = TextDecorations.Underline;
        link.MouseLeave += (_, _) => link.TextDecorations = null;
        return link;
    }

    private static Brush Frozen(byte r, byte g, byte b)
    {
        var brush = new SolidColorBrush(Color.FromRgb(r, g, b));
        brush.Freeze();
        return brush;
    }
}

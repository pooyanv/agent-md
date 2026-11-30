using Microsoft.Win32;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace AgentMD.Windows;

public partial class MainWindow : Window
{
    private enum ViewMode { Edit, Preview, Split }
    private ViewMode _mode = ViewMode.Edit;
    private string? _path;
    private bool _dirty;
    private bool _loading;
    private bool _refreshingPreview;
    private readonly DispatcherTimer _autosave = new() { Interval = TimeSpan.FromMilliseconds(1200) };
    private string _theme = "Housh UI";
    private string _direction = "Auto direction";
    private string _status = "Ready";
    private string _lastSavedText = "";
    private static readonly Regex ArabicScript = new(@"[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]", RegexOptions.Compiled);

    public MainWindow()
    {
        InitializeComponent();
        ThemePicker.SelectedIndex = 0;
        DirectionPicker.SelectedIndex = 0;
        SourceEditor.Text = "# Untitled\n\nStart writing in Markdown. Type `/` on an empty line for blocks.";
        _lastSavedText = SourceEditor.Text;
        _autosave.Tick += (_, _) => { _autosave.Stop(); if (_path is not null && _dirty) SaveTo(_path); };
        UpdateChrome();
    }

    private string TextValue => SourceEditor.Text;
    private void SetStatus(string value) { _status = value; StatusText.Text = value; }

    private void SourceEditor_TextChanged(object sender, TextChangedEventArgs e)
    {
        if (_loading) return;
        _dirty = TextValue != _lastSavedText;
        SetStatus(_dirty ? "Unsaved changes" : "Saved");
        UpdateChrome();
        RenderPreview();
        _autosave.Stop();
        if (_path is not null && _dirty) _autosave.Start();
        var caret = SourceEditor.CaretIndex;
        var lineStart = TextValue.LastIndexOf('\n', Math.Max(0, caret - 1));
        var line = TextValue[(lineStart + 1)..Math.Min(caret, TextValue.Length)];
        if (line == "/" && _mode != ViewMode.Preview) BlockPopup.IsOpen = true;
    }

    private void UpdateChrome()
    {
        var name = _path is null ? "Untitled" : Path.GetFileName(_path);
        FileTitle.Text = name + (_dirty ? " •" : "");
        var count = Regex.Matches(TextValue, @"\S+").Count;
        MetaText.Text = $"{_status} · {count} words";
        StatusText.Text = _status;
        WordCount.Text = $"{count} words";
        Title = $"{(_dirty ? "• " : "")}{name} - Agent MD";
        RefreshPreviewFonts();
    }

    private void SetMode(ViewMode mode)
    {
        _mode = mode;
        BlockPopup.IsOpen = false;
        SourceColumn.Width = mode == ViewMode.Preview ? new GridLength(0) : mode == ViewMode.Split ? new GridLength(1, GridUnitType.Star) : new GridLength(1, GridUnitType.Star);
        PreviewColumn.Width = mode == ViewMode.Edit ? new GridLength(0) : mode == ViewMode.Split ? new GridLength(1, GridUnitType.Star) : new GridLength(1, GridUnitType.Star);
        SourceEditor.Visibility = mode == ViewMode.Preview ? Visibility.Collapsed : Visibility.Visible;
        PreviewEditor.Visibility = mode == ViewMode.Edit ? Visibility.Collapsed : Visibility.Visible;
        PreviewEditor.IsReadOnly = mode != ViewMode.Split || IsFeatureFile;
        Splitter.Visibility = mode == ViewMode.Split ? Visibility.Visible : Visibility.Collapsed;
        SourceEditor.IsReadOnly = false;
        RenderPreview();
        if (mode == ViewMode.Edit) SourceEditor.Focus();
    }
    private void EditMode_Click(object sender, RoutedEventArgs e) => SetMode(ViewMode.Edit);
    private void PreviewMode_Click(object sender, RoutedEventArgs e) => SetMode(ViewMode.Preview);
    private void SplitMode_Click(object sender, RoutedEventArgs e) => SetMode(ViewMode.Split);

    private void Window_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        if ((Keyboard.Modifiers & ModifierKeys.Control) == 0) return;
        if (e.Key == Key.O) { OpenFile(); e.Handled = true; }
        else if (e.Key == Key.S && (Keyboard.Modifiers & ModifierKeys.Shift) != 0) { SaveAs(); e.Handled = true; }
        else if (e.Key == Key.S) { Save(); e.Handled = true; }
        else if (e.Key == Key.N) { NewDocument(); e.Handled = true; }
        else if (e.Key == Key.B) { WrapSelection("**"); e.Handled = true; }
        else if (e.Key == Key.I) { WrapSelection("*"); e.Handled = true; }
    }

    private void Window_Closing(object? sender, System.ComponentModel.CancelEventArgs e)
    {
        _autosave.Stop();
        if (!_dirty) return;
        var choice = MessageBox.Show(this, "Save changes before closing?", "Agent MD", MessageBoxButton.YesNoCancel, MessageBoxImage.Warning);
        if (choice == MessageBoxResult.Cancel) { e.Cancel = true; return; }
        if (choice == MessageBoxResult.Yes)
        {
            Save();
            if (_dirty) e.Cancel = true;
        }
    }

    private void SourceEditor_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape) BlockPopup.IsOpen = false;
        if (e.Key == Key.Enter && BlockPopup.IsOpen) { e.Handled = true; Heading1_Click(sender, e); }
    }

    private void Open_Click(object sender, RoutedEventArgs e) => OpenFile();
    private void OpenFile()
    {
        var dialog = new OpenFileDialog { Filter = "Markdown and Gherkin files (*.md;*.markdown;*.feature)|*.md;*.markdown;*.feature|All files (*.*)|*.*", CheckFileExists = true };
        if (dialog.ShowDialog(this) == true) OpenPath(dialog.FileName);
    }
    private void OpenPath(string path)
    {
        if (!new[] { ".md", ".markdown", ".feature" }.Contains(Path.GetExtension(path), StringComparer.OrdinalIgnoreCase))
        { SetStatus("Select a .md, .markdown, or .feature file."); return; }
        try
        {
            _loading = true;
            _autosave.Stop();
            SourceEditor.Text = File.ReadAllText(path, Encoding.UTF8);
            _path = Path.GetFullPath(path);
            _lastSavedText = SourceEditor.Text;
            _dirty = false;
            _loading = false;
            SetStatus("Ready");
            PreviewEditor.IsReadOnly = _mode != ViewMode.Split || IsFeatureFile;
            RenderPreview();
            UpdateChrome();
            AddRecent(_path);
        }
        catch (Exception ex) { _loading = false; SetStatus("Could not open file: " + ex.Message); }
    }

    private void Save_Click(object sender, RoutedEventArgs e) => Save();
    private void Save()
    {
        if (_path is null) { SaveAs(); return; }
        SaveTo(_path);
    }
    private void SaveAs()
    {
        var dialog = new SaveFileDialog { Filter = "Markdown file (*.md)|*.md|Markdown file (*.markdown)|*.markdown|Gherkin feature (*.feature)|*.feature", DefaultExt = ".md", AddExtension = true, FileName = _path is null ? "Untitled.md" : Path.GetFileName(_path) };
        if (dialog.ShowDialog(this) == true) SaveTo(dialog.FileName);
    }
    private void SaveTo(string path)
    {
        try
        {
            var fullPath = Path.GetFullPath(path);
            if (File.Exists(fullPath)) MakeRecoveryCopy(fullPath);
            var temp = fullPath + ".agentmd.tmp";
            File.WriteAllText(temp, TextValue, new UTF8Encoding(false));
            File.Move(temp, fullPath, true);
            _path = fullPath;
            _lastSavedText = TextValue;
            _dirty = false;
            SetStatus("Saved");
            UpdateChrome();
            PreviewEditor.IsReadOnly = _mode != ViewMode.Split || IsFeatureFile;
            RenderPreview();
            AddRecent(fullPath);
        }
        catch (Exception ex) { SetStatus("Save failed. Your edits remain open. " + ex.Message); }
    }
    private static void MakeRecoveryCopy(string path)
    {
        var folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AgentMD", "History");
        Directory.CreateDirectory(folder);
        var stamp = DateTime.Now.ToString("yyyyMMdd-HHmmss-fff");
        var backup = Path.Combine(folder, stamp + "-" + Path.GetFileName(path));
        File.Copy(path, backup, false);
    }
    private static void AddRecent(string path)
    {
        try
        {
            var folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AgentMD");
            Directory.CreateDirectory(folder);
            var file = Path.Combine(folder, "recent.txt");
            var list = File.Exists(file) ? File.ReadAllLines(file).Where(File.Exists).ToList() : new List<string>();
            list.RemoveAll(p => string.Equals(p, path, StringComparison.OrdinalIgnoreCase));
            list.Insert(0, path);
            File.WriteAllLines(file, list.Take(8));
        }
        catch { }
    }

    private void New_Click(object sender, RoutedEventArgs e) => NewDocument();
    private void NewDocument()
    {
        if (_dirty && MessageBox.Show(this, "Discard unsaved changes?", "Agent MD", MessageBoxButton.YesNo, MessageBoxImage.Warning) != MessageBoxResult.Yes) return;
        _autosave.Stop(); _loading = true; _path = null; SourceEditor.Text = "# Untitled\n\n"; _lastSavedText = SourceEditor.Text; _dirty = false; _loading = false;
        SetStatus("Ready"); UpdateChrome(); PreviewEditor.IsReadOnly = _mode != ViewMode.Split; RenderPreview(); SourceEditor.Focus();
    }

    private void More_Click(object sender, RoutedEventArgs e)
    {
        var menu = new ContextMenu();
        var openRecent = new MenuItem { Header = "Open recent" };
        try
        {
            var file = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AgentMD", "recent.txt");
            if (File.Exists(file)) foreach (var p in File.ReadAllLines(file).Where(File.Exists).Take(8))
            { var item = new MenuItem { Header = Path.GetFileName(p), Tag = p }; item.Click += (_, _) => OpenPath((string)item.Tag); openRecent.Items.Add(item); }
        }
        catch { }
        menu.Items.Add(openRecent);
        menu.Items.Add(new Separator());
        var saveAs = new MenuItem { Header = "Save As…" }; saveAs.Click += (_, _) => SaveAs(); menu.Items.Add(saveAs);
        var wrap = new MenuItem { Header = "Wrap code", IsCheckable = true, IsChecked = WrapCode.IsChecked == true }; wrap.Click += (_, _) => { WrapCode.IsChecked = wrap.IsChecked; RenderPreview(); }; menu.Items.Add(wrap);
        menu.PlacementTarget = (UIElement)sender; menu.IsOpen = true;
    }

    private void Blocks_Click(object sender, RoutedEventArgs e) { SourceEditor.Focus(); BlockPopup.PlacementTarget = SourceEditor; BlockPopup.IsOpen = true; }
    private void InsertAtLine(string prefix, string suffix = "")
    {
        var caret = SourceEditor.CaretIndex;
        var text = TextValue;
        var start = text.LastIndexOf('\n', Math.Max(0, caret - 1)) + 1;
        var end = text.IndexOf('\n', caret);
        if (end < 0) end = text.Length;
        var selectedLine = text[start..end];
        if (selectedLine == "/") { text = text.Remove(start, 1); end--; caret--; }
        var addition = (start == 0 || text[start - 1] == '\n' ? "" : "\n") + prefix + (selectedLine.Length > 0 && selectedLine != "/" ? selectedLine : "") + suffix;
        SourceEditor.Text = text.Insert(start, addition);
        SourceEditor.CaretIndex = Math.Min(start + addition.Length, SourceEditor.Text.Length); SourceEditor.Focus(); BlockPopup.IsOpen = false;
    }
    private void Heading1_Click(object sender, RoutedEventArgs e) => InsertAtLine("# ");
    private void Heading2_Click(object sender, RoutedEventArgs e) => InsertAtLine("## ");
    private void Heading3_Click(object sender, RoutedEventArgs e) => InsertAtLine("### ");
    private void Heading4_Click(object sender, RoutedEventArgs e) => InsertAtLine("#### ");
    private void Bullet_Click(object sender, RoutedEventArgs e) => InsertAtLine("- ");
    private void Task_Click(object sender, RoutedEventArgs e) => InsertAtLine("- [ ] ");
    private void Quote_Click(object sender, RoutedEventArgs e) => InsertAtLine("> ");
    private void Callout_Click(object sender, RoutedEventArgs e) => InsertAtLine("> [!NOTE]\n> ");
    private void Code_Click(object sender, RoutedEventArgs e) => InsertAtLine("```text\n", "\n```");
    private void Table_Click(object sender, RoutedEventArgs e) => InsertAtLine("| Column 1 | Column 2 |\n| --- | --- |\n|  |  |\n|  |  |\n");
    private void FormatBold_Click(object sender, RoutedEventArgs e) => WrapSelection("**");
    private void FormatItalic_Click(object sender, RoutedEventArgs e) => WrapSelection("*");
    private void WrapSelection(string marker)
    {
        SourceEditor.Focus(); var start = SourceEditor.SelectionStart; var length = SourceEditor.SelectionLength;
        var selected = SourceEditor.SelectedText;
        SourceEditor.Text = TextValue.Insert(start + length, marker).Insert(start, marker);
        SourceEditor.Select(start + marker.Length, length); SourceEditor.Focus();
    }

    private void ThemePicker_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (ThemePicker.SelectedItem is not ComboBoxItem item) return;
        _theme = item.Content?.ToString() ?? "Housh UI"; ApplyTheme(); RenderPreview();
    }
    private void ApplyTheme()
    {
        Color bg, fg, muted, accent, code;
        if (_theme == "Deep Dreams") { bg = Color.FromRgb(0x19, 0x19, 0x1C); fg = Color.FromRgb(0xE7, 0xE5, 0xEA); muted = Color.FromRgb(0xA7, 0xA2, 0xAC); accent = Color.FromRgb(0x86, 0x6C, 0x8D); code = Color.FromRgb(0x22, 0x22, 0x27); }
        else if (_theme == "Khesht") { bg = Color.FromRgb(0x18, 0x18, 0x1A); fg = Color.FromRgb(0xF0, 0xEB, 0xE6); muted = Color.FromRgb(0xB5, 0xA9, 0xA0); accent = Color.FromRgb(0xD9, 0x70, 0x4F); code = Color.FromRgb(0x2B, 0x25, 0x24); }
        else { bg = Color.FromRgb(0xF7, 0xF6, 0xF3); fg = Color.FromRgb(0x75, 0x73, 0x6A); muted = Color.FromRgb(0x75, 0x73, 0x6A); accent = Color.FromRgb(0x00, 0xA6, 0x93); code = Color.FromRgb(0xE6, 0xEC, 0xD8); }
        Background = new SolidColorBrush(bg); Foreground = new SolidColorBrush(fg);
        Header.Background = Toolbar.Background = Footer.Background = new SolidColorBrush(bg);
        SourceEditor.Foreground = new SolidColorBrush(fg); SourceEditor.CaretBrush = new SolidColorBrush(accent);
        MetaText.Foreground = StatusText.Foreground = WordCount.Foreground = new SolidColorBrush(muted);
        PreviewEditor.Document.Background = new SolidColorBrush(bg); PreviewEditor.Document.Foreground = new SolidColorBrush(fg);
        _ = code;
    }
    private void DirectionPicker_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (DirectionPicker.SelectedItem is not ComboBoxItem item) return;
        _direction = item.Content?.ToString() ?? "Auto direction"; ApplyDirection();
    }
    private void ApplyDirection()
    {
        var rtl = _direction switch { "Persian (RTL)" or "Arabic (RTL)" => true, "English (LTR)" => false, _ => ArabicScript.IsMatch(TextValue) };
        SourceEditor.FlowDirection = rtl ? System.Windows.FlowDirection.RightToLeft : System.Windows.FlowDirection.LeftToRight;
        PreviewEditor.FlowDirection = SourceEditor.FlowDirection;
        SourceEditor.FontFamily = rtl ? new FontFamily("pack://application:,,,/Assets/#AzarMehr DS2") : new FontFamily("pack://application:,,,/Assets/#Inter");
    }
    private void RefreshPreviewFonts() => ApplyDirection();

    private void Window_DragOver(object sender, DragEventArgs e) => e.Effects = e.Data.GetDataPresent(DataFormats.FileDrop) ? DragDropEffects.Copy : DragDropEffects.None;
    private void Window_Drop(object sender, DragEventArgs e)
    {
        if (e.Data.GetData(DataFormats.FileDrop) is string[] paths && paths.Length > 0) OpenPath(paths[0]);
    }

    private void RenderPreview()
    {
        if (_refreshingPreview || PreviewEditor is null) return;
        _refreshingPreview = true;
        try
        {
            var doc = new FlowDocument { FontFamily = SourceEditor.FontFamily, FontSize = 17, PagePadding = new Thickness(0), LineHeight = 28 };
            var bg = _theme == "Housh UI" ? Color.FromRgb(0xE6, 0xEC, 0xD8) : Color.FromRgb(0x2A, 0x29, 0x2E);
            var fg = _theme == "Deep Dreams" ? Color.FromRgb(0xE7, 0xE5, 0xEA) : _theme == "Khesht" ? Color.FromRgb(0xF0, 0xEB, 0xE6) : Color.FromRgb(0x75, 0x73, 0x6A);
            var accent = _theme == "Deep Dreams" ? Color.FromRgb(0x86, 0x6C, 0x8D) : _theme == "Khesht" ? Color.FromRgb(0xD9, 0x70, 0x4F) : Color.FromRgb(0x00, 0xA6, 0x93);
            var lines = TextValue.Replace("\r\n", "\n").Split('\n');
            if (IsFeatureFile)
            {
                AddFeatureLines(doc, lines, accent, fg, bg);
                PreviewEditor.Document = doc;
                ApplyDirection();
                return;
            }
            for (var i = 0; i < lines.Length; i++)
            {
                var line = lines[i];
                if (line.StartsWith("```") )
                {
                    var language = line[3..].Trim();
                    var code = new StringBuilder(); i++;
                    while (i < lines.Length && !lines[i].StartsWith("```")) { code.AppendLine(lines[i]); i++; }
                    var p = new Paragraph { FontFamily = new FontFamily("pack://application:,,,/Assets/#Cascadia Code"), FontSize = 13, Background = new SolidColorBrush(bg), Padding = new Thickness(14), Margin = new Thickness(0, 8, 0, 12), Foreground = new SolidColorBrush(fg), BorderBrush = new SolidColorBrush(accent), BorderThickness = new Thickness(1), Tag = "code:" + language };
                    if (language.Equals("json", StringComparison.OrdinalIgnoreCase)) AddJsonRuns(p, code.ToString().TrimEnd(), accent, fg, _theme);
                    else p.Inlines.Add(new Run(code.ToString().TrimEnd()));
                    doc.Blocks.Add(p); continue;
                }
                var heading = Regex.Match(line, "^(#{1,4})\\s+(.+)$");
                if (heading.Success)
                {
                    var level = heading.Groups[1].Length;
                    var titleFont = _theme == "Housh UI" && !ArabicScript.IsMatch(heading.Groups[2].Value) ? new FontFamily("pack://application:,,,/Assets/#Fraunces") : SourceEditor.FontFamily;
                    var p = new Paragraph(ParseInline(heading.Groups[2].Value, accent, fg)) { FontFamily = titleFont, FontSize = level switch { 1 => 34, 2 => 27, 3 => 22, _ => 19 }, FontWeight = _theme == "Housh UI" ? FontWeights.Normal : FontWeights.SemiBold, Foreground = new SolidColorBrush(accent), Margin = new Thickness(0, level == 1 ? 20 : 15, 0, 8), LineHeight = (level switch { 1 => 34, 2 => 27, 3 => 22, _ => 19 }) * 1.25, Tag = "h" + level };
                    doc.Blocks.Add(p); continue;
                }
                if (string.IsNullOrWhiteSpace(line)) continue;
                if (line.TrimStart().StartsWith('|'))
                {
                    var rows = new List<string[]>();
                    while (i < lines.Length && lines[i].TrimStart().StartsWith('|'))
                    {
                        var cells = lines[i].Trim().Trim('|').Split('|').Select(s => s.Trim()).ToArray();
                        if (cells.Any(c => !Regex.IsMatch(c, "^:?-{3,}:?$"))) rows.Add(cells);
                        i++;
                    }
                    i--;
                    if (rows.Count > 0)
                    {
                        var count = rows.Max(r => r.Length); var tableLine = _theme == "Housh UI" ? accent : Color.FromRgb(0x3A, 0x38, 0x3E); var table = new Table { CellSpacing = 0, BorderBrush = new SolidColorBrush(tableLine), BorderThickness = _theme == "Housh UI" ? new Thickness(1) : new Thickness(0), Margin = new Thickness(0, 10, 0, 14) };
                        for (var c = 0; c < count; c++) table.Columns.Add(new TableColumn());
                        foreach (var row in rows.Select((r, idx) => (r, idx)))
                        {
                            var group = table.RowGroups.Count == 0 ? new TableRowGroup() : table.RowGroups[0]; if (table.RowGroups.Count == 0) table.RowGroups.Add(group);
                            var tr = new TableRow(); group.Rows.Add(tr);
                            for (var c = 0; c < count; c++)
                            {
                                var isHeader = row.idx == 0; var text = c < row.r.Length ? row.r[c] : "";
                                var cell = new TableCell(new Paragraph(ParseInline(text, accent, fg))) { Padding = new Thickness(10, 7, 10, 7), BorderBrush = new SolidColorBrush(tableLine), BorderThickness = _theme == "Housh UI" ? new Thickness(0, 0, 1, 1) : new Thickness(0), Background = isHeader ? new SolidColorBrush(Color.FromArgb(28, accent.R, accent.G, accent.B)) : null };
                                if (isHeader) cell.Foreground = new SolidColorBrush(accent);
                                if (isHeader) cell.FontWeight = FontWeights.SemiBold;
                                tr.Cells.Add(cell);
                            }
                        }
                        doc.Blocks.Add(table); continue;
                    }
                }
                if (line.StartsWith("> "))
                {
                    var p = new Paragraph(ParseInline(line[2..].Replace("[!NOTE]", "NOTE"), accent, fg)) { BorderBrush = new SolidColorBrush(accent), BorderThickness = new Thickness(3, 0, 0, 0), Padding = new Thickness(12, 2, 0, 2), Foreground = new SolidColorBrush(fg), Margin = new Thickness(0, 7, 0, 7), Tag = "quote" };
                    doc.Blocks.Add(p); continue;
                }
                var list = Regex.Match(line, "^\\s*(?:[-*+]\\s+|\\d+\\.\\s+)(.*)$");
                if (list.Success)
                {
                    var body = Regex.Replace(list.Groups[1].Value, @"^\[[ xX]\]\s*", "☐ ");
                    var listTag = line.Contains("[ ]") || line.Contains("[x]") || line.Contains("[X]") ? "task" : "list";
                    if (listTag == "task") body = Regex.Replace(body, "^☐\\s*", "");
                    var p = new Paragraph(ParseInline(body, accent, fg)) { Margin = new Thickness(18, 2, 0, 2), Tag = listTag };
                    doc.Blocks.Add(p); continue;
                }
                if (line.Trim() == "---") { doc.Blocks.Add(new Paragraph(new Run("────────────────────────")) { Foreground = new SolidColorBrush(accent) }); continue; }
                doc.Blocks.Add(new Paragraph(ParseInline(line, accent, fg)) { Margin = new Thickness(0, 3, 0, 7), Foreground = new SolidColorBrush(fg), Tag = "p" });
            }
            PreviewEditor.Document = doc;
            ApplyDirection();
        }
        finally { _refreshingPreview = false; }
    }

    private bool IsFeatureFile => string.Equals(Path.GetExtension(_path), ".feature", StringComparison.OrdinalIgnoreCase);

    private static void AddFeatureLines(FlowDocument doc, string[] lines, Color accent, Color foreground, Color soft)
    {
        var inDocString = false;
        foreach (var line in lines)
        {
            var trimmed = line.Trim();
            var fontSize = 14.0;
            var color = foreground;
            var background = Brushes.Transparent;
            if (trimmed.StartsWith("\"\"\"") || trimmed.StartsWith("```")) { inDocString = !inDocString; background = new SolidColorBrush(soft); }
            else if (inDocString || trimmed.StartsWith('|')) background = new SolidColorBrush(soft);
            else if (trimmed.StartsWith('#')) color = Color.FromArgb(180, foreground.R, foreground.G, foreground.B);
            else if (trimmed.StartsWith('@') || Regex.IsMatch(trimmed, @"^(?:Feature|Rule|Scenario Outline|Scenario Template|Scenario|Examples|Example)\s*:", RegexOptions.IgnoreCase))
            { color = accent; fontSize = trimmed.StartsWith("Feature", StringComparison.OrdinalIgnoreCase) ? 20 : 16; }
            else if (Regex.IsMatch(trimmed, @"^(?:Background:|Given\s|When\s|Then\s|And\s|But\s|\*\s)", RegexOptions.IgnoreCase)) color = accent;
            var p = new Paragraph(new Run(line.Length == 0 ? " " : line))
            {
                FontFamily = new FontFamily("pack://application:,,,/Assets/#Cascadia Code"),
                FontSize = fontSize,
                Foreground = new SolidColorBrush(color),
                Background = background,
                Margin = new Thickness(0, 0, 0, 2),
                Padding = new Thickness(4, 0, 4, 0)
            };
            doc.Blocks.Add(p);
        }
    }

    private static void AddJsonRuns(Paragraph paragraph, string code, Color accent, Color foreground, string theme)
    {
        var tokenPattern = new Regex("\"(?:\\\\.|[^\"\\\\])*\"(?=\\s*:)|\"(?:\\\\.|[^\"\\\\])*\"|-?\\d+(?:\\.\\d+)?(?:[eE][+-]?\\d+)?|\\b(?:true|false|null)\\b|[{}\\[\\]:,]");
        var index = 0;
        foreach (Match token in tokenPattern.Matches(code))
        {
            if (token.Index > index) paragraph.Inlines.Add(new Run(code[index..token.Index]));
            var value = token.Value;
            var isKey = value.StartsWith('"') && Regex.IsMatch(code[(token.Index + token.Length)..], @"^\s*:");
            var color = isKey ? accent : value.StartsWith('"')
                ? theme == "Housh UI" ? Color.FromRgb(0x5D, 0x78, 0x42) : Color.FromRgb(0xC8, 0xD9, 0xA8)
                : Regex.IsMatch(value, @"^-?\d") ? theme == "Housh UI" ? Color.FromRgb(0x9B, 0x62, 0x13) : Color.FromRgb(0xE3, 0xB5, 0x72)
                : value is "true" or "false" or "null" ? theme == "Housh UI" ? Color.FromRgb(0xA8, 0x50, 0x37) : Color.FromRgb(0xE0, 0x8C, 0x69) : foreground;
            paragraph.Inlines.Add(new Run(value) { Foreground = new SolidColorBrush(color) });
            index = token.Index + token.Length;
        }
        if (index < code.Length) paragraph.Inlines.Add(new Run(code[index..]));
    }

    private void WrapCode_Changed(object sender, RoutedEventArgs e) => RenderPreview();

    private void PreviewEditor_TextChanged(object sender, TextChangedEventArgs e)
    {
        if (_refreshingPreview || _mode != ViewMode.Split || PreviewEditor.IsReadOnly) return;
        _loading = true;
        SourceEditor.Text = SerializeDocument(PreviewEditor.Document);
        _loading = false;
        _dirty = TextValue != _lastSavedText;
        SetStatus(_dirty ? "Unsaved changes" : "Saved");
        UpdateChrome();
        _autosave.Stop();
        if (_path is not null && _dirty) _autosave.Start();
    }

    private static string SerializeDocument(FlowDocument document)
    {
        var blocks = document.Blocks.Cast<Block>().Select(SerializeBlock).Where(s => !string.IsNullOrWhiteSpace(s));
        return string.Join("\n\n", blocks).Replace("\r\n", "\n").TrimEnd();
    }

    private static string SerializeBlock(Block block)
    {
        if (block is Table table)
        {
            var rows = table.RowGroups.SelectMany(g => g.Rows).Select(row => "| " + string.Join(" | ", row.Cells.Select(cell => string.Join(" ", cell.Blocks.Cast<Block>().Select(SerializeBlock)).Replace("\n", " ").Trim().Replace("|", "\\|"))) + " |").ToList();
            if (rows.Count == 0) return "";
            var columnCount = table.RowGroups[0].Rows[0].Cells.Count;
            rows.Insert(1, "| " + string.Join(" | ", Enumerable.Repeat("---", columnCount)) + " |");
            return string.Join("\n", rows);
        }
        if (block is Paragraph p)
        {
            var value = SerializeInlines(p.Inlines);
            var tag = p.Tag?.ToString() ?? "p";
            if (tag.StartsWith("code:")) return $"```{tag[5..]}\n{value.TrimEnd()}\n```";
            if (tag.StartsWith('h')) return $"{new string('#', Math.Clamp(int.Parse(tag[1..]), 1, 4))} {value}";
            if (tag == "quote") return string.Join("\n", value.Split('\n').Select(line => "> " + line));
            if (tag == "task") return "- [ ] " + value;
            if (tag == "list") return "- " + value;
            return value;
        }
        return "";
    }

    private static string SerializeInlines(InlineCollection inlines)
    {
        var result = new StringBuilder();
        foreach (var inline in inlines)
        {
            switch (inline)
            {
                case Run run: result.Append(run.Text); break;
                case LineBreak: result.Append('\n'); break;
                case Bold bold: result.Append("**").Append(SerializeInlines(bold.Inlines)).Append("**"); break;
                case Italic italic: result.Append('*').Append(SerializeInlines(italic.Inlines)).Append('*'); break;
                case Hyperlink link: result.Append('[').Append(SerializeInlines(link.Inlines)).Append("](").Append(link.NavigateUri?.AbsoluteUri ?? "").Append(')'); break;
                case Span span: result.Append(SerializeInlines(span.Inlines)); break;
                default: result.Append(inline.ContentStart.GetTextInRun(LogicalDirection.Forward)); break;
            }
        }
        return result.ToString();
    }

    private Inline ParseInline(string text, Color accent, Color foreground)
    {
        var span = new Span(); var pattern = new Regex(@"(`[^`]+`|\*\*[^*]+\*\*|\*[^*]+\*|\[[^\]]+\]\([^)]+\))");
        var at = 0;
        foreach (Match m in pattern.Matches(text))
        {
            if (m.Index > at) span.Inlines.Add(new Run(text[at..m.Index]));
            var token = m.Value;
            if (token.StartsWith('`')) span.Inlines.Add(new Run(token[1..^1]) { FontFamily = new FontFamily("Cascadia Code"), FontSize = 14, Background = new SolidColorBrush(Color.FromArgb(42, accent.R, accent.G, accent.B)), Foreground = new SolidColorBrush(accent) });
            else if (token.StartsWith("**")) span.Inlines.Add(new Bold(new Run(token[2..^2])));
            else if (token.StartsWith('*')) span.Inlines.Add(new Italic(new Run(token[1..^1])));
            else
            {
                var link = Regex.Match(token, @"\[([^\]]+)\]\(([^)]+)\)");
                var hyperlink = new Hyperlink(new Run(link.Groups[1].Value)) { NavigateUri = Uri.TryCreate(link.Groups[2].Value, UriKind.Absolute, out var uri) ? uri : null, Foreground = new SolidColorBrush(accent) };
                hyperlink.RequestNavigate += (_, args) => { try { Process.Start(new ProcessStartInfo(args.Uri.AbsoluteUri) { UseShellExecute = true }); } catch { } };
                span.Inlines.Add(hyperlink);
            }
            at = m.Index + m.Length;
        }
        if (at < text.Length) span.Inlines.Add(new Run(text[at..]));
        span.Foreground = new SolidColorBrush(foreground);
        return span;
    }
}

using Microsoft.UI.Xaml;
using WinRT.Interop;

namespace Wordsmith.App;

/// <summary>
/// Non-activating floating status pill and 420px suggestion popover.
/// Applies `WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TOPMOST` on creation.
/// </summary>
public sealed partial class OverlayWindow : Window
{
    public event Action? AcceptRequested;
    public event Action? IgnoreRequested;
    public event Action? AddToDictionaryRequested;

    public OverlayWindow()
    {
        InitializeComponent();
        var hwnd = WindowNative.GetWindowHandle(this);
        Win32OverlayStyles.ApplyNonActivating(hwnd, clickThrough: false);
    }

    public void UpdateIssueCount(int count) => PillCount.Text = count.ToString();

    public void ShowSuggestion(string category, string ruleId, string message, string from, string to)
    {
        CategoryLabel.Text = category;
        RuleLabel.Text = ruleId;
        MessageLabel.Text = message;
        FromLabel.Text = from;
        ToLabel.Text = to;
        SuggestionCard.Visibility = Visibility.Visible;
    }

    public void HideSuggestion() => SuggestionCard.Visibility = Visibility.Collapsed;

    private void OnAcceptClicked(object sender, RoutedEventArgs e) => AcceptRequested?.Invoke();
    private void OnIgnoreClicked(object sender, RoutedEventArgs e) => IgnoreRequested?.Invoke();
    private void OnAddDictClicked(object sender, RoutedEventArgs e) => AddToDictionaryRequested?.Invoke();
}

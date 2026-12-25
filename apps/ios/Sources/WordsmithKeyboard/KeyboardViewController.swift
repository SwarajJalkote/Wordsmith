#if os(iOS)
import UIKit
import WordsmithiOSCore

/// Offline-only iOS/iPadOS keyboard suggestion bar (`RequestsOpenAccess = false` in Info.plist).
/// Strictly skips password fields (`isSecureTextEntry == true`).
final class KeyboardViewController: UIInputViewController {
    private let suggestionButton = UIButton(type: .system)
    private var activeIssue: MobileWritingIssue?

    override func viewDidLoad() {
        super.viewDidLoad()
        suggestionButton.translatesAutoresizingMaskIntoConstraints = false
        suggestionButton.titleLabel?.font = .preferredFont(forTextStyle: .footnote)
        suggestionButton.addTarget(self, action: #selector(applySuggestion), for: .touchUpInside)
        view.addSubview(suggestionButton)
        NSLayoutConstraint.activate([
            suggestionButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            suggestionButton.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        if MobilePrivacyGuard.shouldSkipField(isSecureTextEntry: textDocumentProxy.isSecureTextEntry ?? false) {
            activeIssue = nil
            suggestionButton.setTitle("Wordsmith paused (password field)", for: .normal)
            return
        }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        activeIssue = WordsmithMobileEngine.lint(text: before).first
        if let issue = activeIssue {
            suggestionButton.setTitle("\"\(issue.matched)\" → \"\(issue.replacement)\"", for: .normal)
        } else {
            suggestionButton.setTitle("● Local · Looks good", for: .normal)
        }
    }

    @objc private func applySuggestion() {
        guard let issue = activeIssue else { return }
        for _ in 0..<issue.matched.count {
            textDocumentProxy.deleteBackward()
        }
        textDocumentProxy.insertText(issue.replacement)
        activeIssue = nil
    }
}
#endif

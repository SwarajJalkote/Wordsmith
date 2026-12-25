#if os(iOS)
import SwiftUI
import WordsmithiOSCore

@main
struct WordsmithiOSApp: App {
    var body: some Scene {
        WindowGroup {
            WordsmithMobileRootView()
        }
    }
}

struct WordsmithMobileRootView: View {
    @State private var draft = "Hi Dana, I think we has a solid plan, and the beta window is very very tight."
    @State private var dictionary: Set<String> = ["Wordsmith", "SQLCipher", "Kubernetes"]
    @State private var newWord = ""

    private var issues: [MobileWritingIssue] {
        WordsmithMobileEngine.lint(text: draft, dictionary: dictionary)
    }

    var body: some View {
        TabView {
            NavigationStack {
                VStack(alignment: .leading, spacing: 12) {
                    TextEditor(text: $draft)
                        .frame(minHeight: 160)
                        .padding(8)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.25)))

                    HStack {
                        Text("\(issues.count) issue(s) · 0 bytes sent")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Fix All") {
                            draft = WordsmithMobileEngine.applyAllFixes(to: draft, issues: issues)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.31, green: 0.275, blue: 0.898))
                        .disabled(issues.isEmpty)
                    }

                    List(issues) { issue in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(issue.category) · \(issue.ruleID)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color(red: 0.31, green: 0.275, blue: 0.898))
                            Text(issue.message).font(.subheadline)
                            Text("\"\(issue.matched)\" → \"\(issue.replacement)\"")
                                .font(.caption.monospaced())
                                .foregroundStyle(Color(red: 0.016, green: 0.47, blue: 0.34))
                        }
                    }
                    .listStyle(.plain)
                }
                .padding()
                .navigationTitle("Wordsmith")
            }
            .tabItem { Label("Check", systemImage: "text.badge.checkmark") }

            NavigationStack {
                List {
                    ForEach([
                        "General Prose (en)", "Casual & Concise", "Technical Docs",
                        "AI Prompt Optimizer", "Academic Writing", "Legal & Contracts",
                        "Executive / Formal", "Spanish (es)", "Mandarin Chinese (zh)",
                        "Hindi (hi)", "French (fr)"
                    ], id: \.self) { pack in
                        Text(pack)
                    }
                }
                .navigationTitle("Rule Packs")
            }
            .tabItem { Label("Packs", systemImage: "square.stack.3d.up") }

            NavigationStack {
                VStack(spacing: 12) {
                    HStack {
                        TextField("Protect word or brand", text: $newWord)
                            .textFieldStyle(.roundedBorder)
                        Button("Add") {
                            let cleaned = newWord.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !cleaned.isEmpty else { return }
                            dictionary.insert(cleaned)
                            newWord = ""
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.horizontal)

                    List {
                        ForEach(dictionary.sorted(), id: \.self) { word in
                            Text(word).font(.body.monospaced())
                        }
                        .onDelete { offsets in
                            let sorted = dictionary.sorted()
                            for idx in offsets { dictionary.remove(sorted[idx]) }
                        }
                    }
                }
                .navigationTitle("Dictionary")
            }
            .tabItem { Label("Dictionary", systemImage: "book.closed") }

            NavigationStack {
                List {
                    Section("Privacy") {
                        Label("100% On-Device (0 bytes sent)", systemImage: "lock.shield.fill")
                            .foregroundStyle(Color(red: 0.016, green: 0.47, blue: 0.34))
                        Text("Keyboard extension keeps RequestsOpenAccess = false, so iOS blocks network access completely.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text("Password fields (isSecureTextEntry) are always skipped.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .navigationTitle("Privacy")
            }
            .tabItem { Label("Privacy", systemImage: "hand.raised") }
        }
    }
}
#endif

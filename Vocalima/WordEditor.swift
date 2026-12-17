import SwiftUI

struct WordEditor: View {
    @EnvironmentObject private var store: WordStore
    @Environment(\.dismiss) private var dismiss
    private let existing: Word?
    @State private var word: Word
    @State private var busy = false
    @State private var message: String?
    @State private var lookupTask: Task<Void, Never>?

    init(existing: Word? = nil) {
        self.existing = existing
        _word = State(initialValue: existing ?? Word(english: "", arabic: "", example: ""))
    }

    private var canSave: Bool {
        !busy && !word.english.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && !word.arabic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && !word.example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("English word") {
                    TextField("e.g. resilient", text: $word.english)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .disabled(busy || existing != nil)
                        .submitLabel(.search).onSubmit { lookup() }
                    Button(action: lookup) {
                        HStack {
                            if busy { ProgressView() }
                            Text(busy ? "Finding meaning and example…" : "Find meaning and example")
                        }
                    }
                    .disabled(busy || word.english.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .onChange(of: word.english) { _, _ in
                    word.arabic = ""; word.example = ""; word.partOfSpeech = ""
                    word.sourceURL = ""; word.licenseName = ""; word.licenseURL = ""
                    word.exampleIsGenerated = nil
                    message = nil
                }

                Section("Arabic meaning") {
                    TextField("المعنى بالعربية", text: $word.arabic, axis: .vertical)
                        .lineLimit(2...5).multilineTextAlignment(.trailing)
                        .environment(\.layoutDirection, .rightToLeft).disabled(busy)
                }

                Section("A simple example") {
                    TextField("An English sentence using the word", text: $word.example, axis: .vertical)
                        .lineLimit(2...5).disabled(busy)
                }

                if let message {
                    Section { Text(message).font(.callout).foregroundStyle(.secondary) }
                }

                Section {
                    Text("Review or edit the result before saving. Automatic lookup sends the word to Free Dictionary API and its definition to MyMemory for Arabic translation. Saved words stay on this device.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if word.exampleIsGenerated == true {
                        Text("Example generated on your iPhone with Apple Intelligence.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let url = URL(string: word.sourceURL), !word.sourceURL.isEmpty {
                        Link("Dictionary source", destination: url)
                    }
                    if let url = URL(string: word.licenseURL), !word.licenseName.isEmpty {
                        Link("Dictionary license: \(word.licenseName)", destination: url)
                    }
                    Link("Translation by MyMemory", destination: URL(string: "https://mymemory.translated.net/")!)
                }
            }
            .navigationTitle(existing == nil ? "Add a word" : "Edit word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { lookupTask?.cancel(); dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(!canSave)
                }
            }
            .onDisappear { lookupTask?.cancel() }
        }
        .tint(store.widgetSettings.appAccentColor)
    }

    private func lookup() {
        guard !busy else { return }
        let query = word.english.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        busy = true; message = nil
        lookupTask = Task { @MainActor in
            defer { busy = false }
            do {
                let result = try await LookupService.lookup(query)
                try Task.checkCancellation()
                // Keep identity when refreshing an existing entry.
                word.arabic = result.arabic
                word.example = result.example
                word.partOfSpeech = result.partOfSpeech
                word.sourceURL = result.sourceURL
                word.licenseName = result.licenseName
                word.licenseURL = result.licenseURL
                word.exampleIsGenerated = result.exampleIsGenerated
                var notices: [String] = []
                if result.example.isEmpty {
                    notices.append("No example was available. Try again, or add a sentence above before saving.")
                }
                if result.arabic.isEmpty {
                    notices.append("Arabic translation is temporarily unavailable. Try again or enter the meaning above.")
                }
                message = notices.isEmpty ? nil : notices.joined(separator: " ")
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                message = error.localizedDescription
            }
        }
    }

    private func save() {
        word.english = word.english.trimmingCharacters(in: .whitespacesAndNewlines)
        word.arabic = word.arabic.trimmingCharacters(in: .whitespacesAndNewlines)
        word.example = word.example.trimmingCharacters(in: .whitespacesAndNewlines)
        do { try store.save(word); dismiss() }
        catch { message = error.localizedDescription }
    }
}

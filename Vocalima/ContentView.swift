import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: WordStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var adding = false
    @State private var editing: Word?
    @State private var widgetHelp = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        if let word = store.collection.word(for: context.date) {
                            WordCard(word: word)
                                .padding(24)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(WordStyle.navy, in: RoundedRectangle(cornerRadius: 24))
                        } else {
                            VStack(alignment: .leading, spacing: 16) {
                                Image(systemName: "text.book.closed").font(.largeTitle)
                                    .foregroundStyle(WordStyle.mint)
                                Text("A little word.\nAn everyday habit.")
                                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                                Text("Add your first English word. Its Arabic meaning and an example will appear here and on your widget.")
                                    .foregroundStyle(.white.opacity(0.8))
                                Button("Add a word") { adding = true }
                                    .buttonStyle(.borderedProminent).tint(WordStyle.mint)
                                    .foregroundStyle(WordStyle.navy)
                            }
                            .padding(24).frame(maxWidth: .infinity, alignment: .leading)
                            .foregroundStyle(.white)
                            .background(WordStyle.navy, in: RoundedRectangle(cornerRadius: 24))
                        }
                    }
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }

                Section {
                    ForEach(store.collection.words) { word in
                        Button { editing = word } label: {
                            HStack(alignment: .center, spacing: 16) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(word.english).font(.headline).foregroundStyle(.primary)
                                    Text(word.arabic).font(.subheadline).foregroundStyle(.secondary)
                                        .lineLimit(1).environment(\.layoutDirection, .rightToLeft)
                                        .environment(\.locale, Locale(identifier: "ar"))
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "pencil").foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .onDelete { offsets in
                        let ids = Set(offsets.map { store.collection.words[$0].id })
                        store.delete(ids: ids)
                    }
                } header: {
                    Text("Your words · \(store.collection.words.count)")
                } footer: {
                    if !store.collection.words.isEmpty {
                        Text("A different saved word each day. Your list repeats after the last word.")
                    }
                }

                Section {
                    Button { widgetHelp = true } label: {
                        Label("Add to your Home Screen", systemImage: "square.grid.2x2")
                    }
                }
            }
            .navigationTitle("Vocalima")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }.accessibilityLabel("Add a word")
                }
            }
            .sheet(isPresented: $adding) { WordEditor() }
            .sheet(item: $editing) { word in WordEditor(existing: word) }
            .sheet(isPresented: $widgetHelp) {
                NavigationStack {
                    List {
                        Section("On your iPhone") {
                            Text("1. Touch and hold an empty area on your Home Screen.")
                            Text("2. Tap Edit, then Add Widget (or the + button on older iOS versions).")
                            Text("3. Search for Vocalima.")
                            Text("4. Choose the medium or large widget, then tap Add Widget.")
                        }
                        Section {
                            Text("The widget uses your saved words and works offline. Each day it is scheduled to show the next word; iOS controls the exact refresh time.")
                        }
                    }
                    .navigationTitle("Your daily widget")
                    .toolbar { Button("Done") { widgetHelp = false } }
                }
            }
            .alert("Couldn’t update your words", isPresented: Binding(
                get: { store.error != nil }, set: { if !$0 { store.error = nil } }
            )) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { store.reload() }
            }
        }
        .tint(Color(red: 0.12, green: 0.40, blue: 0.34))
    }
}

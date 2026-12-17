import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: WordStore
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("vocalima.darkAppearance") private var dark = false

    var body: some View {
        TabView {
            VocabularyHomeView().tabItem { Label("Home", systemImage: "sun.max") }
            VocabularyWordsView().tabItem { Label("My words", systemImage: "book") }
            WidgetSettingsView().tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(store.widgetSettings.appAccentColor)
        .preferredColorScheme(dark ? .dark : .light)
        .alert("Couldn’t update Vocalima", isPresented: Binding(
            get: { store.error != nil }, set: { if !$0 { store.error = nil } }
        )) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.reload() }
        }
    }
}

struct VocabularyHomeView: View {
    @EnvironmentObject private var store: WordStore
    @State private var adding = false
    @State private var editing: Word?

    private var nextWords: [Word] {
        let words = store.collection.words
        guard words.count > 1 else { return [] }
        let index = store.collection.dayOffset(for: .now) % words.count
        return (1...min(3, words.count - 1)).map { words[(index + $0) % words.count] }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("A LITTLE LEARNING, EVERY DAY").font(.caption2.weight(.semibold)).tracking(1.2).foregroundStyle(.secondary)
                        HStack {
                            Text("A word to keep.").font(.title.weight(.semibold))
                            Spacer()
                            Text(Date.now, format: .dateTime.month(.abbreviated).day()).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        if let word = store.collection.word(for: context.date) {
                            VStack(alignment: .leading, spacing: 16) {
                                Label("Today’s word", systemImage: "sun.max").font(.caption.weight(.semibold)).foregroundStyle(store.widgetSettings.appAccentColor)
                                Text(word.english).font(.system(size: 52, weight: .regular, design: .serif)).minimumScaleFactor(0.55).lineLimit(1).padding(.top, 8)
                                Text(word.partOfSpeech).font(.caption.italic()).foregroundStyle(.secondary)
                                Text(word.arabic).font(.title2).frame(maxWidth: .infinity, alignment: .trailing)
                                    .environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar"))
                                    .padding(.vertical, 12)
                                Divider()
                                Text("IN A SENTENCE").font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                                Text(word.example).font(.body).lineSpacing(6)
                            }
                            .padding(26).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
                        } else {
                            VStack(spacing: 20) {
                                Image(systemName: "book").font(.largeTitle).foregroundStyle(store.widgetSettings.appAccentColor)
                                Text("Your first word starts here.").font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                                Text("You have 0 saved words.\nAdd a word you’d like to remember.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                                Button("Add a word") { adding = true }
                                    .buttonStyle(.borderedProminent).tint(store.widgetSettings.backgroundColor)
                                    .foregroundStyle(store.widgetSettings.textColor)
                            }
                            .padding(28).frame(maxWidth: .infinity, minHeight: 340)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
                        }
                    }
                    if !store.collection.words.isEmpty {
                        Label("One word today. A new one tomorrow.", systemImage: "clock").font(.caption).foregroundStyle(.secondary)
                    }
                    if !nextWords.isEmpty {
                        Text("Your next words").font(.headline)
                        ForEach(nextWords) { word in
                            Button { editing = word } label: {
                                HStack {
                                    Text(word.english).font(.system(.title3, design: .serif)).foregroundStyle(.primary)
                                    Spacer(minLength: 12)
                                    Text(word.arabic).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                        .environment(\.layoutDirection, .rightToLeft)
                                }
                                .padding(18).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    }
                }
                .padding(22)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Vocalima").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { VocalimaBrandTitle() }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 16) {
                        AppearanceButton()
                        Button { adding = true } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                            .accessibilityLabel("Add a word")
                    }
                }
            }
            .sheet(isPresented: $adding) { WordEditor() }
            .sheet(item: $editing) { WordEditor(existing: $0) }
        }
    }
}

struct VocabularyWordsView: View {
    @EnvironmentObject private var store: WordStore
    @State private var query = ""
    @State private var adding = false
    @State private var editing: Word?
    private var visibleWords: [Word] {
        store.collection.words.filter { query.isEmpty || $0.english.localizedCaseInsensitiveContains(query) || $0.arabic.contains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("\(store.collection.words.count) saved words") {
                    if visibleWords.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(query.isEmpty ? "Room for your first word." : "No matching words.").font(.headline)
                            if query.isEmpty { Button("Add a word") { adding = true } }
                        }.padding(.vertical, 16)
                    }
                    ForEach(visibleWords) { word in
                        Button { editing = word } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(word.english).font(.system(.title2, design: .serif)).foregroundStyle(.primary)
                                Text(word.arabic).foregroundStyle(.secondary).environment(\.layoutDirection, .rightToLeft)
                                Text(word.example).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                            }.padding(.vertical, 8)
                        }
                    }
                    .onDelete { offsets in
                        let words = visibleWords
                        store.delete(ids: Set(offsets.map { words[$0].id }))
                    }
                }
            }
            .searchable(text: $query, prompt: "Find a word")
            .navigationTitle("My words")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: { Image(systemName: "plus.circle.fill") }.accessibilityLabel("Add a word")
                }
            }
            .sheet(isPresented: $adding) { WordEditor() }
            .sheet(item: $editing) { WordEditor(existing: $0) }
        }
    }
}

struct AppearanceButton: View {
    @AppStorage("vocalima.darkAppearance") private var dark = false
    var body: some View {
        Button { dark.toggle() } label: { Image(systemName: dark ? "sun.max" : "moon") }
            .accessibilityLabel(dark ? "Switch to light appearance" : "Switch to dark appearance")
    }
}

struct WidgetSettingsView: View {
    @EnvironmentObject private var store: WordStore
    private let colours: [(String, String)] = [
        ("Purple", "#6250c9"), ("Blue", "#2657aa"), ("Teal", "#167367"),
        ("Rose", "#a43f69"), ("Charcoal", "#303344"), ("Cream", "#f3e9ce")
    ]
    private var size: Binding<WidgetSettings.Size> {
        Binding(get: { store.widgetSettings.preferredSize }, set: { value in
            var settings = store.widgetSettings
            settings.preferredSize = value
            store.updateWidgetSettings(settings)
        })
    }
    private var background: Binding<Color> {
        Binding(get: { store.widgetSettings.backgroundColor }, set: { value in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
            guard UIColor(value).getRed(&r, green: &g, blue: &b, alpha: &alpha) else { return }
            var settings = store.widgetSettings
            settings.backgroundHex = String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
            store.updateWidgetSettings(settings)
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Widget size", selection: size) {
                        ForEach(WidgetSettings.Size.allCases, id: \.self) { value in
                            Text(value.title).tag(value)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: { Text("Widget size") } footer: {
                    Text("Choose the same size when adding or resizing Vocalima on your Home Screen. iOS controls the size of installed widgets.")
                }
                Section {
                    HStack(spacing: 12) {
                        ForEach(colours, id: \.0) { name, hex in
                            Button {
                                var settings = store.widgetSettings
                                settings.backgroundHex = hex
                                store.updateWidgetSettings(settings)
                            } label: {
                                ZStack {
                                    Circle().fill(WidgetSettings(backgroundHex: hex).backgroundColor)
                                    if store.widgetSettings.backgroundHex.lowercased() == hex {
                                        Image(systemName: "checkmark").foregroundStyle(WidgetSettings(backgroundHex: hex).textColor)
                                    }
                                }
                                .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(name)
                            .accessibilityAddTraits(store.widgetSettings.backgroundHex.lowercased() == hex ? .isSelected : [])
                        }
                    }
                    ColorPicker("Custom style colour", selection: background, supportsOpacity: false)
                } header: { Text("Style colour") } footer: {
                    Text("Applies to the app’s accents and widget background. The pomegranate logo always keeps its original colours.")
                }
                Section {
                    Text("To add the widget, touch and hold your iPhone Home Screen, choose Edit → Add Widget, search for Vocalima, and choose Medium or Large.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Widget preview") {
                    WidgetContent(word: store.collection.word(for: .now), settings: store.widgetSettings,
                                  compact: store.widgetSettings.preferredSize == .medium)
                        .padding(20)
                        .frame(maxWidth: .infinity, minHeight: store.widgetSettings.preferredSize == .medium ? 165 : 320, alignment: .topLeading)
                        .background(store.widgetSettings.backgroundColor, in: RoundedRectangle(cornerRadius: 22))
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .principal) { VocalimaBrandTitle() } }
        }
    }
}

struct VocalimaBrandTitle: View {
    var body: some View {
        HStack(spacing: 9) {
            Image("BrandIcon")
                .renderingMode(.original)
                .resizable().scaledToFit()
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            Text("Vocalima").font(.headline).foregroundStyle(.primary)
        }
    }
}

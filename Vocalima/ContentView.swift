import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: WordStore
    var body: some View {
        TabView {
            VocabularyHomeView().tabItem { Label("Home", systemImage: "sun.max") }
            WidgetSettingsView().tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(store.widgetSettings.appAccentColor)
    }
}

struct VocabularyHomeView: View {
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
                            WordCard(word: word, ink: store.widgetSettings.textColor,
                                     accent: store.widgetSettings.textColor.opacity(0.8))
                                .padding(24)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(store.widgetSettings.backgroundColor, in: RoundedRectangle(cornerRadius: 24))
                        } else {
                            VStack(alignment: .leading, spacing: 16) {
                                Image(systemName: "text.book.closed").font(.largeTitle)
                                    .foregroundStyle(store.widgetSettings.textColor.opacity(0.8))
                                Text("A little word.\nAn everyday habit.")
                                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                                Text("Add your first English word. Its Arabic meaning and an example will appear here and on your widget.")
                                    .foregroundStyle(store.widgetSettings.textColor.opacity(0.8))
                                Button("Add a word") { adding = true }
                                    .buttonStyle(.borderedProminent).tint(store.widgetSettings.textColor)
                                    .foregroundStyle(store.widgetSettings.backgroundColor)
                            }
                            .padding(24).frame(maxWidth: .infinity, alignment: .leading)
                            .foregroundStyle(store.widgetSettings.textColor)
                            .background(store.widgetSettings.backgroundColor, in: RoundedRectangle(cornerRadius: 24))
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { VocalimaBrandTitle() }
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
        .tint(store.widgetSettings.appAccentColor)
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
            .alert("Couldn’t save settings", isPresented: Binding(
                get: { store.error != nil }, set: { if !$0 { store.error = nil } }
            )) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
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

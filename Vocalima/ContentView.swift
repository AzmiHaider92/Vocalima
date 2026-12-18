import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var pronunciation: PronunciationPlayer
    @EnvironmentObject private var store: WordStore
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("vocalima.darkAppearance") private var dark = false

    var body: some View {
        TabView {
            VocabularyHomeView().tabItem { Label("Home", systemImage: "sun.max") }
            VocabularyWordsView().tabItem { Label("My words", systemImage: "book") }
            VocabularyQuizView().tabItem { Label("Quiz", systemImage: "questionmark.circle") }
            WidgetSettingsView().tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(store.widgetSettings.appAccentColor)
        .preferredColorScheme(dark ? .dark : .light)
        .alert("Couldn’t update Vocalima", isPresented: Binding(
            get: { store.error != nil }, set: { if !$0 { store.error = nil } }
        )) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.reload() }
            if phase == .background {
                pronunciation.stop()
                store.refreshWidgetBeforeLeaving()
            }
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
                            TimelineView(.periodic(from: .now, by: 60)) { context in
                                StreakHeading(count: store.learning.currentStreak(at: context.date))
                            }
                            Spacer()
                            Text(Date.now, format: .dateTime.month(.abbreviated).day()).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        if let word = store.collection.word(for: context.date) {
                            VStack(alignment: .leading, spacing: 16) {
                                Label("Today’s word", systemImage: "sun.max").font(.caption.weight(.semibold)).foregroundStyle(store.widgetSettings.appAccentColor)
                                HStack(alignment: .center, spacing: 12) {
                                    Text(word.english).font(.system(size: 52, weight: .regular, design: .serif))
                                        .minimumScaleFactor(0.55).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                    PronunciationButton(word: word.english)
                                }.padding(.top, 8)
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
                        HStack(spacing: 12) {
                            Button { editing = word } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(word.english).font(.system(.title2, design: .serif)).foregroundStyle(.primary)
                                    Text(word.arabic).foregroundStyle(.secondary).environment(\.layoutDirection, .rightToLeft)
                                    Text(word.example).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            PronunciationButton(word: word.english)
                        }.padding(.vertical, 8)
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
                Section("Quiz") {
                    Stepper("Words per quiz: \(store.learning.quizCount)", value: Binding(
                        get: { store.learning.quizCount }, set: { store.setQuizCount($0) }
                    ), in: 1...50)
                    Text("The maximum for your next quiz. Only due or new words appear, with no repeats. Fewer due words means a shorter quiz. You can choose extra practice when caught up.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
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


struct VocabularyQuizView: View {
    @EnvironmentObject private var pronunciation: PronunciationPlayer
    @EnvironmentObject private var store: WordStore
    @State private var adding = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let session = store.learning.session, session.isComplete {
                        QuizResultsView(session: session) { store.startQuiz(allowEarlyPractice: store.learning.dueCount(words: store.collection.words) == 0) }.id(session.id)
                    } else if let session = store.learning.session,
                              let word = store.collection.words.first(where: { $0.id == session.wordID }) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("YOUR DAILY PRACTICE").font(.caption2.weight(.semibold)).tracking(1)
                                Spacer()
                                Text("\(session.results.count + 1) of \(session.wordIDs.count)").font(.subheadline.monospacedDigit())
                            }.foregroundStyle(.secondary)
                            ProgressView(value: Double(session.results.count), total: Double(session.wordIDs.count))
                            Text("What does it mean?").font(.title.weight(.semibold))
                        }
                        QuizQuestionCard(word: word, session: session)
                    } else {
                        quizStart
                    }
                }.padding(22)
            }
            .id(store.learning.session?.wordID)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Quiz").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { VocalimaBrandTitle() } }
            .sheet(isPresented: $adding) { WordEditor() }
            .onChange(of: store.learning.session?.wordID) { _, _ in pronunciation.stop() }
        }
    }

    private var quizStart: some View {
        VStack(spacing: 22) {
            Image(systemName: "rectangle.stack.fill").font(.system(size: 44)).foregroundStyle(store.widgetSettings.appAccentColor)
            Text(store.collection.words.isEmpty ? "Your quiz starts with a word." : "A little practice. A lasting word.")
                .font(.title.weight(.semibold)).multilineTextAlignment(.center)
            if store.collection.words.isEmpty {
                Text("Add a word to your list, then come back to practise.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Add a word") { adding = true }.buttonStyle(.borderedProminent).foregroundStyle(store.widgetSettings.textColor)
            } else {
                Text("\(min(store.learning.quizCount, store.learning.dueCount(words: store.collection.words))) words ready · \(store.learning.dueCount(words: store.collection.words)) due or new")
                    .foregroundStyle(.secondary)
                Text("Reveal the answer, then tell us how well you remembered it. We’ll plan when to show it again.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(store.learning.dueCount(words: store.collection.words) == 0 ? "Practice again" : "Start quiz") { store.startQuiz(allowEarlyPractice: store.learning.dueCount(words: store.collection.words) == 0) }.buttonStyle(.borderedProminent).controlSize(.large).foregroundStyle(store.widgetSettings.textColor)
                Text(store.learning.dueCount(words: store.collection.words) == 0 ? "You’re all caught up. Extra practice is optional." : "Change quiz length in Settings.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .tint(store.widgetSettings.backgroundColor)
        .padding(28).frame(maxWidth: .infinity, minHeight: 380)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26))
    }
}

struct QuizQuestionCard: View {
    @EnvironmentObject private var store: WordStore
    let word: Word
    let session: QuizSession

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Label("Your word", systemImage: "questionmark.circle").font(.caption.weight(.semibold))
                .foregroundStyle(store.widgetSettings.appAccentColor)
            HStack(alignment: .top, spacing: 12) {
                Text(word.english).font(.system(size: 48, design: .serif))
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                PronunciationButton(word: word.english)
            }
            if !word.partOfSpeech.isEmpty { Text(word.partOfSpeech).font(.caption.italic()).foregroundStyle(.secondary) }
            Divider()
            if session.hintShown {
                Text("IN A SENTENCE").font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                Text(word.example.isEmpty ? "No sentence saved for this word." : word.example).lineSpacing(6)
            } else {
                Button("Show hint", systemImage: "lightbulb") { store.showQuizHint() }
                    .buttonStyle(.bordered).controlSize(.large)
            }
            if session.answerShown {
                Text("ARABIC MEANING").font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                Text(word.arabic).font(.title2).frame(maxWidth: .infinity, alignment: .trailing)
                    .environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar"))
                Divider()
                Text("How well did you remember?").font(.headline)
                HStack(spacing: 8) {
                    ForEach(ReviewRating.allCases, id: \.self) { rating in
                        Button { store.rateQuiz(rating, word: word) } label: {
                            VStack(spacing: 6) {
                                Text(rating.title).font(.subheadline.weight(.semibold))
                                Text(WordReview.scheduled(after: store.learning.reviews[word.id.uuidString], rating: rating, at: .now).intervalLabel)
                                    .font(.caption)
                            }.frame(maxWidth: .infinity).padding(.vertical, 13)
                                .foregroundStyle(store.widgetSettings.appAccentColor)
                                .background(store.widgetSettings.appAccentColor.opacity(rating == .easy ? 0.18 : 0.08), in: RoundedRectangle(cornerRadius: 14))
                        }.buttonStyle(.plain)
                    }
                }
                Text("Hard and Easy count as remembered. Forgot comes back sooner.").font(.caption).foregroundStyle(.secondary)
            } else {
                Button("Show answer") { store.showQuizAnswer() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .tint(store.widgetSettings.backgroundColor).foregroundStyle(store.widgetSettings.textColor)
            }
        }
        .padding(24).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26))
    }
}

struct QuizResultsView: View {
    @EnvironmentObject private var store: WordStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    let session: QuizSession
    let restart: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle().fill(store.widgetSettings.appAccentColor.opacity(0.12)).frame(width: 110, height: 110)
                Image(systemName: "party.popper.fill").font(.system(size: 48)).foregroundStyle(store.widgetSettings.appAccentColor)
            }.scaleEffect(appeared || reduceMotion ? 1 : 0.5)
            VStack(spacing: 10) {
                Text("Quiz complete!").font(.largeTitle.weight(.bold))
                Text(session.score == 100 ? "You remembered every word. Beautiful work!" : "Every review is a step forward. Well done!")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            VStack(spacing: 6) {
                Text("\(session.score)%").font(.system(size: 70, weight: .bold, design: .rounded)).foregroundStyle(store.widgetSettings.appAccentColor)
                Text("\(session.remembered) of \(session.results.count) remembered").font(.headline)
                Text("Based on your own ratings").font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                ForEach(ReviewRating.allCases, id: \.self) { rating in
                    VStack(spacing: 8) {
                        Text("\(session.count(rating))").font(.title2.bold())
                        Text(rating.title).font(.subheadline)
                    }.frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(store.widgetSettings.appAccentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                }
            }
            Text("Your review schedule is saved. Difficult words return sooner; familiar ones get more space.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button(store.learning.dueCount(words: store.collection.words) == 0 ? "Practice again" : "Another quiz", action: restart).buttonStyle(.borderedProminent).controlSize(.large)
                .tint(store.widgetSettings.backgroundColor).foregroundStyle(store.widgetSettings.textColor)
        }
        .padding(24).frame(maxWidth: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 28))
        .overlay(alignment: .top) { if !reduceMotion { QuizConfetti().frame(height: 400).allowsHitTesting(false).accessibilityHidden(true) } }
        .sensoryFeedback(.success, trigger: appeared)
        .onAppear {
            if reduceMotion { appeared = true }
            else { withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { appeared = true } }
        }
    }
}

struct QuizConfetti: View {
    @EnvironmentObject private var store: WordStore
    @State private var burst = false
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(0..<36, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(index % 3 == 0 ? Color.orange : store.widgetSettings.appAccentColor.opacity(index % 2 == 0 ? 0.8 : 0.4))
                        .frame(width: index % 2 == 0 ? 7 : 5, height: 11)
                        .rotationEffect(.degrees(burst ? Double(index * 37) : 0))
                        .position(x: geometry.size.width * CGFloat((index * 17) % 37) / 37,
                                  y: burst ? CGFloat(180 + (index * 23) % 220) : -20)
                        .opacity(burst ? 0 : 1)
                        .animation(.easeOut(duration: 1.8).delay(Double(index % 5) * 0.04), value: burst)
                }
            }.onAppear { burst = true }
        }
    }
}


struct PronunciationButton: View {
    @EnvironmentObject private var pronunciation: PronunciationPlayer
    @EnvironmentObject private var store: WordStore
    let word: String

    var body: some View {
        Button {
            do { try pronunciation.speak(word) }
            catch { store.error = error.localizedDescription }
        } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(.body).foregroundStyle(store.widgetSettings.appAccentColor)
                .frame(width: 44, height: 44)
                .background(store.widgetSettings.appAccentColor.opacity(0.1), in: Circle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Pronounce \(word)")
        .accessibilityHint("Hear the word spoken in English")
    }
}


struct StreakHeading: View {
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: count > 0 ? "flame.fill" : "flame")
                .foregroundStyle(count > 0 ? Color.orange : Color.secondary)
                .accessibilityHidden(true)
            Text("Streak: \(count) \(count == 1 ? "day" : "days")")
                .foregroundStyle(.primary)
        }
        .font(.title.weight(.semibold))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Complete a quiz each day to keep your streak")
    }
}

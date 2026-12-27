import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.interfaceLanguage) private var language
    @EnvironmentObject private var pronunciation: PronunciationPlayer
    @EnvironmentObject private var store: WordStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("vocalima.darkAppearance") private var dark = false
    @State private var selectedTab = 0

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selectedTab) {
            VocabularyHomeView().tag(0).toolbar(.hidden, for: .tabBar)
            VocabularyWordsView().tag(1).toolbar(.hidden, for: .tabBar)
            VocabularyQuizView().tag(2).toolbar(.hidden, for: .tabBar)
            LearningProgressView().tag(3).toolbar(.hidden, for: .tabBar)
            WidgetSettingsView().tag(4).toolbar(.hidden, for: .tabBar)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 0) {
                tabButton("Home", icon: "sun.max", index: 0)
                tabButton("My words", icon: "book", index: 1)
                tabButton("Quiz", icon: "questionmark.circle", index: 2)
                tabButton("Progress", icon: "tree", index: 3)
                tabButton("Settings", icon: "gearshape", index: 4)
            }.padding(.vertical, 8).background(.bar)
        }
        .overlay {
            if let finished = store.finishedQuiz, !reduceMotion { PomegranateRain().id(finished) }
        }
        .task(id: store.finishedQuiz) {
            guard store.finishedQuiz != nil else { return }
            do { try await Task.sleep(for: .seconds(PomegranateRain.seconds)) } catch { return }
            store.finishedQuiz = nil
        }
        .tint(store.widgetSettings.appAccentColor)
        .preferredColorScheme(dark ? .dark : .light)
        .alert(language.text("Couldn’t update Vocalima"), isPresented: Binding(
            get: { store.error != nil }, set: { if !$0 { store.error = nil } }
        )) { Button(language.text("OK")) { store.error = nil } } message: { Text(language.errorText(store.error ?? "")) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.reload() }
            if phase == .background {
                pronunciation.stop()
                store.refreshWidgetBeforeLeaving()
            }
        }
    }
    private func tabButton(_ title: String, icon: String, index: Int) -> some View {
        Button { selectedTab = index } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 19))
                BilingualText(title, alignment: .center).font(.system(size: 10, weight: .medium))
            }.frame(maxWidth: .infinity).frame(minHeight: 52).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .foregroundStyle(selectedTab == index ? store.widgetSettings.appAccentColor : .secondary)
            .accessibilityAddTraits(selectedTab == index ? .isSelected : [])
    }

}

struct VocabularyHomeView: View {
    @Environment(\.interfaceLanguage) private var language
    @EnvironmentObject private var store: WordStore
    @State private var adding = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        StreakWeekCard(streak: store.learning.streak ?? StudyStreak(), now: context.date)
                    }
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        if let word = store.collection.word(for: context.date) {
                            VStack(alignment: .leading, spacing: 16) {
                                Label { BilingualText("Today’s word") } icon: { Image(systemName: "sun.max") }.font(.caption.weight(.semibold)).foregroundStyle(store.widgetSettings.appAccentColor)
                                HStack(alignment: .center, spacing: 12) {
                                    Text(word.english).environment(\.layoutDirection, .leftToRight).font(.system(size: 52, weight: .regular, design: .serif))
                                        .minimumScaleFactor(0.55).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .leftToRight)
                                    PronunciationButton(word: word.english)
                                }.padding(.top, 8).environment(\.layoutDirection, .leftToRight)
                                BilingualText(word.partOfSpeech).font(.caption.italic()).foregroundStyle(.secondary)
                                Text(word.arabic).font(.title2).environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, alignment: .trailing).environment(\.layoutDirection, .leftToRight)
                                    .environment(\.locale, Locale(identifier: "ar"))
                                    .padding(.vertical, 12)
                                Divider()
                                BilingualText("IN A SENTENCE").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                                Text(word.example).font(.body).lineSpacing(6).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .leftToRight)
                            }
                            .padding(26).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
                        } else {
                            VStack(spacing: 20) {
                                Image(systemName: "book").font(.largeTitle).foregroundStyle(store.widgetSettings.appAccentColor)
                                BilingualText("Your first word starts here.").font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                                BilingualText("You have 0 saved words.\nAdd a word you’d like to remember.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                                BilingualButton("Add a word") { adding = true }
                                    .buttonStyle(.borderedProminent).tint(store.widgetSettings.backgroundColor)
                                    .foregroundStyle(store.widgetSettings.textColor)
                            }
                            .padding(28).frame(maxWidth: .infinity, minHeight: 340)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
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
                            .accessibilityLabel(language.text("Add a word"))
                    }
                }
            }
            .sheet(isPresented: $adding) { WordEditor() }
        }
    }
}

struct VocabularyWordsView: View {
    @Environment(\.interfaceLanguage) private var language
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
                BilingualSection("\(store.collection.words.count) saved words") {
                    if visibleWords.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            BilingualText(query.isEmpty ? "Room for your first word." : "No matching words.").font(.headline)
                            if query.isEmpty { BilingualButton("Add a word") { adding = true } }
                        }.padding(.vertical, 16)
                    }
                    ForEach(visibleWords) { word in
                        HStack(spacing: 12) {
                            Button { editing = word } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(word.english).environment(\.layoutDirection, .leftToRight).font(.system(.title2, design: .serif)).foregroundStyle(.primary)
                                    Text(word.arabic).foregroundStyle(.secondary).environment(\.layoutDirection, .rightToLeft)
                                    Text(word.example).font(.footnote).foregroundStyle(.secondary).lineLimit(2).environment(\.layoutDirection, .leftToRight)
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
            .id(language)
            .searchable(text: $query, prompt: Text(language.text("Find a word")))
            .navigationTitle(language.text("My words")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: { Image(systemName: "plus.circle.fill") }.accessibilityLabel(language.text("Add a word"))
                }
            }
            .sheet(isPresented: $adding) { WordEditor() }
            .sheet(item: $editing) { WordEditor(existing: $0) }
        }
    }
}

struct AppearanceButton: View {
    @Environment(\.interfaceLanguage) private var language
    @AppStorage("vocalima.darkAppearance") private var dark = false
    var body: some View {
        Button { dark.toggle() } label: { Image(systemName: dark ? "sun.max" : "moon") }
            .accessibilityLabel(language.text(dark ? "Switch to light appearance" : "Switch to dark appearance"))
    }
}

struct WidgetSettingsView: View {
    @Environment(\.interfaceLanguage) private var language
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
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    SettingsCard("Language") { LanguageSelector() }
                    SettingsCard("Quiz") {
                        Stepper(value: Binding(
                            get: { store.learning.quizCount }, set: { store.setQuizCount($0) }
                        ), in: 1...50) { BilingualText("Words per quiz: \(store.learning.quizCount)") }
                        Divider()
                        BilingualText("The maximum for your next quiz. Only due or new words appear, with no repeats. Fewer due words means a shorter quiz. You can choose extra practice when caught up.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    SettingsCard("Widget size") {
                        Picker(language.text("Widget size"), selection: size) {
                            ForEach(WidgetSettings.Size.allCases, id: \.self) { value in
                                Text(language.text(value.title)).tag(value)
                            }
                        }.pickerStyle(.segmented)
                        BilingualText("Choose the same size when adding or resizing Vocalima on your Home Screen. iOS controls the size of installed widgets.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    SettingsCard("Style colour") {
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
                                    }.frame(width: 34, height: 34)
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(language.text(name))
                                    .accessibilityAddTraits(store.widgetSettings.backgroundHex.lowercased() == hex ? .isSelected : [])
                            }
                        }
                        ColorPicker(selection: background, supportsOpacity: false) { BilingualText("Custom style colour") }
                        BilingualText("Applies to the app’s accents and widget background. The pomegranate logo always keeps its original colours.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    BilingualText("To add the widget, touch and hold your iPhone Home Screen, choose Edit → Add Widget, search for Vocalima, and choose Medium or Large.")
                        .font(.footnote).foregroundStyle(.secondary)
                    SettingsCard("Widget preview") {
                        WidgetContent(word: store.collection.word(for: .now), settings: store.widgetSettings,
                                      compact: store.widgetSettings.preferredSize == .medium)
                            .padding(20)
                            .frame(maxWidth: .infinity, minHeight: store.widgetSettings.preferredSize == .medium ? 165 : 320, alignment: .topLeading)
                            .background(store.widgetSettings.backgroundColor, in: RoundedRectangle(cornerRadius: 22))
                    }
                }.padding(22)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(language.text("Settings")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { VocalimaBrandTitle() } }
        }
    }
}

struct SettingsCard<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BilingualText(title).font(.headline)
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
        }.frame(maxWidth: .infinity, alignment: .leading)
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
            BilingualText("Vocalima").font(.headline).foregroundStyle(.primary)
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
                            if session.wordIDs.count > 1 {
                                ProgressView(value: Double(session.results.count), total: Double(session.wordIDs.count))
                                    .accessibilityLabel(store.widgetSettings.language.text("Quiz progress"))
                            }
                            BilingualText("What does it mean?").font(.title.weight(.semibold))
                        }
                        QuizQuestionCard(word: word, session: session)
                    } else {
                        quizStart
                    }
                }.padding(22)
            }
            .id(store.learning.session?.wordID)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(store.widgetSettings.language.text("Quiz")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { VocalimaBrandTitle() } }
            .sheet(isPresented: $adding) { WordEditor() }
            .onChange(of: store.learning.session?.wordID) { _, _ in pronunciation.stop() }
        }
    }

    private var quizStart: some View {
        VStack(spacing: 22) {
            Image(systemName: "rectangle.stack.fill").font(.system(size: 44)).foregroundStyle(store.widgetSettings.appAccentColor)
            BilingualText(store.collection.words.isEmpty ? "Your quiz starts with a word." : "A little practice. A lasting word.")
                .font(.title.weight(.semibold)).multilineTextAlignment(.center)
            if store.collection.words.isEmpty {
                BilingualText("Add a word to your list, then come back to practise.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                BilingualButton("Add a word") { adding = true }.buttonStyle(.borderedProminent).foregroundStyle(store.widgetSettings.textColor)
            } else {
                BilingualText("\(min(store.learning.quizCount, store.learning.dueCount(words: store.collection.words))) words ready · \(store.learning.dueCount(words: store.collection.words)) due or new")
                    .foregroundStyle(.secondary)
                BilingualText("Choose the Arabic meaning. We’ll plan when to show each word again.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                BilingualButton(store.learning.dueCount(words: store.collection.words) == 0 ? "Practice again" : "Start quiz") { store.startQuiz(allowEarlyPractice: store.learning.dueCount(words: store.collection.words) == 0) }.buttonStyle(.borderedProminent).controlSize(.large).foregroundStyle(store.widgetSettings.textColor)
                BilingualText(store.learning.dueCount(words: store.collection.words) == 0 ? "You’re all caught up. Extra practice is optional." : "Change quiz length in Settings.").font(.footnote).foregroundStyle(.secondary)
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

    private func state(of choice: String) -> QuizChoiceButton.Mark {
        guard let chosen = session.chosen else { return .open }
        if choice == word.arabic { return .correct }
        return choice == chosen ? .wrong : .other
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Label { BilingualText("Your word") } icon: { Image(systemName: "questionmark.circle") }.font(.caption.weight(.semibold))
                .foregroundStyle(store.widgetSettings.appAccentColor)
            HStack(alignment: .top, spacing: 12) {
                Text(word.english).environment(\.layoutDirection, .leftToRight).font(.system(size: 48, design: .serif))
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                PronunciationButton(word: word.english)
            }.environment(\.layoutDirection, .leftToRight)
            if !word.partOfSpeech.isEmpty { BilingualText(word.partOfSpeech).font(.caption.italic()).foregroundStyle(.secondary) }
            VStack(spacing: 10) {
                ForEach(session.choices ?? [], id: \.self) { choice in
                    QuizChoiceButton(text: choice, state: state(of: choice)) { store.chooseQuizAnswer(choice, word: word) }
                }
            }
            if let rating = session.rating(for: word) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        BilingualText(rating.remembered ? "Correct!" : "Not quite.").font(.headline)
                            .foregroundStyle(rating.remembered ? Color.green : Color.red)
                        BilingualText("Next review · \(WordReview.scheduled(after: store.learning.reviews[word.id.uuidString], rating: rating, at: .now).intervalLabel)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    BilingualButton(session.results.count + 1 == session.wordIDs.count ? "See results" : "Next word") { store.finishQuizQuestion(word: word) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .tint(store.widgetSettings.backgroundColor).foregroundStyle(store.widgetSettings.textColor)
                }
            } else if !session.hintShown && !word.example.isEmpty {
                BilingualButton("Show hint", systemImage: "lightbulb") { store.showQuizHint() }
                    .buttonStyle(.bordered).controlSize(.large)
            }
            if (session.hintShown || session.chosen != nil) && !word.example.isEmpty {
                Divider()
                BilingualText("IN A SENTENCE").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                BilingualText(word.example).lineSpacing(6).environment(\.interfaceLanguage, .english)
            }
        }
        .padding(24).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26))
        .sensoryFeedback(trigger: session.chosen) { _, chosen in chosen.map { $0 == word.arabic ? .success : .error } }
    }
}

struct QuizChoiceButton: View {
    enum Mark { case open, correct, wrong, other }
    @Environment(\.interfaceLanguage) private var language
    @EnvironmentObject private var store: WordStore
    let text: String
    let state: Mark
    let action: () -> Void

    private var colour: Color {
        switch state {
        case .correct: return .green
        case .wrong: return .red
        case .open, .other: return store.widgetSettings.appAccentColor
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(text).font(.title3).multilineTextAlignment(.leading)
                    .environment(\.locale, Locale(identifier: "ar"))
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                if state == .correct { Image(systemName: "checkmark.circle.fill").foregroundStyle(colour) }
                if state == .wrong { Image(systemName: "xmark.circle.fill").foregroundStyle(colour) }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(Color.primary)
            .background(colour.opacity(state == .correct || state == .wrong ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 14))
            .overlay { if state == .correct || state == .wrong { RoundedRectangle(cornerRadius: 14).stroke(colour, lineWidth: 1.5) } }
            .contentShape(RoundedRectangle(cornerRadius: 14))
            .opacity(state == .other ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(state == .open)
        .accessibilityValue(state == .correct ? language.text("Correct answer") : state == .wrong ? language.text("Your answer") : "")
    }
}

struct QuizResultsView: View {
    @EnvironmentObject private var store: WordStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    let session: QuizSession
    let restart: () -> Void

    var body: some View {
        // Kept short so the restart button is visible without scrolling.
        VStack(spacing: 20) {
            ZStack {
                Circle().stroke(store.widgetSettings.appAccentColor.opacity(0.12), lineWidth: 12)
                Circle().trim(from: 0, to: appeared || reduceMotion ? CGFloat(session.score) / 100 : 0)
                    .stroke(store.widgetSettings.appAccentColor, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(session.score)%").font(.system(size: 38, weight: .bold, design: .rounded)).foregroundStyle(store.widgetSettings.appAccentColor)
            }.frame(width: 128, height: 128)
            VStack(spacing: 6) {
                BilingualText("Quiz complete!").font(.title.weight(.bold))
                BilingualText("\(session.remembered) of \(session.results.count) correct").font(.headline).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                ForEach([ReviewRating.easy, .hard, .forgot], id: \.self) { rating in
                    VStack(spacing: 4) {
                        BilingualText("\(session.count(rating))").font(.title3.bold())
                        BilingualText(rating.title).font(.footnote)
                    }.frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(store.widgetSettings.appAccentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            BilingualButton(store.learning.dueCount(words: store.collection.words) == 0 ? "Practice again" : "Another quiz", action: restart).buttonStyle(.borderedProminent).controlSize(.large)
                .tint(store.widgetSettings.backgroundColor).foregroundStyle(store.widgetSettings.textColor)
        }
        .padding(24).frame(maxWidth: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 28))
        .sensoryFeedback(.success, trigger: appeared)
        .onAppear {
            if reduceMotion { appeared = true }
            else { withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { appeared = true } }
        }
    }
}

// Falls over the whole app, including the navigation and tab bars.
struct PomegranateRain: View {
    static let seconds = 3.6
    @State private var falling = false
    @State private var pulse = 0

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(0..<72, id: \.self) { index in
                    // Fixed steps spread the drops evenly without looking lined up.
                    let size = CGFloat(30 + (index * 13) % 34)
                    let spin = Double((index * 47) % 240 - 120)
                    Image("Pomegranate").renderingMode(.original).resizable().scaledToFit()
                        .frame(width: size, height: size)
                        .rotationEffect(.degrees(falling ? spin : -spin / 3))
                        .position(x: geometry.size.width * (CGFloat((index * 11) % 72) + 0.5) / 72,
                                  y: falling ? geometry.size.height + size : -size)
                        .animation(.easeIn(duration: 1.3 + Double((index * 7) % 10) * 0.07).delay(Double(index) * 0.023), value: falling)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .sensoryFeedback(.impact(weight: .medium), trigger: pulse)
        .onAppear { falling = true }
        .task {
            // Light taps while the pomegranates land.
            for _ in 0..<16 {
                do { try await Task.sleep(for: .milliseconds(130)) } catch { return }
                pulse += 1
            }
        }
    }
}


struct PronunciationButton: View {
    @Environment(\.interfaceLanguage) private var language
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
        .accessibilityLabel(language.text("Pronounce \(word)"))
        .accessibilityHint(language.text("Hear the word spoken in English"))
    }
}


struct StreakWeekCard: View {
    @Environment(\.interfaceLanguage) private var language
    @EnvironmentObject private var store: WordStore
    let streak: StudyStreak
    let now: Date
    private var count: Int { streak.activeCount(at: now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: count > 0 ? "flame.fill" : "flame")
                    .foregroundStyle(count > 0 ? Color.orange : Color.secondary)
                    .accessibilityHidden(true)
                BilingualText("Streak: \(count) \(count == 1 ? "day" : "days")")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHint(language.text("Complete a quiz each day to keep your streak"))
                Text(now, format: .dateTime.month(.abbreviated).day()).font(.subheadline)
            }.font(.title2.weight(.semibold))
            HStack(spacing: 4) {
                ForEach(streak.week(at: now), id: \.date) { day in
                    VStack(spacing: 6) {
                        Text(day.date, format: .dateTime.weekday(.narrow)).font(.caption.weight(day.isToday ? .bold : .regular))
                        ZStack {
                            if day.isStudied {
                                Circle().fill(Color.orange)
                                Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Color.black.opacity(0.8))
                            } else {
                                Circle().strokeBorder(store.widgetSettings.appAccentColor.opacity(day.isToday ? 1 : 0.3), lineWidth: day.isToday ? 2 : 1.5)
                            }
                        }.frame(width: 28, height: 28)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide)))
                    .accessibilityValue(language.text(day.isStudied ? "Studied" : "Not studied"))
                }
            }
        }
        .foregroundStyle(store.widgetSettings.appAccentColor)
        .padding(18).frame(maxWidth: .infinity)
        .background(store.widgetSettings.appAccentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 24))
    }
}


struct GardenProgressCard: View {
    @EnvironmentObject private var store: WordStore
    private var progress: GardenProgress { store.learning.currentGarden }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            BilingualText("Your progress").font(.headline)
            PomegranateTree(stage: progress.stage, treeNumber: progress.treeNumber).frame(height: 175).accessibilityHidden(true)
            BilingualText("Tree \(progress.treeNumber) · \(progress.family.title) · \(progress.title)").font(.subheadline.weight(.semibold))
                .foregroundStyle(store.widgetSettings.appAccentColor).frame(maxWidth: .infinity)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    BilingualText("\(store.collection.words.count)").font(.title2.bold()).monospacedDigit()
                    BilingualText("Words saved").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    BilingualText("\(progress.totalReviews)").font(.title2.bold()).monospacedDigit()
                    BilingualText("Lifetime reviews").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            ProgressView(value: progress.fraction).tint(store.widgetSettings.appAccentColor)
            BilingualText(progress.isTreeComplete ? "Tree \(progress.treeNumber) complete! Your next review plants a new tree." : "\(progress.treeReviews) / \(progress.treeGoal) reviews for this tree · Next growth in \(progress.nextMilestone - progress.totalReviews)")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }
}

struct LearningProgressView: View {
    @EnvironmentObject private var store: WordStore
    @State private var preview: TreePreview?
    @State private var page = 0
    private let pageSize = 12
    private var garden: GardenProgress { store.learning.currentGarden }
    private var pages: Int { max(1, (garden.treeNumber + pageSize - 1) / pageSize) }
    private var treeNumbers: [Int] {
        let start = min(page, pages - 1) * pageSize + 1
        return Array(start...min(start + pageSize - 1, garden.treeNumber))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    GardenProgressCard()
                    familyCard
                    BilingualText("Your endless orchard").font(.title2.bold())
                    BilingualText("Trees grown: \(garden.completedTrees) · \(garden.totalReviews) lifetime reviews")
                        .foregroundStyle(.secondary)
                    BilingualText("Five trees per family, each with its own shape. Later families need more reviews. After Ancient Roots, a new, harder cycle begins. Your completed trees stay yours.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        ForEach(treeNumbers, id: \.self) { number in
                            let complete = number <= garden.completedTrees
                            VStack(spacing: 10) {
                                PomegranateTree(stage: complete ? 5 : garden.stage, treeNumber: number, animated: false)
                                    .frame(height: 130).accessibilityHidden(true)
                                BilingualText("Tree \(number) · \(TreeFamily.family(for: number).title)").font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                                BilingualText(complete ? "Complete · \(GardenProgress.goal(for: number)) reviews" : "\(garden.title) · \(garden.treeReviews)/\(garden.treeGoal)")
                                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            }.padding(12).frame(maxWidth: .infinity)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                        }
                    }
                    if pages > 1 {
                        HStack {
                            BilingualButton("Previous") { page = max(0, page - 1) }.disabled(page == 0)
                            Spacer()
                            BilingualText("\(page + 1) / \(pages)").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            BilingualButton("Next") { page = min(pages - 1, page + 1) }.disabled(page >= pages - 1)
                        }
                    }
                }.padding(22)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(store.widgetSettings.language.text("Progress")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { VocalimaBrandTitle() } }
            .sheet(item: $preview) { TreePreviewSheet(preview: $0) }
        }.tint(store.widgetSettings.appAccentColor)
    }

    private var familyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            BilingualText("Family unlocks · Cycle \(garden.cycle)").font(.headline)
            ForEach(TreeFamily.allCases, id: \.rawValue) { family in
                let first = (garden.cycle - 1) * 30 + family.firstTree
                let reviews = GardenProgress.start(of: first) + (first == 1 ? 0 : 1)
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 3) {
                        BilingualText(family.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                        BilingualText("Trees \(first)–\(first + 4) · From \(reviews) lifetime reviews")
                            .font(.caption).foregroundStyle(Color.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if garden.treeNumber >= first {
                        Image(systemName: "checkmark.circle.fill").frame(width: 44, height: 44)
                    } else {
                        Button { preview = TreePreview(number: first, reviews: reviews) } label: {
                            Image(systemName: "eye").frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(store.widgetSettings.language.text("Preview tree") + " " + store.widgetSettings.language.text(family.title))
                        Image(systemName: "lock").frame(width: 44, height: 44)
                    }
                }.foregroundStyle(store.widgetSettings.appAccentColor)
            }
        }
        .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }
}

struct TreePreview: Identifiable {
    let number: Int
    let reviews: Int
    var id: Int { number }
}

// Shows a locked family fully grown, without unlocking it.
struct TreePreviewSheet: View {
    @EnvironmentObject private var store: WordStore
    @Environment(\.dismiss) private var dismiss
    let preview: TreePreview

    var body: some View {
        VStack(spacing: 14) {
            BilingualText(TreeFamily.family(for: preview.number).title).font(.title2.bold())
            PomegranateTree(stage: 5, treeNumber: preview.number).frame(maxHeight: 230).accessibilityHidden(true)
            BilingualText("This is how it looks fully grown.").font(.subheadline)
            Label { BilingualText("From \(preview.reviews) lifetime reviews") } icon: { Image(systemName: "lock") }
                .font(.footnote).foregroundStyle(.secondary)
            BilingualButton("Done") { dismiss() }.buttonStyle(.borderedProminent).controlSize(.large)
                .tint(store.widgetSettings.backgroundColor).foregroundStyle(store.widgetSettings.textColor)
        }
        .padding(24).frame(maxWidth: .infinity)
        .presentationDetents([.height(460)]).presentationDragIndicator(.visible)
    }
}

struct PomegranateTree: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stage: Int
    var treeNumber = 1
    var animated = true
    private var design: TreeDesign { TreeDesign.make(number: treeNumber) }

    var body: some View {
        let artwork = design
        TimelineView(.animation(minimumInterval: 1.0/24, paused: reduceMotion || !animated)) { timeline in
            Canvas { context, size in
                let scale: CGFloat = min(size.width/300,size.height/230)
                context.translateBy(x: (size.width-300*scale)/2,y: (size.height-230*scale)/2)
                context.scaleBy(x: scale,y: scale)
                context.fill(Path(ellipseIn: CGRect(x: 75,y: 206,width: 150,height: 12)),with: .color(Color(red: 0.68,green: 0.84,blue: 0.75).opacity(0.3)))
                context.translateBy(x: 150,y: 210)
                let time: Double = reduceMotion || !animated ? 0 : timeline.date.timeIntervalSinceReferenceDate
                let sway: Double = time == 0 ? 0 : sin(time*1.2)*0.012
                context.rotate(by: .radians(sway))
                let growth: CGFloat = [0.3,0.48,0.7,0.88,1.0,1.0][min(5,max(0,stage))]
                context.scaleBy(x: growth,y: growth)
                context.translateBy(x: -150,y: -210)
                draw(artwork, context: context, time: time)
            }
        }
    }
    private func path(_ c: TreeCurve) -> Path {
        var p = Path(); p.move(to: CGPoint(x: c.a.x,y: c.a.y))
        p.addCurve(to: CGPoint(x: c.d.x,y: c.d.y),control1: CGPoint(x: c.b.x,y: c.b.y),control2: CGPoint(x: c.c.x,y: c.c.y))
        return p
    }
    private func draw(_ art: TreeDesign, context: GraphicsContext, time: Double) {
        let bark = Color(red: 0.49,green: 0.30,blue: 0.20)
        let mint = Color(red: 0.55,green: 0.74,blue: 0.52)
        let green = Color(red: 0.28,green: 0.48,blue: 0.25)
        if stage >= 2 {
            for c in art.roots { context.stroke(path(c),with: .color(bark),style: StrokeStyle(lineWidth: c.width,lineCap: .round)) }
        }
        for c in art.trunks {
            context.stroke(path(c),with: .color(bark),style: StrokeStyle(lineWidth: c.width,lineCap: .round))
            context.stroke(path(c),with: .color(Color.white.opacity(0.12)),style: StrokeStyle(lineWidth: c.width*0.3,lineCap: .round))
        }
        let branchCount = stage == 0 ? min(3,art.branches.count) : stage == 1 ? min(5,art.branches.count) : art.branches.count
        for c in art.branches.prefix(branchCount) { context.stroke(path(c),with: .color(bark),style: StrokeStyle(lineWidth: c.width,lineCap: .round)) }
        if stage >= 2, let h = art.hollow {
            context.fill(Path(ellipseIn: CGRect(x: h.x-4,y: h.y-9,width: 8,height: 18)),with: .color(Color(red: 0.27,green: 0.15,blue: 0.1)))
        }
        let leafCount = stage == 0 ? min(10,art.leaves.count) : stage == 1 ? min(24,art.leaves.count) : art.leaves.count
        for (index, leaf) in art.leaves.prefix(leafCount).enumerated() {
            var c = context; c.translateBy(x: leaf.point.x,y: leaf.point.y)
            let wave: Double = time == 0 ? 0 : sin(time*1.8+Double(index))*3
            c.rotate(by: .degrees(leaf.angle+wave))
            var p = Path();p.move(to: .zero)
            p.addQuadCurve(to: CGPoint(x: 0,y: -leaf.size),control: CGPoint(x: -leaf.size*0.4,y: -leaf.size*0.65))
            p.addQuadCurve(to: .zero,control: CGPoint(x: leaf.size*0.4,y: -leaf.size*0.65))
            c.fill(p,with: .color(leaf.tone == 0 ? mint : green))
        }
        if stage >= 3 {
            for (index, point) in art.fruit.enumerated() {
                var c = context;c.translateBy(x: point.x,y: point.y)
                let isFruit = stage >= 4 && (stage == 5 || index % 2 == 0)
                if isFruit {
                    c.fill(Path(ellipseIn: CGRect(x: -8,y: 0,width: 16,height: 18)),with: .color(Color(red: 0.94,green: 0.26,blue: 0.24)))
                    var crown = Path();crown.move(to: CGPoint(x: -5,y: 2));crown.addLine(to: CGPoint(x: -6,y: -4));crown.addLine(to: CGPoint(x: -1,y: -2));crown.addLine(to: CGPoint(x: 1,y: -6));crown.addLine(to: CGPoint(x: 4,y: -2));crown.addLine(to: CGPoint(x: 6,y: -4));crown.addLine(to: CGPoint(x: 5,y: 2));crown.closeSubpath()
                    c.fill(crown,with: .color(Color(red: 0.94,green: 0.26,blue: 0.24)))
                    c.fill(Path(ellipseIn: CGRect(x: -4,y: 3,width: 3,height: 6)),with: .color(Color.white.opacity(0.35)))
                } else {
                    for petal in 0..<5 {
                        var f = c;f.rotate(by: .degrees(Double(petal)*72))
                        f.fill(Path(ellipseIn: CGRect(x: -3,y: -8,width: 6,height: 9)),with: .color(Color(red: 0.98,green: 0.68,blue: 0.53)))
                    }
                    c.fill(Path(ellipseIn: CGRect(x: -2,y: -2,width: 4,height: 4)),with: .color(.yellow))
                }
            }
        }
    }
}


struct LanguageSelector: View {
    @EnvironmentObject private var store: WordStore
    @Environment(\.interfaceLanguage) private var language
    private var selection: InterfaceLanguage { store.widgetSettings.language }
    private func select(_ value: InterfaceLanguage) {
        guard value != selection else { return }
        var settings = store.widgetSettings
        settings.language = value
        store.updateWidgetSettings(settings)
    }
    var body: some View {
        HStack(spacing: 18) {
            Button { select(.english) } label: {
                Text("English").fontWeight(selection == .english ? .semibold : .regular)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }.accessibilityAddTraits(selection == .english ? .isSelected : [])
            Toggle(language.text("Interface language"), isOn: Binding(
                get: { selection == .arabic }, set: { select($0 ? .arabic : .english) }
            )).labelsHidden().fixedSize().tint(store.widgetSettings.appAccentColor)
            Button { select(.arabic) } label: {
                Text("العربية").fontWeight(selection == .arabic ? .semibold : .regular)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }.accessibilityAddTraits(selection == .arabic ? .isSelected : [])
        }.buttonStyle(.plain).environment(\.layoutDirection, .leftToRight)
    }
}

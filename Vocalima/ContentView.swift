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
                    GardenProgressCard()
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


struct GardenProgressCard: View {
    @EnvironmentObject private var store: WordStore
    @State private var showingOrchard = false
    private var progress: GardenProgress { store.learning.currentGarden }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Your progress").font(.headline)
                Spacer()
                Button("View orchard") { showingOrchard = true }.font(.caption.weight(.semibold))
            }
            PomegranateTree(stage: progress.stage, treeNumber: progress.treeNumber).frame(height: 175).accessibilityHidden(true)
            Text("Tree \(progress.treeNumber) · \(progress.title)").font(.subheadline.weight(.semibold))
                .foregroundStyle(store.widgetSettings.appAccentColor).frame(maxWidth: .infinity)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(store.collection.words.count)").font(.title2.bold()).monospacedDigit()
                    Text("Words saved").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(progress.totalReviews)").font(.title2.bold()).monospacedDigit()
                    Text("Lifetime reviews").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            ProgressView(value: progress.fraction).tint(store.widgetSettings.appAccentColor)
            Text(progress.isTreeComplete ? "Tree \(progress.treeNumber) complete! Your next review plants a new tree." : "\(progress.treeReviews) / \(progress.treeGoal) reviews for this tree · Next growth in \(progress.nextMilestone - progress.totalReviews)")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
        .sheet(isPresented: $showingOrchard) { OrchardView() }
    }
}

struct OrchardView: View {
    @EnvironmentObject private var store: WordStore
    @Environment(\.dismiss) private var dismiss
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
                    Text("Your endless orchard").font(.largeTitle.bold())
                    Text("Trees grown: \(garden.completedTrees) · \(garden.totalReviews) lifetime reviews")
                        .foregroundStyle(.secondary)
                    Text("Every tree stays yours. Each new tree asks for a little more practice and grows a richer design.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        ForEach(treeNumbers, id: \.self) { number in
                            let complete = number <= garden.completedTrees
                            VStack(spacing: 10) {
                                PomegranateTree(stage: complete ? 5 : garden.stage, treeNumber: number, animated: false)
                                    .frame(height: 130).accessibilityHidden(true)
                                Text("Tree \(number)").font(.headline)
                                Text(complete ? "Complete · \(GardenProgress.goal(for: number)) reviews" : "\(garden.title) · \(garden.treeReviews)/\(garden.treeGoal)")
                                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            }.padding(12).frame(maxWidth: .infinity)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                        }
                    }
                    if pages > 1 {
                        HStack {
                            Button("Previous") { page = max(0, page - 1) }.disabled(page == 0)
                            Spacer()
                            Text("\(page + 1) / \(pages)").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("Next") { page = min(pages - 1, page + 1) }.disabled(page >= pages - 1)
                        }
                    }
                }.padding(22)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Your orchard").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }.tint(store.widgetSettings.appAccentColor)
    }
}

struct PomegranateTree: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stage: Int
    var treeNumber = 1
    var animated = true

    private var detail: Int { min(8, max(0, treeNumber - 1)) }
    private var seed: Double { Double(max(0, treeNumber - 1)) }
    private var allLeaves: [(Double, Double, Double)] {
        var points = leaves
        let additionalCount: Int = detail * 4
        for index in 0..<additionalCount {
            let phase: Double = Double(index) * 2.4 + seed * 0.73
            let radius: Double = 55.0 + Double(detail) * 1.8
            let x: Double = 130.0 + sin(phase) * radius
            let y: Double = 48.0 + Double((index * 29) % 88)
            let angle: Double = x < 130.0 ? -35.0 : 35.0
            points.append((x, y, angle))
        }
        return points
    }
    private var allFruit: [(Double, Double)] {
        var points = fruit
        let additionalCount: Int = detail * 2
        for index in 0..<additionalCount {
            let phase: Double = Double(index) * 2.1 + seed
            let x: Double = 130.0 + sin(phase) * 65.0
            let offset: Int = (index * 31 + treeNumber * 7) % 90
            let y: Double = 50.0 + Double(offset)
            points.append((x, y))
        }
        return points
    }

    private let leaves: [(Double, Double, Double)] = [
        (114,100,-40),(139,77,30),(91,81,-42),(161,98,30),(74,111,-45),
        (181,122,35),(104,54,-35),(151,47,30),(54,84,-35),(197,87,38),
        (77,49,-40),(175,52,38),(126,32,-20),(99,125,-35),(156,131,35),
        (49,116,-30),(207,116,35),(61,62,-38),(191,62,40),(126,70,5)
    ]
    private let fruit: [(Double, Double)] = [(78,98),(176,100),(112,58),(147,123),(57,121),(196,73)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: reduceMotion || !animated)) { timeline in
            Canvas { context, size in
                let scale = min(size.width / 260, size.height / 190)
                context.translateBy(x: (size.width - 260 * scale) / 2, y: (size.height - 190 * scale) / 2)
                context.scaleBy(x: scale, y: scale)
                let ground = Path(ellipseIn: CGRect(x: 83, y: 168, width: 94, height: 10))
                context.fill(ground, with: .color(Color(red: 0.68, green: 0.84, blue: 0.75).opacity(0.3)))
                var tree = context
                tree.translateBy(x: 130, y: 170)
                let wave = reduceMotion || !animated ? 0 : sin(timeline.date.timeIntervalSinceReferenceDate * 1.4) * 0.018
                tree.rotate(by: .radians(wave))
                let growth = [0.4, 0.58, 0.83, 0.94, 1.0, 1.0][min(5, max(0, stage))]
                tree.scaleBy(x: growth, y: growth)
                tree.translateBy(x: -130, y: -170)
                drawTree(in: tree, time: reduceMotion || !animated ? 0 : timeline.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func drawTree(in context: GraphicsContext, time: Double) {
        let bark = Color(red: 0.47, green: 0.33, blue: 0.26)
        let green = treeNumber == 1 ? Color(red: 0.25, green: 0.54, blue: 0.39) : Color(hue: 0.40 + sin(seed * 0.8) * 0.035, saturation: 0.52, brightness: 0.54)
        var trunk = Path()
        trunk.move(to: CGPoint(x: 130, y: 171)); trunk.addCurve(to: CGPoint(x: 128, y: 43), control1: CGPoint(x: 119, y: 131), control2: CGPoint(x: 139, y: 87))
        context.stroke(trunk, with: .color(bark), style: StrokeStyle(lineWidth: 6 + CGFloat(detail) * 0.8, lineCap: .round))
        let branches: [(CGPoint, CGPoint, CGPoint)] = [
            (CGPoint(x:129,y:135),CGPoint(x:102,y:103),CGPoint(x:70,y:93)),
            (CGPoint(x:130,y:120),CGPoint(x:161,y:85),CGPoint(x:191,y:79)),
            (CGPoint(x:129,y:97),CGPoint(x:103,y:64),CGPoint(x:79,y:48)),
            (CGPoint(x:130,y:82),CGPoint(x:152,y:53),CGPoint(x:174,y:46))
        ]
        for (index, branch) in branches.enumerated() where stage >= 1 || index < 2 {
            var path = Path(); path.move(to: branch.0); path.addQuadCurve(to: branch.2, control: branch.1)
            context.stroke(path, with: .color(bark), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        if stage >= 1 && detail > 0 {
            for index in 0..<(detail * 2) {
                let side = index % 2 == 0 ? -1.0 : 1.0
                let y = 65.0 + Double((index * 19) % 70)
                let x = 130 + side * (42 + sin(seed + Double(index)) * 17)
                var twig = Path(); twig.move(to: CGPoint(x: 130, y: y + 22))
                twig.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: 130 + side * 20, y: y - 6))
                context.stroke(twig, with: .color(bark.opacity(0.8)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            }
        }
        let count = stage == 0 ? 4 + detail : stage == 1 ? 10 + detail * 2 : allLeaves.count
        for (index, leaf) in allLeaves.prefix(count).enumerated() {
            var c = context
            c.translateBy(x: leaf.0, y: leaf.1)
            c.rotate(by: .degrees(leaf.2 + sin(time * 1.8 + Double(index)) * 3))
            var shape = Path(); shape.move(to: .zero)
            shape.addQuadCurve(to: CGPoint(x: 0, y: -29), control: CGPoint(x: -15, y: -18))
            shape.addQuadCurve(to: .zero, control: CGPoint(x: 15, y: -18))
            c.fill(shape, with: .color(index % 3 == 0 ? Color(red: 0.56, green: 0.76, blue: 0.61) : green))
            var vein = Path(); vein.move(to: CGPoint(x: 0, y: -3)); vein.addLine(to: CGPoint(x: 0, y: -24))
            c.stroke(vein, with: .color(Color.white.opacity(0.25)), lineWidth: 1)
        }
        if stage >= 3 {
            for (index, point) in allFruit.enumerated() where stage == 3 || index >= (stage == 4 ? 2 + detail : allFruit.count) {
                var c = context; c.translateBy(x: point.0, y: point.1)
                for petal in 0..<5 {
                    var flower = c; flower.rotate(by: .degrees(Double(petal) * 72))
                    flower.fill(Path(ellipseIn: CGRect(x: -3, y: -9, width: 6, height: 10)), with: .color(Color(red: 0.96, green: 0.57, blue: 0.48)))
                }
                c.fill(Path(ellipseIn: CGRect(x: -2, y: -2, width: 4, height: 4)), with: .color(Color(red: 1, green: 0.84, blue: 0.5)))
            }
        }
        if stage >= 4 {
            for point in allFruit.prefix(stage == 4 ? 2 + detail : allFruit.count) {
                var c = context; c.translateBy(x: point.0, y: point.1)
                c.fill(Path(ellipseIn: CGRect(x: -10, y: -2, width: 20, height: 22)), with: .color(Color(red: 0.94, green: 0.24, blue: 0.25)))
                var crown = Path(); crown.move(to: CGPoint(x: -5, y: 0)); crown.addLine(to: CGPoint(x: -6, y: -7)); crown.addLine(to: CGPoint(x: -1, y: -4)); crown.addLine(to: CGPoint(x: 1, y: -9)); crown.addLine(to: CGPoint(x: 4, y: -4)); crown.addLine(to: CGPoint(x: 7, y: -7)); crown.addLine(to: CGPoint(x: 5, y: 0)); crown.closeSubpath()
                c.fill(crown, with: .color(Color(red: 0.94, green: 0.24, blue: 0.25)))
                c.fill(Path(ellipseIn: CGRect(x: -5, y: 3, width: 4, height: 7)), with: .color(Color.white.opacity(0.35)))
            }
        }
    }
}

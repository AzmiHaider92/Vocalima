import SwiftUI
import UIKit

enum WordStyle {
    static let navy = Color(red: 0.06, green: 0.13, blue: 0.23)
    static let mint = Color(red: 0.61, green: 0.89, blue: 0.77)
}

struct WordCard: View {
    let word: Word
    var compact = false
    var ink: Color = .white
    var accent: Color = WordStyle.mint

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 18) {
            HStack {
                Image(systemName: "sun.max")
                Group {
                    BilingualText("Today’s word").font(.caption.weight(.semibold))
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(accent)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.english)
                    .font(.system(compact ? .title2 : .largeTitle, design: .serif, weight: .semibold))
                    .minimumScaleFactor(0.65).lineLimit(1)
                    .environment(\.layoutDirection, .leftToRight)
                if !compact && !word.partOfSpeech.isEmpty {
                    BilingualText(word.partOfSpeech).font(.caption).foregroundStyle(ink.opacity(0.65))
                }
            }.frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .leftToRight)

            Text(word.arabic)
                .font(compact ? .body : .title3)
                .environment(\.layoutDirection, .rightToLeft)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .environment(\.layoutDirection, .leftToRight)
                .lineLimit(compact ? 2 : nil)
                .environment(\.locale, Locale(identifier: "ar"))

            if !compact { Divider().overlay(ink.opacity(0.18)) }

            Text(word.example)
                .font(compact ? .subheadline : .body)
                .foregroundStyle(ink.opacity(0.85))
                .lineLimit(compact ? 2 : nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .leftToRight)
        }
        .foregroundStyle(ink)
    }
}

extension WidgetSettings {
    private var rgb: (Double, Double, Double) {
        let value = UInt32(backgroundHex.dropFirst(), radix: 16) ?? 0x6250c9
        return (Double((value >> 16) & 255) / 255, Double((value >> 8) & 255) / 255, Double(value & 255) / 255)
    }
    var backgroundColor: Color {
        let (r, g, b) = rgb
        return Color(red: r, green: g, blue: b)
    }
    var textColor: Color {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let (r, g, b) = rgb
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) > 0.179 ? .black : .white
    }
    var appAccentColor: Color {
        let (r, g, b) = rgb
        return Color(UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            let paper = dark ? 0.14 : 1.0
            let target = dark ? 1.0 : 0.1
            func luminance(_ values: [Double]) -> Double {
                let linear = values.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
                return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
            }
            var values = [r, g, b]
            for step in 0...20 {
                let a = luminance(values), background = luminance([paper, paper, paper])
                if (max(a, background) + 0.05) / (min(a, background) + 0.05) >= 4.5 { break }
                let amount = Double(step + 1) / 21
                values = [r, g, b].map { $0 * (1 - amount) + target * amount }
            }
            return UIColor(red: CGFloat(values[0]), green: CGFloat(values[1]), blue: CGFloat(values[2]), alpha: 1)
        })
    }
}

struct WidgetContent: View {
    let word: Word?
    let settings: WidgetSettings
    var compact = true
    var storageUnavailable = false

    var body: some View {
        Group {
            if let word {
                WordCard(word: word, compact: compact, ink: settings.textColor, accent: settings.textColor.opacity(0.8))
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Vocalima", systemImage: "text.book.closed").font(.headline)
                    BilingualText(storageUnavailable ? "Open Vocalima to reconnect your words." : "Your next word starts here.")
                        .font(.system(.title2, design: .serif))
                    BilingualText(storageUnavailable ? "Shared storage needs attention." : "Add your first word in Vocalima.")
                        .font(.subheadline).opacity(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(settings.textColor)
        .environment(\.interfaceLanguage, settings.language)
        .environment(\.layoutDirection, settings.language.isArabic ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: settings.language.rawValue))
    }
}


private struct InterfaceLanguageKey: EnvironmentKey {
    static let defaultValue: InterfaceLanguage = .english
}
extension EnvironmentValues {
    var interfaceLanguage: InterfaceLanguage {
        get { self[InterfaceLanguageKey.self] }
        set { self[InterfaceLanguageKey.self] = newValue }
    }
}
// Interface labels display only the selected language.
struct BilingualText: View {
    @Environment(\.interfaceLanguage) private var language
    let english: String
    var alignment: HorizontalAlignment = .leading
    init(_ english: String, alignment: HorizontalAlignment = .leading) {
        self.english = english; self.alignment = alignment
    }
    var body: some View {
        Text(language.text(english))
            .multilineTextAlignment(alignment == .center ? .center : (language.isArabic ? .trailing : .leading))
            .environment(\.layoutDirection, language.isArabic ? .rightToLeft : .leftToRight)
    }
}

struct BilingualButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void
    init(_ title: String, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title; self.systemImage = systemImage; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage) }
                BilingualText(title, alignment: .center)
            }
        }
    }
}

struct BilingualSection<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View { Section { content } header: { BilingualText(title) } }
}

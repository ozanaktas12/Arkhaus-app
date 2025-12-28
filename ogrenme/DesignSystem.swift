//
//  DesignSystem.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 10.09.2025.
//

import SwiftUI

enum DS {
    enum Color {
        // MARK: - Adaptive Colors (Dark/Light Mode Support)
        static let bg      = SwiftUI.Color(light: .white, dark: SwiftUI.Color(white: 0.05))
        static let card    = SwiftUI.Color(light: SwiftUI.Color(white: 0.97), dark: SwiftUI.Color(white: 0.12))
        static let stroke  = SwiftUI.Color(light: SwiftUI.Color(white: 0.88), dark: SwiftUI.Color.white.opacity(0.15))
        static let text    = SwiftUI.Color(light: .black, dark: .white)
        static let subtext = SwiftUI.Color(light: SwiftUI.Color(white: 0.4), dark: SwiftUI.Color.white.opacity(0.6))
        
        // MARK: - Brand & Accent (Monochrome)
        static let brand1  = SwiftUI.Color(light: .black, dark: .white)
        static let brand2  = SwiftUI.Color(light: SwiftUI.Color(white: 0.3), dark: SwiftUI.Color(white: 0.7))
        static let accent1 = SwiftUI.Color(light: .black, dark: .white)  // siyah-beyaz vurgu
        static let accent2 = SwiftUI.Color(light: SwiftUI.Color(white: 0.2), dark: SwiftUI.Color(white: 0.8))
        
        // MARK: - Status Colors
        static let success = SwiftUI.Color.green
        static let warn    = SwiftUI.Color.orange
        static let danger  = SwiftUI.Color.red
        
        // MARK: - Brand Colors (Logo'dan ilham alınarak)
        // Logonuzdaki turuncu ve mor tonlar
        static let brandOrange = SwiftUI.Color.orange      // 🧡 Logo turuncu
        static let brandPurple = SwiftUI.Color.purple      // 💜 Logo mor
        
        // MARK: - Category Colors (Logo palette'i ile uyumlu)
        static let aboutAccent = brandPurple               // 💜 About - mor
        static let homeAccent = brandOrange                // 🧡 Home - turuncu
        static let eventsAccent = SwiftUI.Color.pink       // 🩷 Events - pembe (mor-turuncu arası)
        static let profileAccent = brandPurple             // 💜 Profile - mor
        static let newsAccent = brandOrange                // 🧡 News - turuncu
        static let gameAccent = SwiftUI.Color.mint         // 🍃 Game - mint (tamamlayıcı)
    }
    
    enum Metric {
        static let radius  : CGFloat = 12  // daha sade köşeler
        static let padding : CGFloat = 16
        static let shadow  : CGFloat = 8   // daha az gölge
    }
    
    enum Grad {
        // Siyah-beyaz gradient (light modda koyu, dark modda açık)
        static let brand = LinearGradient(
            colors: [
                SwiftUI.Color(light: SwiftUI.Color(white: 0.1), dark: SwiftUI.Color(white: 0.9)),
                SwiftUI.Color(light: SwiftUI.Color(white: 0.3), dark: SwiftUI.Color(white: 0.7))
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        
        // MARK: - Colorful Gradients (Logo palette - Turuncu & Mor)
        // Ana gradient - Logo'daki turuncu-mor kombinasyonu
        static let brandGradient = LinearGradient(
            colors: [SwiftUI.Color.orange, SwiftUI.Color.purple],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        
        // Mor tonları gradient
        static let purple = LinearGradient(
            colors: [SwiftUI.Color.purple, SwiftUI.Color.pink],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        
        // Turuncu tonları gradient
        static let orange = LinearGradient(
            colors: [SwiftUI.Color.orange, SwiftUI.Color.pink],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        
        // Ters gradient (pembe'den mora)
        static let purpleReverse = LinearGradient(
            colors: [SwiftUI.Color.pink, SwiftUI.Color.purple],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        
        // Hafif turuncu (soft)
        static let orangeSoft = LinearGradient(
            colors: [SwiftUI.Color.orange, SwiftUI.Color.yellow],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

// MARK: - Color Extension for Light/Dark Mode
extension SwiftUI.Color {
    init(light: SwiftUI.Color, dark: SwiftUI.Color) {
        self.init(uiColor: UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }
}

// Baz kart görünümü - Sade, temiz, glassmorphism yok
struct ArkCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder _ c: () -> Content) { self.content = c() }
    var body: some View {
        content
            .padding(DS.Metric.padding)
            .background(DS.Color.card)
            .overlay(RoundedRectangle(cornerRadius: DS.Metric.radius)
                        .stroke(DS.Color.stroke, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius, style: .continuous))
            .shadow(color: SwiftUI.Color(light: .black.opacity(0.05), dark: .black.opacity(0.3)), 
                   radius: DS.Metric.shadow, x: 0, y: 4)
    }
}

// Tipografi kısayolları
extension Font {
    static func arkTitle(_ size: CGFloat = 28) -> Font {
        .system(size: size, weight: .bold, design: .rounded)
    }
    static func arkBody(_ size: CGFloat = 15) -> Font {
        .system(size: size, weight: .regular, design: .rounded)
    }
}

struct ArkPrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.arkBody(16).weight(.semibold))
            .padding(.vertical, 12).frame(maxWidth: .infinity)
            .background(DS.Color.accent1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius, style: .continuous))
            .shadow(color: SwiftUI.Color(light: .black.opacity(0.1), dark: .black.opacity(0.4)), 
                   radius: 8, x: 0, y: 4)
            .foregroundStyle(SwiftUI.Color(light: .white, dark: .black))
    }
}

struct ArkSecondaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.arkBody(16).weight(.semibold))
            .padding(.vertical, 12).frame(maxWidth: .infinity)
            .background(DS.Color.card)
            .overlay(RoundedRectangle(cornerRadius: DS.Metric.radius).stroke(DS.Color.stroke))
            .opacity(configuration.isPressed ? 0.9 : 1)
            .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius))
            .foregroundStyle(DS.Color.text)
    }
}

struct ArkFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .textInputAutocapitalization(.never)
            .disableAutocorrection(true)
            .padding(14)
            .background(DS.Color.card)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.Color.stroke))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .font(.arkBody())
            .foregroundStyle(DS.Color.text)
    }
}

// MARK: - Inputs with custom placeholder (dark friendly)

struct ArkTextField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType? = nil
    var axis: Axis? = nil   // .vertical kullanırsan çok satırlı

    var body: some View {
        ZStack(alignment: .leading) {
            if axis == .vertical {
                TextField("", text: $text, axis: .vertical)
                    .lineLimit(1...4)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .keyboardType(keyboard)
                    .textContentType(contentType.map { .init($0) } ?? .none)
                    .font(.system(size: 16, weight: .medium))
                    .padding(14)
                    .foregroundColor(DS.Color.text)
                    .accentColor(DS.Color.accent1)
                    .background(
                        SwiftUI.Color(light: SwiftUI.Color(white: 0.95), dark: SwiftUI.Color(white: 0.15))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.Color.stroke, lineWidth: 1.5))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                TextField("", text: $text)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .keyboardType(keyboard)
                    .textContentType(contentType.map { .init($0) } ?? .none)
                    .font(.system(size: 16, weight: .medium))
                    .padding(14)
                    .foregroundColor(DS.Color.text)
                    .accentColor(DS.Color.accent1)
                    .background(
                        SwiftUI.Color(light: SwiftUI.Color(white: 0.95), dark: SwiftUI.Color(white: 0.15))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.Color.stroke, lineWidth: 1.5))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            
            // Placeholder ÜSTTEKİ LAYER'DA olmalı ki görünsün
            if text.isEmpty {
                Text(placeholder)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(SwiftUI.Color(light: SwiftUI.Color(white: 0.25), dark: SwiftUI.Color(white: 0.85)))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                    .allowsHitTesting(false)
            }
        }
    }
}

struct ArkSecureField: View {
    let placeholder: String
    @Binding var text: String
    var contentType: UITextContentType? = .password

    var body: some View {
        ZStack(alignment: .leading) {
            SecureField("", text: $text)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .textContentType(contentType.map { .init($0) } ?? .none)
                .font(.system(size: 16, weight: .medium))
                .padding(14)
                .foregroundColor(DS.Color.text)
                .accentColor(DS.Color.accent1)
                .background(
                    SwiftUI.Color(light: SwiftUI.Color(white: 0.95), dark: SwiftUI.Color(white: 0.15))
                )
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.Color.stroke, lineWidth: 1.5))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            
            // Placeholder ÜSTTEKİ LAYER'DA olmalı ki görünsün
            if text.isEmpty {
                Text(placeholder)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(SwiftUI.Color(light: SwiftUI.Color(white: 0.25), dark: SwiftUI.Color(white: 0.85)))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                    .allowsHitTesting(false)
            }
        }
    }
}

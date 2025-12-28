//
//  AboutView.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 2.09.2025.
//

import SwiftUI

struct AboutView: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @Environment(\.colorScheme) var systemColorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    
                    // HERO (TURUNCU-MOR GRADIENT)
                    ArkCard {
                        HStack(spacing: 16) {
                            if UIImage(named: "arkhausLogo") != nil {
                                Image("arkhausLogo")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 64, height: 64)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16)
                                            .stroke(DS.Grad.brandGradient, lineWidth: 3)
                                    )
                                    .shadow(color: DS.Color.brandOrange.opacity(0.3), radius: 12, x: 0, y: 4)
                            } else {
                                Image(systemName: "building.2.crop.circle.fill")
                                    .font(.system(size: 56, weight: .semibold, design: .rounded))
                                    .foregroundStyle(DS.Grad.brandGradient)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Arkhaus")
                                    .font(.arkTitle())
                                    .foregroundStyle(DS.Grad.brandGradient)
                                Text("AI • Blockchain • Gaming")
                                    .font(.arkBody())
                                    .foregroundStyle(DS.Color.brandPurple)
                                Text("Explore events, build future, and learn more about us.")
                                    .font(.arkBody())
                                    .foregroundStyle(DS.Color.subtext)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                    }

                    // QUICK ACTIONS (TURUNCU-MOR TEMA)
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Grad.brandGradient)
                                Text(localized("about_quick_actions"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }

                            HStack(spacing: 12) {
                                if let url = AboutLinks.joinURL {
                                    Button {
                                        openURL(url)
                                    } label: {
                                        Label(localized("about_join_community"), systemImage: "sparkles")
                                            .font(.arkBody(15).weight(.semibold))
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    .buttonStyle(ColorfulPrimaryButton(gradient: DS.Grad.brandGradient))
                                }
                                if let site = AboutLinks.siteURL {
                                    Button {
                                        openURL(site)
                                    } label: {
                                        Label(localized("about_open_site"), systemImage: "safari")
                                            .font(.arkBody(15).weight(.semibold))
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    .buttonStyle(ColorfulSecondaryButton(color: DS.Color.brandPurple))
                                }
                                ShareLink(item: AboutLinks.siteURL ?? URL(string: "https://arkhaus.io")!) {
                                    Label(localized("about_share"), systemImage: "square.and.arrow.up")
                                        .font(.arkBody(15).weight(.semibold))
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .buttonStyle(ColorfulSecondaryButton(color: DS.Color.brandOrange))
                            }
                        }
                    }

                    // CONTACT (TURUNCU VURGU)
                    ColorfulSectionCard(title: "Contact", color: DS.Color.brandOrange) {
                        VStack(spacing: 0) {
                            ContactRow(symbol: "envelope", title: "arkhauspeople@gmail.com", accentColor: DS.Color.brandOrange) {
                                if let url = URL(string: "mailto:arkhauspeople@gmail.com") { openURL(url) }
                            }
                            RowDivider()
                            ContactRow(symbol: "link", title: "arkhaus.io", accentColor: DS.Color.brandOrange) {
                                if let url = AboutLinks.siteURL { openURL(url) }
                            }
                            RowDivider()
                            ContactRow(symbol: "xmark.seal", title: "@arkhauspeople (X)", accentColor: DS.Color.brandOrange) {
                                if let url = AboutLinks.xURL { openURL(url) }
                            }
                            RowDivider()
                            ContactRow(symbol: "camera", title: "Instagram", accentColor: .pink) {
                                if let url = AboutLinks.igURL { openURL(url) }
                            }
                            RowDivider()
                            ContactRow(symbol: "bubble.left.and.exclamationmark.bubble.right.fill", title: "Discord", accentColor: DS.Color.brandPurple) {
                                if let url = AboutLinks.dcURL { openURL(url) }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    // CONTENT (TURUNCU-MOR PALETİ)
                    ColorfulExpandableCard(title: localized("about_what_is_title"), markdown: AboutContent.whatIsArkhaus, color: DS.Color.brandPurple)
                    ColorfulExpandableCard(title: localized("about_why_name_title"), markdown: AboutContent.whyName, color: DS.Color.brandOrange)
                    ColorfulExpandableCard(title: localized("about_who_we_are_title"), markdown: AboutContent.whoWeAre, color: .pink)
                    ColorfulExpandableCard(title: localized("about_mission_title"), markdown: AboutContent.mission, color: DS.Color.brandPurple)
                    ColorfulExpandableCard(title: localized("about_brand_voice_title"), markdown: AboutContent.brandVoice, color: DS.Color.brandOrange)

                    // CREDITS (MOR VURGU)
                    ColorfulSectionCard(title: "Credits", color: DS.Color.brandPurple) {
                        IconBulletRow(icon: "swift", text: localized("about_built_with_swiftui"), accentColor: DS.Color.brandOrange)
                        RowDivider()
                        IconBulletRow(icon: "hammer", text: "v\(appVersion()) • MVP", accentColor: .pink)
                    }
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, DS.Metric.padding)
                .padding(.top, 20)
            }
            // === NAV BAR & BACKGROUND ===
            .background(DS.Color.bg.ignoresSafeArea())
            .navigationTitle(localized("about_title"))
            .navigationBarTitleDisplayMode(.inline)
            .tint(DS.Color.accent1)
            .toolbarColorScheme(colorSchemeForToolbar, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
            .preferredColorScheme(preferredColorScheme)
            .scrollIndicators(.hidden)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 4) {
                        Image("arkhausLogo")
                            .resizable()
                            .frame(width: 30, height: 30)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        Text("ArkHaus")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(DS.Color.text)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
    
    // MARK: - Color Scheme Helpers
    private var preferredColorScheme: ColorScheme? {
        switch userPreferredColorScheme {
        case "light": return .light
        case "dark": return .dark
        default: return nil // system default
        }
    }
    
    private var colorSchemeForToolbar: ColorScheme {
        if let preferred = preferredColorScheme {
            return preferred
        }
        return systemColorScheme
    }

    private func appVersion() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"
    }
}

// MARK: - Content
enum AboutContent {
    static let whatIsArkhaus: String = """
> ArkHaus is a community-driven ecosystem for **creators, entrepreneurs, and thought leaders** to connect, share knowledge, and drive innovation in web3, games, and emerging tech. **Through our events, network, partners, and resources**, ArkHaus empowers its members to **grow, co-create, and shape the future** of these rapidly evolving industries. It's a hub for culture, collaboration, and cutting-edge ideas and provides a space where they can thrive.
"""
    static let whyName: String = """
We purposefully picked the name **Ark** for Noah’s Ark; where we’re different—and that makes it valuable. Every contributor is important, and we’re heading toward new, mysterious lands **together**.
"""
    static let whoWeAre: String = """
We are community organizers—a team of venture builders and startup founders—creating a thriving community at the intersection of **gaming, entertainment, Web3, and AI**. Our mission is to foster **innovation, collaboration, and growth** for emerging technologies, empowering our members to **shape the future together**.
"""
    static let mission: String = """
**To drive innovation across local emerging tech industries through community-driven initiatives.**

We use **events** to bring together founders, builders, investors, forward-thinking corporations, and enthusiasts.

[Open the IBW 2024 Web3 Communities panel brief](https://www.notion.so/This-is-the-brief-we-used-for-IBW-2024-Web3-Communities-panel-May-help-3d82c7b90e9143099a432c76a99e9e63?pvs=21)
"""
    static let brandVoice: String = """
A **community-oriented** voice with an engaging and friendly tone. We foster dialogue, a sense of **belonging**, and **inclusivity** in all communications.
"""
}

// MARK: - Links
enum AboutLinks {
    static let joinURL = URL(string: "https://arkhaus.example/join")
    static let siteURL = URL(string: "https://arkhaus.io/")
    static let xURL = URL(string: "https://x.com/arkhauspeople")
    static let igURL = URL(string: "https://www.instagram.com/arkhaus.io?utm_source=ig_web_button_share_sheet&igsh=ZDNlZDc0MzIxNw==")
    static let dcURL = URL(string: "https://discord.gg/KM5pAcWp")
}

// MARK: - Reusable UI

/// Bölüm başlığı + kart gövdesi
struct SectionCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.arkBody(14).weight(.semibold))
                .foregroundStyle(DS.Color.subtext)
                .padding(.horizontal, 4)
            VStack(spacing: 0) { content }
                .padding(8)
                .background(DS.Color.card)
                .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: DS.Metric.radius).stroke(DS.Color.stroke, lineWidth: 1))
                .shadow(color: SwiftUI.Color(light: .black.opacity(0.05), dark: .black.opacity(0.3)), 
                       radius: DS.Metric.shadow, x: 0, y: 4)
        }
    }
}

/// İç satırlar arası ince ayırıcı (kart içi)
struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(DS.Color.stroke)
            .frame(height: 1)
            .padding(.horizontal, 8)
    }
}
/// Basit ikon + metin satırı
struct IconBulletRow: View {
    let icon: String
    let text: String
    var accentColor: Color = .gray

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .imageScale(.large)
                .foregroundStyle(accentColor)
            Text(text)
                .font(.arkBody())
                .foregroundStyle(DS.Color.text)
            Spacer()
        }
        .padding(12)
    }
}

/// Tıklanabilir satır (ikon + başlık + sağ ok)
struct ContactRow: View {
    let symbol: String
    let title: String
    var accentColor: Color = .gray
    var action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .imageScale(.large)
                    .foregroundStyle(accentColor)
                Text(title)
                    .font(.arkBody())
                    .foregroundStyle(DS.Color.text)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .foregroundStyle(accentColor.opacity(0.6))
            }
            .padding(12)
        }
        .buttonStyle(.plain)
    }
}

/// Açılır kart (Markdown destekli)
struct ExpandableCard: View {
    let title: String
    let markdown: String
    @State private var expanded = true
    var body: some View {
        SectionCard(title: title) {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 8) {
                    if let attributed = try? AttributedString(markdown: markdown) {
                        Text(attributed)
                            .font(.arkBody())
                            .foregroundStyle(DS.Color.text)
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 6)
                            .padding(.bottom, 6)
                    } else {
                        Text(markdown)
                            .font(.arkBody())
                            .foregroundStyle(DS.Color.text)
                            .padding(.horizontal, 6)
                            .padding(.bottom, 6)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: expanded ? "chevron.down.circle.fill" : "chevron.right.circle.fill")
                        .foregroundStyle(DS.Color.subtext)
                    Text(expanded ? "Hide" : "Show")
                        .font(.arkBody(13))
                        .foregroundStyle(DS.Color.subtext)
                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
            }
            .tint(DS.Color.text) // default accent yerine
            .padding(.vertical, 2)
        }
    }
}

/// Basit rozet bulutu (isteğe bağlı kullanılabilir)
struct TagCloud: View {
    let tags: [String]
    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption)
                    .foregroundStyle(DS.Color.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill(DS.Color.card)
                    )
                    .overlay(
                        Capsule().stroke(DS.Color.stroke, lineWidth: 1)
                    )
            }
        }
        .frame(height: 80)
    }
}

/// Basit flow layout
struct FlowLayout<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder var content: Content
    init(spacing: CGFloat = 8, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }
    var body: some View {
        GeometryReader { geo in
            var x: CGFloat = 0, y: CGFloat = 0
            ZStack(alignment: .topLeading) {
                content
                    .alignmentGuide(.leading) { d in
                        if (abs(x - d.width) > geo.size.width) { x = 0; y -= d.height + spacing }
                        let result = x
                        if d.width > geo.size.width { x = 0 } else { x -= d.width + spacing }
                        return result
                    }
                    .alignmentGuide(.top) { _ in y }
            }
        }
    }
}

// MARK: - Colorful Components

/// Gradient'li Primary Button
struct ColorfulPrimaryButton: ButtonStyle {
    let gradient: LinearGradient
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.arkBody(15).weight(.semibold))
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(gradient)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius, style: .continuous))
            .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
            .foregroundStyle(.white)
    }
}

/// Renkli Border'lı Secondary Button
struct ColorfulSecondaryButton: ButtonStyle {
    let color: Color
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.arkBody(15).weight(.semibold))
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(DS.Color.card)
            .overlay(
                RoundedRectangle(cornerRadius: DS.Metric.radius)
                    .stroke(color, lineWidth: 2)
            )
            .opacity(configuration.isPressed ? 0.85 : 1)
            .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius))
            .foregroundStyle(color)
    }
}

/// Renkli başlıklı section card
struct ColorfulSectionCard<Content: View>: View {
    let title: String
    let color: Color
    @ViewBuilder var content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.arkBody(16).weight(.bold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 4)
            }
            
            VStack(spacing: 0) { content }
                .padding(8)
                .background(DS.Color.card)
                .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Metric.radius)
                        .stroke(color.opacity(0.3), lineWidth: 1.5)
                )
                .shadow(color: color.opacity(0.15), radius: DS.Metric.shadow, x: 0, y: 4)
        }
    }
}

/// Renkli açılır kart
struct ColorfulExpandableCard: View {
    let title: String
    let markdown: String
    let color: Color
    @State private var expanded = true
    
    var body: some View {
        ColorfulSectionCard(title: title, color: color) {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 8) {
                    if let attributed = try? AttributedString(markdown: markdown) {
                        Text(attributed)
                            .font(.arkBody())
                            .foregroundStyle(DS.Color.text)
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 6)
                            .padding(.bottom, 6)
                    } else {
                        Text(markdown)
                            .font(.arkBody())
                            .foregroundStyle(DS.Color.text)
                            .padding(.horizontal, 6)
                            .padding(.bottom, 6)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: expanded ? "chevron.down.circle.fill" : "chevron.right.circle.fill")
                        .foregroundStyle(color)
                    Text(expanded ? localized("about_hide") : localized("about_show"))
                        .font(.arkBody(13))
                        .foregroundStyle(color)
                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
            }
            .tint(color)
            .padding(.vertical, 2)
        }
    }
}

// ThemeButton moved to SettingsView.swift

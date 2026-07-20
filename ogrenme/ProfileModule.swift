//
//  ProfileModule.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 4.09.2025.
//
import SwiftUI
import UIKit
import Foundation
import PhotosUI   // NEW
import CoreImage.CIFilterBuiltins

// MARK: - Interests
struct Interest: Identifiable, Hashable, Codable {
    let id: String      // stable key, e.g., "blockchain"
    let name: String
    let emoji: String
    var display: String { "\(emoji) \(name)" }
}

let INTERESTS_PRESET: [Interest] = [
    .init(id: "blockchain", name: "Blockchain", emoji: "⛓️"),
    .init(id: "ai",         name: "AI",         emoji: "🤖"),
    .init(id: "gaming",     name: "Gaming",     emoji: "🎮"),
    .init(id: "defi",       name: "DeFi",       emoji: "💸"),
    .init(id: "nft",        name: "NFTs",       emoji: "🖼️"),
    .init(id: "startups",   name: "Startups",   emoji: "🚀"),
    .init(id: "opensource", name: "Open Source",emoji: "👨‍💻"),
    .init(id: "mobile",     name: "Mobile",     emoji: "📱"),
    .init(id: "data",       name: "Data",       emoji: "📊")
]

// MARK: - Per-user profile storage
struct UserProfile: Codable {
    var name: String = ""
    var email: String = ""
    var note: String = ""
    var willAttend: Bool = true
    var interests: [String] = [] // interest IDs

    // NEW fields
    var imageData: Data? = nil
    var bio: String = ""
    var phone: String = ""
    var location: String = ""
    var linkLinkedIn: String = ""
    var linkGitHub: String = ""
    var linkDiscord: String = ""
}

enum ProfileStore {
    static func key(for user: String) -> String { "profile.user.\(user)" }

    static func load(user: String) -> UserProfile? {
        guard !user.isEmpty else { return nil }
        let key = key(for: user)
        if let data = UserDefaults.standard.data(forKey: key) {
            return try? JSONDecoder().decode(UserProfile.self, from: data)
        }
        return nil
    }

    static func save(_ profile: UserProfile, for user: String) {
        guard !user.isEmpty, let data = try? JSONEncoder().encode(profile) else { return }
        UserDefaults.standard.set(data, forKey: key(for: user))
    }

    // One-time migration from old global @AppStorage keys to per-user, if present
    static func migrateLegacyIfNeeded(for user: String) -> UserProfile? {
        guard !user.isEmpty else { return nil }
        // If per-user already exists, do nothing
        if let existing = load(user: user) { return existing }

        // Prevent migrating legacy globals for more than one user
        let alreadyMigrated = UserDefaults.standard.bool(forKey: "profile.legacyMigrated")
        guard !alreadyMigrated else { return nil }

        let name = UserDefaults.standard.string(forKey: "profile.name") ?? ""
        let email = UserDefaults.standard.string(forKey: "profile.email") ?? ""
        let note = UserDefaults.standard.string(forKey: "profile.note") ?? ""
        let willAttend = UserDefaults.standard.object(forKey: "profile.willAttend") as? Bool ?? true
        let interestsCSV = UserDefaults.standard.string(forKey: "profile.interests") ?? ""
        let interests = interestsCSV.split(separator: ",").map { String($0) }

        let hasAny = !(name.isEmpty && email.isEmpty && note.isEmpty && interests.isEmpty)
        guard hasAny else { return nil }

        let p = UserProfile(
            name: name,
            email: email,
            note: note,
            willAttend: willAttend,
            interests: interests
        )
        // legacy'den gelmediği için yeni alanlar default kalır
        save(p, for: user)
        UserDefaults.standard.set(true, forKey: "profile.legacyMigrated")
        return p
    }
}

// MARK: - Profile Views
// MARK: - Light card (Profile only) to match Events page
private struct ProfileLightCard<Content: View>: View {
    let compact: Bool
    let content: Content
    init(compact: Bool = false, @ViewBuilder _ c: () -> Content) {
        self.compact = compact
        self.content = c()
    }
    var body: some View {
        content
            .padding(compact ? 12 : DS.Metric.padding)
            .background(DS.Color.card)
            .overlay(RoundedRectangle(cornerRadius: DS.Metric.radius)
                        .stroke(DS.Color.stroke, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius, style: .continuous))
            .shadow(color: SwiftUI.Color(light: .black.opacity(0.05), dark: .black.opacity(0.3)), 
                   radius: DS.Metric.shadow, x: 0, y: 4)
    }
}

// MARK: - Profile-only readable input
private struct ProfileTextField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType? = nil
    var axis: Axis? = nil

    var body: some View {
        // Build the base field (single or multi-line)
        let base: some View = Group {
            if axis == .vertical {
                TextField("", text: $text, axis: .vertical)
                    .lineLimit(1...4)
            } else {
                TextField("", text: $text)
            }
        }

        return base
            .font(.system(size: 16, weight: .semibold))
            .textInputAutocapitalization(.never)
            .disableAutocorrection(true)
            .keyboardType(keyboard)
            .textContentType(contentType.map { .init($0) } ?? .none)
            .padding(14)
            .frame(minHeight: 44)
            .foregroundColor(DS.Color.text)
            .tint(DS.Color.accent1)
            .background(
                SwiftUI.Color(light: SwiftUI.Color(white: 0.95), dark: SwiftUI.Color(white: 0.18))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(DS.Color.stroke, lineWidth: 1)
            )
            .overlay(alignment: .leading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(DS.Color.subtext)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// Extracted to reduce SwiftUI type-checking complexity in the Interests grid
private struct InterestToggleChip: View {
    let interest: Interest
    @Binding var selected: Set<String>

    var body: some View {
        let isOn = selected.contains(interest.id)
        Button {
            if isOn { selected.remove(interest.id) } else { selected.insert(interest.id) }
        } label: {
            Text(interest.display)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .foregroundColor(isOn ? SwiftUI.Color(light: .white, dark: .black) : DS.Color.text)
                .background(
                    Capsule().fill(isOn ? DS.Color.accent1 : DS.Color.card)
                )
                .overlay(
                    Capsule().stroke(isOn ? DS.Color.accent1 : DS.Color.stroke, lineWidth: isOn ? 2 : 1)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Extracted sections to reduce type-checking complexity
private struct InfoSection: View {
    @Binding var name: String
    @Binding var email: String
    @Binding var willAttend: Bool
    @Binding var note: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "person.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(DS.Color.brandPurple)
                Text(localized("profile_basic_info"))
                    .font(.arkBody(16).weight(.bold))
                    .foregroundColor(DS.Color.text)
                Spacer()
            }
            
            VStack(spacing: 12) {
                ProfileTextField(placeholder: localized("profile_full_name_placeholder"), text: $name, contentType: .name)
                ProfileTextField(placeholder: localized("profile_email_placeholder"), text: $email, keyboard: .emailAddress, contentType: .emailAddress)
                ProfileTextField(placeholder: localized("profile_note_placeholder"), text: $note, axis: .vertical)
            }
        }
    }
}

private struct ContactSection: View {
    @Binding var phone: String
    @Binding var location: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "phone.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(DS.Color.brandOrange)
                Text(localized("profile_contact"))
                    .font(.arkBody(16).weight(.bold))
                    .foregroundColor(DS.Color.text)
                Spacer()
            }
            
            VStack(spacing: 12) {
                ProfileTextField(placeholder: localized("profile_phone_placeholder"), text: $phone, keyboard: .phonePad, contentType: .telephoneNumber)
                ProfileTextField(placeholder: localized("profile_location_placeholder"), text: $location, contentType: .fullStreetAddress)
            }
        }
    }
}

private struct SocialSection: View {
    @Binding var linkLinkedIn: String
    @Binding var linkGitHub: String
    @Binding var linkDiscord: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "link.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(DS.Color.brandPurple)
                Text(localized("profile_social_links"))
                    .font(.arkBody(16).weight(.bold))
                    .foregroundColor(DS.Color.text)
                Spacer()
            }
            
            VStack(spacing: 12) {
                ProfileTextField(placeholder: localized("profile_linkedin_placeholder"), text: $linkLinkedIn, keyboard: .URL, contentType: .URL)
                ProfileTextField(placeholder: localized("profile_github_placeholder"), text: $linkGitHub, keyboard: .URL, contentType: .URL)
                ProfileTextField(placeholder: localized("profile_discord_placeholder"), text: $linkDiscord)
            }
        }
    }
}

private struct BioSection: View {
    @Binding var bio: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(DS.Color.brandOrange)
                Text(localized("profile_bio"))
                    .font(.arkBody(16).weight(.bold))
                    .foregroundColor(DS.Color.text)
                Spacer()
            }
            
            ProfileTextField(placeholder: localized("profile_bio_placeholder"), text: $bio, axis: .vertical)
                .onChange(of: bio) { _, new in
                    if bio.count > 160 { bio = String(new.prefix(160)) }
                }
        }
    }
}

private struct InterestsSection: View {
    @Binding var selectedInterests: [String]
    let save: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "star.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Grad.brandGradient)
                Text(localized("profile_interests"))
                    .font(.arkBody(16).weight(.bold))
                    .foregroundColor(DS.Color.text)
                Spacer()
            }

            let columns = [GridItem(.adaptive(minimum: 120), spacing: 8)]
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(INTERESTS_PRESET) { interest in
                    InterestToggleChip(
                        interest: interest,
                        selected: Binding(
                            get: { Set(selectedInterests) },
                            set: { newSet in
                                // Preserve order: remove deselected, append newly selected at end
                                var updated = selectedInterests.filter { newSet.contains($0) }
                                for id in newSet where !updated.contains(id) {
                                    updated.append(id)
                                }
                                selectedInterests = updated
                                save()
                            }
                        )
                    )
                }
            }
        }
    }
}

private struct NotLoggedInView: View {
    var body: some View {
        ContentUnavailableView(
            localized("profile_not_logged_in"),
            systemImage: "person.crop.circle.badge.exclam",
            description: Text(localized("profile_login_prompt"))
        )
        .navigationTitle(localized("profile_title"))
        .navigationBarTitleDisplayMode(.inline)
        .tint(DS.Color.accent1)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarBackground(DS.Color.bg, for: .navigationBar)
    }
}


struct ProfileView: View {
    @AppStorage("session.user") private var currentUser: String = ""
    @EnvironmentObject var supa: SupabaseManager
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @Environment(\.colorScheme) var systemColorScheme

    // Local form state
    @State private var name: String = ""
    @State private var email: String = ""
    @State private var note: String = ""
    @State private var willAttend: Bool = true
    @State private var selectedInterests: [String] = []
    @State private var isEditing: Bool = false
    @State private var showSignOutConfirm: Bool = false

    // Photo & extras
    @State private var imageData: Data? = nil
    @State private var pickedItem: PhotosPickerItem? = nil

    // Bio + Contact + Socials
    @State private var bio: String = ""
    @State private var phone: String = ""
    @State private var location: String = ""
    @State private var linkLinkedIn: String = ""
    @State private var linkGitHub: String = ""
    @State private var linkDiscord: String = ""
    
    


    @State private var myEventRegistrations: [EventRegistration] = []
    @State private var eventTitles: [UUID: String] = [:]
    @State private var profilePoints: Int = 0

    // Break up large view tree to help the compiler
    @ViewBuilder
    private func profileMainContent() -> some View {
        ScrollView {
            VStack(spacing: 16) {
                // PREVIEW
                ProfileLightCard {
                    ProfileCard(
                        name: name,
                        email: email,
                        willAttend: willAttend,
                        note: note,
                        interests: selectedInterests,
                        imageData: imageData,
                        bio: bio,
                        phone: phone,
                        location: location,
                        linkLinkedIn: linkLinkedIn,
                        linkGitHub: linkGitHub,
                        linkDiscord: linkDiscord
                    )
                }

                if supa.isAuthenticated {
                    ProfileLightCard(compact: true) {
                        ProfilePointsCard(points: profilePoints)
                    }
                }

                // Etkinlik QR Kodlarım (katıldığı etkinlikler) — edit modunda gizle
                if supa.isAuthenticated && !myEventRegistrations.isEmpty && !isEditing {
                    ProfileLightCard {
                        EventQRCodesSection(
                            registrations: myEventRegistrations,
                            eventTitles: eventTitles
                        )
                    }
                }

                if isEditing {
                    // PHOTO PICKER
                    ProfileLightCard {
                        PhotosPicker(selection: $pickedItem, matching: .images, photoLibrary: .shared()) {
                            Label {
                                Text(localized("profile_change_photo"))
                                    .font(.arkBody(16).weight(.semibold))
                            } icon: {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 18, weight: .semibold))
                            }
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity)
                            .background(DS.Grad.brandGradient)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius, style: .continuous))
                            .shadow(color: DS.Color.brandOrange.opacity(0.3), radius: 8, x: 0, y: 4)
                        }
                        .onChange(of: pickedItem) { _, newItem in
                            guard let newItem else { return }
                            Task {
                                if let data = try? await newItem.loadTransferable(type: Data.self) {
                                    imageData = data
                                    saveProfile()
                                }
                            }
                        }
                    }

                    // INFO
                    ProfileLightCard {
                        InfoSection(name: $name, email: $email, willAttend: $willAttend, note: $note)
                    }
                    // CONTACT
                    ProfileLightCard {
                        ContactSection(phone: $phone, location: $location)
                    }
                    // SOCIAL
                    ProfileLightCard {
                        SocialSection(linkLinkedIn: $linkLinkedIn, linkGitHub: $linkGitHub, linkDiscord: $linkDiscord)
                    }
                    // BIO
                    ProfileLightCard {
                        BioSection(bio: $bio)
                    }

                    // INTERESTS
                    ProfileLightCard {
                        InterestsSection(selectedInterests: $selectedInterests, save: { saveProfile() })
                    }
                    // SIGN OUT (placed under Interests, not fixed)
                    ProfileLightCard {
                        Button {
                            showSignOutConfirm = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                Text(localized("profile_sign_out"))
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(DS.Color.danger)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Metric.radius, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: DS.Metric.radius).stroke(DS.Color.stroke, lineWidth: 1))
                            .shadow(color: Color.black.opacity(0.12), radius: 6, x: 0, y: 2)
                        }
                    }
                }
            }
            .padding(.horizontal, DS.Metric.padding)
            .padding(.top, 28)
            .padding(.bottom, 24)
            .zIndex(0)
        }
    }

    @ToolbarContentBuilder
    private func profileToolbar() -> some ToolbarContent {
        // Arkhaus logo and title (leading) — hidden while editing
        if !isEditing {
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
        // Leading: Cancel sadece edit modunda
        ToolbarItem(placement: .topBarLeading) {
            if isEditing {
                Button {
                    isEditing = false
                    loadProfile()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark")
                        Text(localized("profile_cancel"))
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(DS.Color.card)
                    .foregroundColor(DS.Color.text)
                    .overlay(Capsule().stroke(DS.Color.stroke, lineWidth: 1))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        // Trailing: Edit / Done + Reset (Sign out moved to bottom inset)
        ToolbarItemGroup(placement: .topBarTrailing) {
            if isEditing {
                Button {
                    Task {
                        await saveProfileAndSync()
                        isEditing = false
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                        Text(localized("profile_done"))
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(DS.Grad.brandGradient)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                    .shadow(color: DS.Color.brandPurple.opacity(0.3), radius: 6, x: 0, y: 3)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    isEditing = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "pencil")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(DS.Color.card)
                    .foregroundColor(DS.Color.text)
                    .overlay(Capsule().stroke(DS.Color.stroke, lineWidth: 1))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    var body: some View {
        NavigationStack {
            if currentUser.isEmpty {
                NotLoggedInView()
            } else {
                profileMainContent()
                    .background(DS.Color.bg)
                    .navigationTitle(localized("profile_title"))
                    .navigationBarTitleDisplayMode(.inline)
                    .tint(DS.Color.accent1)
                    .toolbarTitleDisplayMode(.inline)
                    .toolbarBackground(.visible, for: .navigationBar)
                    .toolbarBackground(DS.Color.bg, for: .navigationBar)
                    .toolbarColorScheme(colorSchemeForToolbar, for: .navigationBar)
                    .preferredColorScheme(preferredColorScheme)
                    .toolbar { profileToolbar() }
                    .alert(localized("profile_sign_out_confirm_title"), isPresented: $showSignOutConfirm) {
                        Button(localized("profile_sign_out_confirm_button"), role: .destructive) {
                            Task {
                                await supa.signOutAndClearState()
                                await MainActor.run {
                                    self.resetProfile()
                                }
                            }
                        }
                        Button(localized("profile_cancel"), role: .cancel) { }
                    } message: {
                        Text(localized("profile_sign_out_confirm_message"))
                    }
                    .task { await loadProfileFromSupabaseOrLocal() }
                    .onReceive(NotificationCenter.default.publisher(for: .arkhausPointsDidUpdate)) { _ in
                        Task { await refreshProfilePoints() }
                    }
                    .task(id: currentUser) {
                        if !currentUser.isEmpty {
                            await loadEventRegistrations()
                        } else {
                            myEventRegistrations = []
                            eventTitles = [:]
                        }
                    }
                    .onChange(of: currentUser) { oldValue, newValue in
                        if oldValue != newValue {
                            Task { await self.loadProfileFromSupabaseOrLocal() }
                        }
                    }
                    .onChange(of: name) { old, new in if old != new { saveProfile() } }
                    .onChange(of: email) { old, new in if old != new { saveProfile() } }
                    .onChange(of: note) { old, new in if old != new { saveProfile() } }
                    .onChange(of: phone) { old, new in if old != new { saveProfile() } }
                    .onChange(of: location) { old, new in if old != new { saveProfile() } }
                    .onChange(of: linkLinkedIn) { old, new in if old != new { saveProfile() } }
                    .onChange(of: linkGitHub) { old, new in if old != new { saveProfile() } }
                    .onChange(of: linkDiscord) { old, new in if old != new { saveProfile() } }
            }
        }
    }
    
    // MARK: - Color Scheme Helpers
    private var preferredColorScheme: ColorScheme? {
        switch userPreferredColorScheme {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
    
    private var colorSchemeForToolbar: ColorScheme {
        if let preferred = preferredColorScheme {
            return preferred
        }
        return systemColorScheme
    }

    // loadProfile(), saveProfile(), resetProfile() METODLARIN AYNEN KALACAK

    private func loadProfile() {
        guard !currentUser.isEmpty else { return }
        if let profile = ProfileStore.load(user: currentUser) ?? ProfileStore.migrateLegacyIfNeeded(for: currentUser) {
            name = profile.name
            email = profile.email
            note = profile.note
            willAttend = profile.willAttend
            selectedInterests = profile.interests

            // NEW
            imageData = profile.imageData
            bio = profile.bio
            phone = profile.phone
            location = profile.location
            linkLinkedIn = profile.linkLinkedIn
            linkGitHub = profile.linkGitHub
            linkDiscord = profile.linkDiscord
        } else {
            // Reset to defaults for a fresh user
            name = ""; email = ""; note = ""; willAttend = true; selectedInterests = []

            // NEW
            imageData = nil
            bio = ""
            phone = ""
            location = ""
            linkLinkedIn = ""
            linkGitHub = ""
            linkDiscord = ""
        }
    }

    private func saveProfile() {
        guard !currentUser.isEmpty else { return }
        let profile = UserProfile(
            name: name,
            email: email,
            note: note,
            willAttend: willAttend,
            interests: selectedInterests,
            imageData: imageData,     // NEW
            bio: bio,
            phone: phone,
            location: location,
            linkLinkedIn: linkLinkedIn,
            linkGitHub: linkGitHub,
            linkDiscord: linkDiscord
        )
        ProfileStore.save(profile, for: currentUser)
    }

    private func resetProfile() {
        // Clear ONLY in-memory fields; do NOT persist blank state to per-user storage.
        name = ""; email = ""; note = ""; willAttend = true; selectedInterests = []
        imageData = nil
        bio = ""
        phone = ""
        location = ""
        linkLinkedIn = ""
        linkGitHub = ""
        linkDiscord = ""
        myEventRegistrations = []
        eventTitles = [:]
        profilePoints = 0
    }

    // MARK: - Supabase sync helpers
    private func saveProfileAndSync() async {
        // 1) Always persist locally for offline
        saveProfile()

        // 2) Build socials and extras payloads
        var socialsDict: [String: String] = [:]
        if !linkLinkedIn.isEmpty { socialsDict["linkedin"] = linkLinkedIn }
        if !linkGitHub.isEmpty   { socialsDict["github"]   = linkGitHub }
        if !linkDiscord.isEmpty  { socialsDict["discord"]  = linkDiscord }

        let extrasDict: [String: Any] = [
            "note": note,
            "interests": selectedInterests
        ]

        // 3) Sync with Supabase
        do {
            try await supa.upsertMyProfile(
                username: nil,
                displayName: name.isEmpty ? nil : name,
                email: email.isEmpty ? nil : email,
                bio: bio.isEmpty ? nil : bio,
                avatarURL: nil,                    // hook up Storage later
                phone: phone.isEmpty ? nil : phone,
                location: location.isEmpty ? nil : location,
                socials: socialsDict.isEmpty ? nil : socialsDict,
                extras: extrasDict
            )
        } catch {
            print("Supabase upsert error:", error)
        }
    }

    private func loadProfileFromSupabaseOrLocal() async {
        // Try Supabase first (freshest)
        if let sp = try? await supa.fetchMyProfile(), supa.client.auth.currentUser != nil {
            await MainActor.run {
                // Map Supabase fields to local UI model
                self.name     = sp.display_name ?? ""
                self.email    = sp.email ?? ""
                self.profilePoints = sp.points ?? 0
                self.bio      = sp.bio ?? ""
                self.phone    = sp.phone ?? ""
                self.location = sp.location ?? ""
                if let socials = sp.socials {
                    self.linkLinkedIn = socials["linkedin"] ?? ""
                    self.linkGitHub   = socials["github"]   ?? ""
                    self.linkDiscord  = socials["discord"]  ?? ""
                }
                if let ex = sp.extras {
                    self.note = ex.note ?? ""
                    self.selectedInterests = ex.interests ?? []
                }
                // Persist mapped values to local per-user store for instant reloads
                self.saveProfile()
            }
        } else {
            // Do NOT overwrite local cache with blanks; just show existing cached profile if any.
            await MainActor.run {
                if ProfileStore.load(user: currentUser) != nil {
                    self.loadProfile()  // show cached copy
                }
                // If no cache exists, leave fields as-is (blank in-memory), await next successful fetch.
            }
        }
    }

    private func refreshProfilePoints() async {
        guard supa.client.auth.currentUser != nil else { return }
        if let sp = try? await supa.fetchMyProfile() {
            await MainActor.run {
                profilePoints = sp.points ?? 0
                supa.cacheProfileLocally(sp)
            }
        }
    }

    private func loadEventRegistrations() async {
        do {
            let regs = try await EventRegistrationService.myRegistrations()
            var titles: [UUID: String] = [:]
            if !regs.isEmpty {
                let eventIds = Set(regs.map { $0.eventId })
                struct EventRow: Decodable { let id: UUID; let title: String }
                let rows: [EventRow] = (try? await supa.client
                    .from("events")
                    .select("id,title")
                    .in("id", values: Array(eventIds))
                    .execute()
                    .value) ?? []
                for r in rows { titles[r.id] = r.title }
            }
            await MainActor.run {
                myEventRegistrations = regs
                eventTitles = titles
            }
        } catch {
            await MainActor.run { myEventRegistrations = [] }
        }
    }
}

// MARK: - ArkHaus puanı
private struct ProfilePointsCard: View {
    let points: Int

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle()
                    .fill(DS.Grad.brandGradient)
                    .frame(width: 36, height: 36)
                Image(systemName: "star.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(localized("profile_points_title"))
                        .font(.arkBody(13).weight(.semibold))
                        .foregroundStyle(DS.Color.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    Text("\(points)")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(DS.Color.text)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Text(localized("profile_points_footer"))
                    .font(.arkBody(10))
                    .foregroundStyle(DS.Color.subtext)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Etkinlik QR Kodlarım
private struct EventQRCodesSection: View {
    let registrations: [EventRegistration]
    let eventTitles: [UUID: String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "qrcode")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(DS.Color.brandOrange)
                Text(localized("events_my_qr_codes"))
                    .font(.arkBody(16).weight(.bold))
                    .foregroundColor(DS.Color.text)
                Spacer()
            }

            ForEach(registrations) { reg in
                let title = eventTitles[reg.eventId] ?? String(reg.eventId.uuidString.prefix(8))
                let statusColor: Color = reg.status == "approved" ? .green : (reg.status == "rejected" ? .red : DS.Color.brandOrange)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(DS.Color.text)
                            .lineLimit(1)
                        Spacer()
                        Text(localized("events_status_\(reg.status)"))
                            .font(.caption)
                            .foregroundColor(statusColor)
                    }
                    if let qrImage = QRCodeGenerator.generate(
                        from: EventRegistrationService.qrPayloadString(
                            eventId: reg.eventId,
                            userId: reg.userId,
                            qrToken: reg.qrToken
                        )
                    ) {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 120, height: 120)
                            .padding(8)
                            .background(DS.Color.card)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(DS.Color.stroke, lineWidth: 1))
                    }
                }
                .padding(12)
                .background(DS.Color.card.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.Color.stroke, lineWidth: 1))
            }
        }
    }
}

private struct SocialLinksRow: View {
    let linkLinkedIn: String
    let linkGitHub: String
    let linkDiscord: String

    var body: some View {
        HStack(spacing: 10) {
            if !linkLinkedIn.isEmpty, let url = URL(string: linkLinkedIn) {
                Link(destination: url) {
                    HStack(spacing: 5) {
                        Image(systemName: "link.circle.fill")
                            .foregroundColor(.blue)
                        Text(localized("profile_linkedin"))
                            .font(.caption.weight(.semibold))
                            .foregroundColor(DS.Color.text)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(DS.Color.card)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.blue.opacity(0.4), lineWidth: 1.5))
                }
            }
            if !linkGitHub.isEmpty, let url = URL(string: linkGitHub) {
                Link(destination: url) {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left.slash.chevron.right")
                            .foregroundColor(DS.Color.brandPurple)
                        Text(localized("profile_github"))
                            .font(.caption.weight(.semibold))
                            .foregroundColor(DS.Color.text)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(DS.Color.card)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(DS.Color.brandPurple.opacity(0.4), lineWidth: 1.5))
                }
            }
            if !linkDiscord.isEmpty {
                if let url = URL(string: linkDiscord) {
                    Link(destination: url) {
                        HStack(spacing: 5) {
                            Image(systemName: "bubble.left.and.exclamationmark.bubble.right.fill")
                                .foregroundColor(DS.Color.brandOrange)
                            Text(localized("profile_discord"))
                                .font(.caption.weight(.semibold))
                                .foregroundColor(DS.Color.text)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(DS.Color.card)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(DS.Color.brandOrange.opacity(0.4), lineWidth: 1.5))
                    }
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "bubble.left.and.exclamationmark.bubble.right.fill")
                            .foregroundColor(DS.Color.brandOrange)
                        Text(linkDiscord)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(DS.Color.text)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(DS.Color.card)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(DS.Color.brandOrange.opacity(0.4), lineWidth: 1.5))
                }
            }
        }
        .padding(.top, 4)
    }
}

private struct InterestChipsGrid: View {
    let interests: [String]

    var body: some View {
        // Preserve user selection order (no gaps, sequential)
        let map = Dictionary(uniqueKeysWithValues: INTERESTS_PRESET.map { ($0.id, $0) })
        let chosen = interests.compactMap { map[$0] }
        if chosen.isEmpty {
            Text(localized("profile_interests_prompt"))
                .font(.caption)
                .foregroundColor(DS.Color.subtext)
        } else {
            // Adaptive grid with smaller minimum width to reduce gaps
            let columns = [GridItem(.adaptive(minimum: 80), spacing: 8)]
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(Array(chosen.enumerated()), id: \.element.id) { index, it in
                    let chipColor = index % 2 == 0 ? DS.Color.brandPurple : DS.Color.brandOrange
                    
                    Text(it.display)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(chipColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(
                                SwiftUI.Color(light: SwiftUI.Color(white: 0.92), dark: SwiftUI.Color(white: 0.20))
                            )
                        )
                        .overlay(Capsule().stroke(chipColor.opacity(0.4), lineWidth: 1.5))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
        }
    }
}

struct ProfileCard: View {
    let name: String
    let email: String
    let willAttend: Bool
    let note: String
    let interests: [String]

    // NEW
    let imageData: Data?
    let bio: String
    let phone: String
    let location: String
    let linkLinkedIn: String
    let linkGitHub: String
    let linkDiscord: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                if let data = imageData, let uiImg = UIImage(data: data) {
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 84, height: 84)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 1))
                } else {
                    ZStack {
                        // subtle light backdrop to separate from dark card
                        Circle()
                            .fill(Color.white.opacity(0.08))
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 64))
                            .foregroundColor(DS.Color.subtext) // readable on dark
                    }
                    .frame(width: 84, height: 84)
                    .overlay(Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Group {
                        if name.isEmpty {
                            Text(localized("profile_your_name"))
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(DS.Color.subtext)
                        } else {
                            Text(name)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(DS.Grad.brandGradient)
                        }
                    }

                    Text(email.isEmpty ? localized("profile_default_email") : email)
                        .font(.callout.weight(.medium))
                        .foregroundColor(email.isEmpty ? DS.Color.subtext : DS.Color.brandPurple)

                    if !bio.isEmpty {
                        Text(bio)
                            .font(.callout)
                            .foregroundColor(DS.Color.text)
                            .lineLimit(3)
                    }
                }
                Spacer()
            }

            if !note.isEmpty {
                Text(note)
                    .font(.callout)
                    .foregroundColor(DS.Color.text)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(DS.Color.brandOrange.opacity(0.1))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(DS.Color.brandOrange.opacity(0.3), lineWidth: 1)
                    )
            }

            // Contact block
            if !phone.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "phone.fill")
                        .foregroundColor(DS.Color.brandOrange)
                    Text(phone)
                        .font(.callout.weight(.medium))
                        .foregroundColor(DS.Color.text)
                }
            }
            if !location.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.circle.fill")
                        .foregroundColor(DS.Color.brandPurple)
                    Text(location)
                        .font(.callout.weight(.medium))
                        .foregroundColor(DS.Color.text)
                }
            }

            SocialLinksRow(linkLinkedIn: linkLinkedIn, linkGitHub: linkGitHub, linkDiscord: linkDiscord)

            InterestChipsGrid(interests: interests)
        }
        .padding(.vertical, 20)
        .frame(minHeight: 240)
    }
}

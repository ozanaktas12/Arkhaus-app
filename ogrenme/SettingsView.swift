//
//  SettingsView.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 14.09.2025.
//

import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject var supabase: SupabaseManager
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @AppStorage("hapticFeedbackEnabled") private var hapticFeedbackEnabled: Bool = true
    @AppStorage("eventNotificationsEnabled") private var eventNotificationsEnabled: Bool = true
    @AppStorage("announcementNotificationsEnabled") private var announcementNotificationsEnabled: Bool = true
    @AppStorage("appLanguage") private var appLanguage: String = "tr" // "tr" or "en"
    @Environment(\.colorScheme) var systemColorScheme
    
    @State private var showSignOutAlert = false
    @State private var showClearCacheAlert = false
    @State private var showDeleteAccountAlert = false
    @State private var deleteAccountError: String?
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var cacheSize: String = "Calculating..."
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // APPEARANCE SECTION
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "circle.lefthalf.filled")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Grad.brandGradient)
                                Text(localized("settings_appearance"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }
                            
                            HStack(spacing: 12) {
                                ThemeButton(
                                    icon: "sun.max.fill",
                                    title: localized("settings_theme_light"),
                                    isSelected: userPreferredColorScheme == "light"
                                ) {
                                    userPreferredColorScheme = "light"
                                }
                                
                                ThemeButton(
                                    icon: "moon.fill",
                                    title: localized("settings_theme_dark"),
                                    isSelected: userPreferredColorScheme == "dark"
                                ) {
                                    userPreferredColorScheme = "dark"
                                }
                                
                                ThemeButton(
                                    icon: "circle.lefthalf.filled",
                                    title: localized("settings_theme_auto"),
                                    isSelected: userPreferredColorScheme == "system"
                                ) {
                                    userPreferredColorScheme = "system"
                                }
                            }
                        }
                    }
                    
                    // NOTIFICATIONS SECTION
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "bell.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Color.brandPurple)
                                Text(localized("settings_notifications"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }
                            
                            // Notification Status
                            HStack {
                                Text(localized("settings_notification_status"))
                                    .font(.arkBody(14))
                                    .foregroundStyle(DS.Color.subtext)
                                Spacer()
                                Text(notificationStatusText)
                                    .font(.arkBody(14).weight(.semibold))
                                    .foregroundStyle(notificationStatusColor)
                            }
                            .padding(.vertical, 4)
                            
                            if notificationStatus == .denied {
                                Button {
                                    if let url = URL(string: UIApplication.openSettingsURLString) {
                                        UIApplication.shared.open(url)
                                    }
                                } label: {
                                    HStack {
                                        Image(systemName: "gear")
                                        Text(localized("settings_open_settings"))
                                    }
                                    .font(.arkBody(14).weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(DS.Color.brandPurple)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                            
                            Divider()
                                .padding(.vertical, 4)
                            
                            // Event Notifications Toggle
                            Toggle(isOn: $eventNotificationsEnabled) {
                                HStack(spacing: 8) {
                                    Image(systemName: "calendar")
                                        .foregroundStyle(DS.Color.brandOrange)
                                    Text(localized("settings_event_notifications"))
                                        .font(.arkBody(15))
                                        .foregroundStyle(DS.Color.text)
                                }
                            }
                            .tint(DS.Color.brandPurple)
                            
                            // Announcement Notifications Toggle
                            Toggle(isOn: $announcementNotificationsEnabled) {
                                HStack(spacing: 8) {
                                    Image(systemName: "megaphone.fill")
                                        .foregroundStyle(DS.Color.brandPurple)
                                    Text(localized("settings_announcement_notifications"))
                                        .font(.arkBody(15))
                                        .foregroundStyle(DS.Color.text)
                                }
                            }
                            .tint(DS.Color.brandPurple)
                        }
                    }
                    
                    // LANGUAGE & REGION SECTION
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "globe")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Color.brandPurple)
                                Text(localized("settings_language_region"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }
                            
                            HStack(spacing: 12) {
                                LanguageButton(
                                    flag: "🇹🇷",
                                    title: "Türkçe",
                                    isSelected: appLanguage == "tr"
                                ) {
                                    appLanguage = "tr"
                                }
                                
                                LanguageButton(
                                    flag: "🇬🇧",
                                    title: "English",
                                    isSelected: appLanguage == "en"
                                ) {
                                    appLanguage = "en"
                                }
                            }
                        }
                    }
                    
                    // GAMES SECTION
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "gamecontroller.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(
                                        LinearGradient(
                                            colors: [.green, .mint],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                Text(localized("settings_games"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }
                            
                            Toggle(isOn: $hapticFeedbackEnabled) {
                                HStack(spacing: 8) {
                                    Image(systemName: "hand.tap.fill")
                                        .foregroundStyle(DS.Color.brandOrange)
                                    Text(localized("settings_haptic_feedback"))
                                        .font(.arkBody(15))
                                        .foregroundStyle(DS.Color.text)
                                }
                            }
                            .tint(DS.Color.brandOrange)
                        }
                    }
                    
                    // DATA & STORAGE SECTION
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "externaldrive.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Color.brandOrange)
                                Text(localized("settings_data_storage"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }
                            
                            // Cache Size
                            HStack {
                                Text(localized("settings_cache_size"))
                                    .font(.arkBody(14))
                                    .foregroundStyle(DS.Color.subtext)
                                Spacer()
                                Text(cacheSize)
                                    .font(.arkBody(14).weight(.semibold))
                                    .foregroundStyle(DS.Color.text)
                            }
                            .padding(.vertical, 4)
                            
                            Divider()
                                .padding(.vertical, 4)
                            
                            Button(role: .destructive) {
                                showClearCacheAlert = true
                            } label: {
                                HStack {
                                    Image(systemName: "trash.fill")
                                    Text(localized("settings_clear_all_cache"))
                                }
                                .font(.arkBody(15).weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(DS.Color.danger)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .shadow(color: DS.Color.danger.opacity(0.3), radius: 4, x: 0, y: 2)
                            }
                        }
                    }
                    
                    // ACCOUNT SECTION
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "person.circle.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Color.brandPurple)
                                Text(localized("settings_account"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }
                            
                            // Account Info
                            if let user = supabase.client.auth.currentUser {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(localized("settings_email"))
                                            .font(.arkBody(14))
                                            .foregroundStyle(DS.Color.subtext)
                                        Spacer()
                                        Text(user.email ?? "N/A")
                                            .font(.arkBody(14).weight(.medium))
                                            .foregroundStyle(DS.Color.text)
                                    }
                                    
                                    HStack {
                                        Text(localized("settings_user_id"))
                                            .font(.arkBody(14))
                                            .foregroundStyle(DS.Color.subtext)
                                        Spacer()
                                        Text(user.id.uuidString.prefix(8) + "...")
                                            .font(.arkBody(12).weight(.medium))
                                            .foregroundStyle(DS.Color.subtext)
                                    }
                                }
                                .padding(.vertical, 4)
                                
                                Divider()
                                    .padding(.vertical, 4)
                            }
                            
                            // Sign Out Button
                            Button(role: .destructive) {
                                showSignOutAlert = true
                            } label: {
                                HStack {
                                    Image(systemName: "arrow.right.square.fill")
                                    Text(localized("settings_sign_out"))
                                }
                                .font(.arkBody(15).weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(DS.Color.danger)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .shadow(color: DS.Color.danger.opacity(0.3), radius: 4, x: 0, y: 2)
                            }
                            
                            Divider()
                                .padding(.vertical, 4)
                            
                            // Delete Account Button
                            Button(role: .destructive) {
                                showDeleteAccountAlert = true
                            } label: {
                                HStack {
                                    Image(systemName: "trash.fill")
                                    Text(localized("settings_delete_account"))
                                }
                                .font(.arkBody(15).weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(DS.Color.danger.opacity(0.8))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(DS.Color.danger, lineWidth: 1.5)
                                )
                                .shadow(color: DS.Color.danger.opacity(0.2), radius: 4, x: 0, y: 2)
                            }
                        }
                    }
                    
                    // ABOUT APP SECTION
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "info.circle.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Color.brandPurple)
                                Text(localized("settings_about_app"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }
                            
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(localized("settings_version"))
                                        .font(.arkBody(14))
                                        .foregroundStyle(DS.Color.subtext)
                                    Spacer()
                                    Text(appVersion())
                                        .font(.arkBody(14).weight(.medium))
                                        .foregroundStyle(DS.Color.text)
                                }
                                
                                HStack {
                                    Text(localized("settings_build"))
                                        .font(.arkBody(14))
                                        .foregroundStyle(DS.Color.subtext)
                                    Spacer()
                                    Text(appBuild())
                                        .font(.arkBody(14).weight(.medium))
                                        .foregroundStyle(DS.Color.text)
                                }
                            }
                            .padding(.vertical, 4)
                            
                            Divider()
                                .padding(.vertical, 4)
                            
                            NavigationLink {
                                AboutView()
                            } label: {
                                HStack {
                                    Image(systemName: "info.circle")
                                        .foregroundStyle(DS.Color.brandPurple)
                                    Text(localized("about_arkhaus"))
                                        .font(.arkBody(15))
                                        .foregroundStyle(DS.Color.text)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(DS.Color.subtext)
                                }
                                .padding(.vertical, 8)
                            }
                        }
                    }
                }
                .padding(.horizontal, DS.Metric.padding)
                .padding(.top, 20)
                .padding(.bottom, 24)
            }
            .background(DS.Color.bg.ignoresSafeArea())
            .navigationTitle(localized("settings_title"))
            .navigationBarTitleDisplayMode(.inline)
            .tint(DS.Color.accent1)
            .toolbarColorScheme(colorSchemeForToolbar, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
            .preferredColorScheme(preferredColorScheme)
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
            .onAppear {
                checkNotificationStatus()
                calculateCacheSize()
            }
            .alert(localized("settings_alert_sign_out_title"), isPresented: $showSignOutAlert) {
                Button(localized("settings_alert_cancel"), role: .cancel) { }
                Button(localized("settings_alert_sign_out_button"), role: .destructive) {
                    Task {
                        try? await supabase.signOut()
                    }
                }
            } message: {
                Text(localized("settings_alert_sign_out_message"))
            }
            .alert(localized("settings_alert_clear_cache_title"), isPresented: $showClearCacheAlert) {
                Button(localized("settings_alert_cancel"), role: .cancel) { }
                Button(localized("settings_alert_clear"), role: .destructive) {
                    clearAllCache()
                }
            } message: {
                Text(localized("settings_alert_clear_cache_message"))
            }
            .alert(localized("settings_alert_delete_account_title"), isPresented: $showDeleteAccountAlert) {
                Button(localized("settings_alert_cancel"), role: .cancel) { }
                Button(localized("settings_alert_delete"), role: .destructive) {
                    Task {
                        do {
                            try await supabase.deleteAccount()
                        } catch {
                            await MainActor.run {
                                deleteAccountError = "Failed to delete account: \(error.localizedDescription)\n\nPlease contact support."
                            }
                            print("❌ Error deleting account: \(error)")
                        }
                    }
                }
            } message: {
                Text(localized("settings_alert_delete_account_message"))
            }
            .alert("Delete Account Error", isPresented: Binding(
                get: { deleteAccountError != nil },
                set: { if !$0 { deleteAccountError = nil } }
            )) {
                Button("OK", role: .cancel) { deleteAccountError = nil }
            } message: {
                Text(deleteAccountError ?? "Unknown error")
            }
        }
        .id(appLanguage) // 🔥 Dil değişince view'ı yeniden oluştur
    }
    
    // MARK: - Computed Properties
    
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
    
    private var notificationStatusText: String {
        switch notificationStatus {
        case .authorized: return localized("settings_notification_enabled")
        case .denied: return localized("settings_notification_disabled")
        case .notDetermined: return localized("settings_notification_not_set")
        case .provisional: return localized("settings_notification_provisional")
        case .ephemeral: return localized("settings_notification_ephemeral")
        @unknown default: return localized("settings_notification_unknown")
        }
    }
    
    private var notificationStatusColor: Color {
        switch notificationStatus {
        case .authorized: return .green
        case .denied: return .red
        default: return DS.Color.subtext
        }
    }
    
    // MARK: - Helper Functions
    
    private func appVersion() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"
    }
    
    private func appBuild() -> String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }
    
    private func checkNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.notificationStatus = settings.authorizationStatus
            }
        }
    }
    
    private func calculateCacheSize() {
        Task {
            var totalSize: Int64 = 0
            
            // Event covers cache
            if let coversDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("covers", isDirectory: true),
               let files = try? FileManager.default.contentsOfDirectory(at: coversDir, includingPropertiesForKeys: [.fileSizeKey]) {
                for file in files {
                    if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        totalSize += Int64(size)
                    }
                }
            }
            
            // Profile cache (UserDefaults)
            // News cache is in-memory, so we don't count it
            
            await MainActor.run {
                if totalSize < 1024 {
                    self.cacheSize = "\(totalSize) B"
                } else if totalSize < 1024 * 1024 {
                    self.cacheSize = String(format: "%.1f KB", Double(totalSize) / 1024.0)
                } else {
                    self.cacheSize = String(format: "%.1f MB", Double(totalSize) / (1024.0 * 1024.0))
                }
            }
        }
    }
    
    private func clearAllCache() {
        // Clear event covers cache
        if let coversDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("covers", isDirectory: true) {
            try? FileManager.default.removeItem(at: coversDir)
            try? FileManager.default.createDirectory(at: coversDir, withIntermediateDirectories: true)
        }
        
        // Clear profile cache
        UserDefaults.standard.removeObject(forKey: "cached.profile")
        
        // Update cache size display
        cacheSize = "0 B"
    }
}

// MARK: - Theme Button (reused from AboutView)
struct ThemeButton: View {
    let icon: String
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(isSelected ? DS.Color.bg : DS.Color.text)
                
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isSelected ? DS.Color.bg : DS.Color.text)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(isSelected ? DS.Color.accent1 : DS.Color.card)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? DS.Color.accent1 : DS.Color.stroke, lineWidth: isSelected ? 2 : 1)
            )
            .shadow(
                color: isSelected ? DS.Color.accent1.opacity(0.3) : .clear,
                radius: 8,
                x: 0,
                y: 4
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Language Button
struct LanguageButton: View {
    let flag: String
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Text(flag)
                    .font(.system(size: 32))
                
                Text(title)
                    .font(.arkBody(14).weight(.medium))
                    .foregroundStyle(isSelected ? DS.Color.bg : DS.Color.text)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(isSelected ? AnyShapeStyle(DS.Grad.brandGradient) : AnyShapeStyle(DS.Color.card))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.clear : DS.Color.stroke, lineWidth: isSelected ? 0 : 1)
            )
            .shadow(
                color: isSelected ? DS.Color.brandOrange.opacity(0.3) : .clear,
                radius: 8,
                x: 0,
                y: 4
            )
        }
        .buttonStyle(.plain)
    }
}


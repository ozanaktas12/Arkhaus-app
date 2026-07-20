//
//  ContentView.swift
//  MerhabaSwift
//
//  Created by Ozan Aktaş on 27.08.2025.
//

import SwiftUI
import GoogleSignIn
import GoogleSignInSwift
import MapKit
import CryptoKit
import Security
import AuthenticationServices

struct ContentView: View {
    @EnvironmentObject var supabase: SupabaseManager
    @AppStorage("session.user") private var currentUser: String = ""
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @AppStorage("appLanguage") private var appLanguage: String = "tr"
    @Environment(\.colorScheme) var systemColorScheme

    var body: some View {
        ZStack {
            DS.Color.bg.ignoresSafeArea()

            Group {
                if supabase.isAuthenticated {
                    TabView {
                        HomeView()
                            .tabItem { Label(localized("tab_home"), systemImage: "house.fill") }

                        EventsView()
                            .tabItem { Label(localized("tab_events"), systemImage: "calendar") }

                        ProfileView()
                            .tabItem { Label(localized("tab_profile"), systemImage: "person.crop.circle") }

                        SettingsView()
                            .tabItem { Label(localized("tab_settings"), systemImage: "gearshape.fill") }

                        AboutView()
                            .tabItem { Label(localized("tab_about"), systemImage: "info.circle") }
                        // Admin tab only for admins
                        if supabase.isAdmin {
                            AdminView()
                                .tabItem { Label(localized("tab_admin"), systemImage: "gearshape") }
                        }
                    }
                    .tint(DS.Color.accent1)
                    .background(
                        TabBarAccessor { tabController in
                            updateTabBarAppearance(for: tabController)
                        }
                    )
                    .onAppear {
                        // İlk görünümde ve authentication sonrası tab bar'ı güncelle
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            updateAllTabBars()
                        }
                    }
                    .onChange(of: supabase.isAuthenticated) { _, _ in
                        // Authentication state değiştiğinde tab bar'ı güncelle
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            updateAllTabBars()
                        }
                    }
                    .onChange(of: effectiveColorScheme) { _, _ in
                        updateAllTabBars()
                    }
                    .onChange(of: userPreferredColorScheme) { _, _ in
                        updateAllTabBars()
                    }
                    .pointsSessionTracking()
                } else {
                    SupabaseLoginView()
                }
            }
            .preferredColorScheme(preferredColorScheme)
            .onAppear {
                NotificationManager.shared.configureOnLaunch()
                // APNs'e geçince şu satırı açacağız:
                // NotificationManager.shared.registerForRemote()
                let url = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String
                let key = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String
                print("SUPABASE_URL =", url ?? "YOK")
                print("ANON_KEY (ilk 10) =", key?.prefix(10) ?? "YOK")

                // ✅ Kullanıcı session’ını anında doğrula
                if let uid = supabase.client.auth.currentUser?.id {
                    UserDefaults.standard.set(uid.uuidString, forKey: "session.user")
                    print("Active Supabase session for user:", uid.uuidString)

                    // ✅ Cache’ten varsa profil yükle
                    if let cached = supabase.loadCachedProfile() {
                        print("Loaded cached profile for:", cached.display_name ?? "N/A")
                    } else {
                        Task {
                            // ✅ Yoksa Supabase’ten çek ve cache’e yaz
                            if let prof = try? await supabase.fetchMyProfile() {
                                supabase.cacheProfileLocally(prof)
                                print("Fetched and cached remote profile for:", prof.display_name ?? "N/A")
                            }
                        }
                    }
                }
                Task { await supabase.refreshRole() }
            }
        }
        .environment(\.locale, Locale(identifier: appLanguage == "tr" ? "tr_TR" : "en_US"))
        .id(appLanguage) // 🔥 Dil değişince tüm view'ı yeniden oluştur
    }
    
    // MARK: - Color Scheme Helpers
    private var preferredColorScheme: ColorScheme? {
        switch userPreferredColorScheme {
        case "light": return .light
        case "dark": return .dark
        default: return nil // system default
        }
    }
    
    private var effectiveColorScheme: ColorScheme {
        if let preferred = preferredColorScheme {
            return preferred
        }
        return systemColorScheme
    }
    
    // MARK: - TabBar Appearance Update
    private func updateAllTabBars() {
        // Tüm window'lardaki TabBar'ları güncelle
        DispatchQueue.main.async {
            let isDark = effectiveColorScheme == .dark
            
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .forEach { window in
                    window.allSubviews.forEach { view in
                        if let tabBar = view as? UITabBar {
                            updateTabBar(tabBar, isDark: isDark)
                        }
                    }
                }
        }
    }
    
    private func updateTabBar(_ tabBar: UITabBar, isDark: Bool) {
        let appearance = createTabBarAppearance(isDark: isDark)
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        
        // Glassmorphism'i kaldır ama safe area'ya saygı göster
        // isTranslucent = true bırakıyoruz ki tab bar normal pozisyonunda kalsın
        tabBar.backgroundImage = UIImage()
        tabBar.shadowImage = UIImage()
        
        // Ekstra: tint color'ı da güncelle
        tabBar.tintColor = isDark ? .white : .black
        tabBar.unselectedItemTintColor = isDark ? UIColor.white.withAlphaComponent(0.6) : UIColor.black.withAlphaComponent(0.4)
    }
    
    private func updateTabBarAppearance(for tabController: UITabBarController?) {
        guard let tabBar = tabController?.tabBar else { return }
        let isDark = effectiveColorScheme == .dark
        updateTabBar(tabBar, isDark: isDark)
    }
    
    private func createTabBarAppearance(isDark: Bool) -> UITabBarAppearance {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        
        // Glassmorphism efektini tamamen kaldır
        appearance.backgroundEffect = nil
        
        // Arka plan rengi - tam opak
        appearance.backgroundColor = isDark ? UIColor.black : UIColor.white
        
        // Icon renkleri
        let selectedColor = isDark ? UIColor.white : UIColor.black
        let unselectedColor = isDark ? UIColor.white.withAlphaComponent(0.6) : UIColor.black.withAlphaComponent(0.4)
        
        // Her layout türü için ayarla
        [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance].forEach { layout in
            layout.selected.iconColor = selectedColor
            layout.selected.titleTextAttributes = [.foregroundColor: selectedColor]
            layout.normal.iconColor = unselectedColor
            layout.normal.titleTextAttributes = [.foregroundColor: unselectedColor]
        }
        
        // Blur/shadow kaldır
        appearance.shadowColor = .clear
        appearance.shadowImage = nil
        
        return appearance
    }
}

// MARK: - TabBar Accessor Helper
private struct TabBarAccessor: UIViewControllerRepresentable {
    let perform: (UITabBarController?) -> Void
    
    func makeUIViewController(context: Context) -> InvisibleViewController {
        InvisibleViewController(perform: perform)
    }
    
    func updateUIViewController(_ uiViewController: InvisibleViewController, context: Context) {
        uiViewController.perform = perform
        // Her update'te de tab bar'ı güncelle (Google Sign-In sonrası için)
        DispatchQueue.main.async {
            uiViewController.perform(uiViewController.tabBarController)
        }
    }
    
    class InvisibleViewController: UIViewController {
        var perform: (UITabBarController?) -> Void
        
        init(perform: @escaping (UITabBarController?) -> Void) {
            self.perform = perform
            super.init(nibName: nil, bundle: nil)
        }
        
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
        
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            perform(self.tabBarController)
        }
        
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            // View görünmeden önce de tab bar'ı güncelle
            perform(self.tabBarController)
        }
    }
}

// MARK: - UIView Extension
private extension UIView {
    var allSubviews: [UIView] {
        var subs = subviews
        for subview in subviews {
            subs.append(contentsOf: subview.allSubviews)
        }
        return subs
    }
}

// MARK: - Home
struct HomeView: View {
    @EnvironmentObject var supa: SupabaseManager
    @State private var showMiniGame = false
    @State private var showWordQuiz = false
    @StateObject private var announcements = AnnouncementsStore()
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @Environment(\.colorScheme) var systemColorScheme
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // HERO KART (TURUNCU-MOR GRADIENT)
                    ArkCard {
                        HStack(spacing: 16) {
                            Image("arkhausLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 72, height: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(DS.Grad.brandGradient, lineWidth: 3)
                                )
                                .shadow(color: DS.Color.brandOrange.opacity(0.3), radius: 10, x: 0, y: 4)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Arkhaus")
                                    .font(.arkTitle())
                                    .foregroundStyle(DS.Grad.brandGradient)
                                Text(localized("home_hero_subtitle"))
                                    .font(.arkBody())
                                    .foregroundStyle(DS.Color.brandPurple)
                                Text(localized("home_hero_description"))
                                    .font(.arkBody())
                                    .foregroundStyle(DS.Color.subtext)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                    }

                    // DUYURULAR (Dinamik - MOR)
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "megaphone.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Color.brandPurple)
                                Text(localized("home_latest_announcements"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }

                            AnnouncementsStrip(store: announcements, showAdminControls: supa.isAdmin)
                                .frame(minHeight: 140)
                        }
                        .padding(.vertical, 6)
                    }

                    // NEWS SECTION (TURUNCU)
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "newspaper.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Color.brandOrange)
                                Text(localized("home_community_news"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }
                            NavigationLink {
                                NewsView()
                            } label: {
                                HStack {
                                    Image(systemName: "arrow.right.circle.fill")
                                        .font(.title3)
                                    Text(localized("home_read_latest_news"))
                                        .font(.arkBody(16).weight(.semibold))
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(HomeGradientButton())
                        }
                    }

                    // HIZLI AKSİYONLAR (GRADIENT)
                    ArkCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(DS.Grad.brandGradient)
                                Text(localized("home_quick_actions"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }

                            HStack(spacing: 12) {
                                NavigationLink {
                                    EventsView()
                                } label: {
                                    Label(localized("home_explore_events"), systemImage: "calendar")
                                        .font(.arkBody(15).weight(.semibold))
                                }
                                .buttonStyle(HomeGradientButton())

                                NavigationLink {
                                    ProfileView()
                                } label: {
                                    Label(localized("home_update_profile"), systemImage: "person.text.rectangle")
                                        .font(.arkBody(15).weight(.semibold))
                                }
                                .buttonStyle(HomeSecondaryButton())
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
                                Text(localized("home_games"))
                                    .font(.arkBody(18).weight(.bold))
                                    .foregroundStyle(DS.Color.text)
                                Spacer()
                            }

                            VStack(spacing: 12) {
                                // Word Quiz (Categories)
                                Button {
                                    showWordQuiz = true
                                } label: {
                                    HStack {
                                        Image(systemName: "textformat.abc")
                                            .font(.title3)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Word Quiz")
                                                .font(.arkBody(16).weight(.semibold))
                                            Text("Blockchain · AI · Gaming · Startup · Finans")
                                                .font(.arkBody(12))
                                                .opacity(0.8)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.right.circle.fill")
                                            .font(.title3)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(
                                        LinearGradient(
                                            colors: [DS.Color.brandPurple.opacity(0.10), DS.Color.brandOrange.opacity(0.10)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(
                                                DS.Grad.brandGradient,
                                                lineWidth: 2
                                            )
                                    )
                                    .cornerRadius(12)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .disabled(showWordQuiz)
                                // Mini Game (Paddle)
                                Button {
                                    showMiniGame = true
                                } label: {
                                    HStack {
                                        Image(systemName: "circle.grid.cross.fill")
                                            .font(.title3)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(localized("home_paddle_game"))
                                                .font(.arkBody(16).weight(.semibold))
                                            Text(localized("home_paddle_game_subtitle"))
                                                .font(.arkBody(12))
                                                .opacity(0.8)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.right.circle.fill")
                                            .font(.title3)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(
                                        LinearGradient(
                                            colors: [.green.opacity(0.1), .mint.opacity(0.1)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(
                                                LinearGradient(
                                                    colors: [.green, .mint],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                ),
                                                lineWidth: 2
                                            )
                                    )
                                    .cornerRadius(12)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .disabled(showMiniGame)
                            }
                        }
                    }
                }
                .padding(.horizontal, DS.Metric.padding)
                .padding(.top, 20)
            }
            .background(DS.Color.bg)
            .navigationTitle(localized("home_title"))
            .toolbarTitleDisplayMode(.inline)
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
            .fullScreenCover(isPresented: $showMiniGame) {
                MiniGameView()
                    .background(DS.Color.bg)
                    .ignoresSafeArea()
                    .statusBarHidden(true)
            }
            .fullScreenCover(isPresented: $showWordQuiz) {
                WordGameRootView()
                    .background(DS.Color.bg)
                    .ignoresSafeArea()
                    .statusBarHidden(true)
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
}



// MARK: - Sign in with Apple (nonce helpers; GoTrue / Supabase örneğiyle uyumlu)
private func randomNonceForAppleSignIn(length: Int = 32) -> String {
    precondition(length > 0)
    var randomBytes = [UInt8](repeating: 0, count: length)
    let status = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
    if status != errSecSuccess {
        fatalError("SecRandomCopyBytes failed: \(status)")
    }
    let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
    return String(randomBytes.map { charset[Int($0) % charset.count] })
}

private func sha256HexForAppleNonce(_ input: String) -> String {
    let data = Data(input.utf8)
    let hashed = SHA256.hash(data: data)
    return hashed.map { String(format: "%02x", $0) }.joined()
}

/// Apple sheet iptal / simülatör hataları için kullanıcıya anlamlı mesaj (nil = mesaj gösterme).
private func messageForAppleAuthorizationFailure(_ error: Error) -> String? {
    let ns = error as NSError
    guard ns.domain == ASAuthorizationError.errorDomain else {
        let s = error.localizedDescription
        return s.isEmpty ? localized("auth_apple_error_unknown") : s
    }
    switch ns.code {
    case ASAuthorizationError.canceled.rawValue:
        return nil
    case ASAuthorizationError.unknown.rawValue, ASAuthorizationError.failed.rawValue:
#if targetEnvironment(simulator)
        return localized("auth_apple_simulator_hint")
#else
        return localized("auth_apple_error_unknown")
#endif
    default:
        let s = error.localizedDescription
        return s.isEmpty ? localized("auth_apple_error_unknown") : s
    }
}

// MARK: - Authentication
private enum AuthMode: String, CaseIterable, Identifiable {
    case login, signup
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .login: return "auth_mode_login"
        case .signup: return "auth_mode_signup"
        }
    }
}

struct AuthView: View {
    var onSuccess: () -> Void
    @AppStorage("session.user") private var currentUser: String = ""

    @State private var mode: AuthMode = .login
    @State private var username = ""
    @State private var password = ""
    @State private var message: String?
    @State private var isBusy = false

    var body: some View {
        NavigationStack {
            ZStack {
                DS.Color.bg.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        Text(localized("auth_arkhaus_access"))
                            .font(.arkTitle())
                            .foregroundStyle(DS.Color.text)
                            .padding(.top, 24)

                        ArkCard {
                            VStack(spacing: 14) {
                                Picker("Mode", selection: $mode) {
                                    ForEach(AuthMode.allCases) {
                                        Text(localized($0.titleKey)).tag($0)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .onAppear {
                                    setupSegmentedControlAppearance()
                                }

                                VStack(spacing: 12) {
                                    ArkTextField(placeholder: "Username", text: $username, contentType: .username)
                                    ArkSecureField(placeholder: "Password", text: $password, contentType: .password)
                                }

                                if let msg = message {
                                    Text(msg)
                                        .font(.arkBody(13))
                                        .foregroundStyle(.red)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }

                                Button {
                                    submit()
                                } label: {
                                    HStack {
                                        if isBusy {
                                            ProgressView().tint(SwiftUI.Color(light: .white, dark: .black))
                                        }
                                        Text(mode == .login ? localized("auth_login_submit") : localized("auth_create_account"))
                                    }
                                }
                                .buttonStyle(ArkPrimaryButton())
                                .disabled(username.isEmpty || password.isEmpty || isBusy)
                            }
                        }

                        Text(localized("auth_community_rules"))
                            .font(.arkBody(12))
                            .foregroundStyle(DS.Color.subtext)
                            .padding(.bottom, 8)
                    }
                    .padding(.horizontal, DS.Metric.padding)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle(localized("auth_nav_title"))
            .toolbarTitleDisplayMode(.inline)
            .tint(DS.Color.accent1)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
        }
    }
    
    private func setupSegmentedControlAppearance() {
        // Seçili segment - HER ZAMAN beyaz yazı + siyah arka plan
        UISegmentedControl.appearance().setTitleTextAttributes([
            .foregroundColor: UIColor.white,
            .font: UIFont.systemFont(ofSize: 15, weight: .bold)
        ], for: .selected)
        
        // Seçili olmayan - koyu gri yazı (her modda okunur)
        UISegmentedControl.appearance().setTitleTextAttributes([
            .foregroundColor: UIColor.secondaryLabel,
            .font: UIFont.systemFont(ofSize: 15, weight: .regular)
        ], for: .normal)
        
        // Seçili segment arka planı - HER ZAMAN siyah (beyaz yazıyla kontrast)
        UISegmentedControl.appearance().selectedSegmentTintColor = UIColor.black
        
        // Genel arka plan rengi (seçili olmayanlar için)
        UISegmentedControl.appearance().backgroundColor = UIColor.systemGray5
    }

    private func submit() {
        Task {
            isBusy = true
            defer { isBusy = false }

            switch mode {
            case .signup:
                let ok = Keychain.store(username: username, password: password)
                message = ok ? "Account created. You can now log in." : "Could not create account (maybe username exists)."
                if ok { mode = .login; password = "" }
            case .login:
                let ok = Keychain.verify(username: username, password: password)
                if ok {
                    message = nil
                    currentUser = username.lowercased()
                    onSuccess()
                } else {
                    message = "Invalid username or password."
                }
            }
        }
    }
}

// MARK: - Simple Keychain wrapper (hashes password with SHA256(username:password))
enum Keychain {
    private static let service = "com.ozanaktas.arkhaus"
    
    static func store(username: String, password: String) -> Bool {
        let account = username.lowercased()
        let hash = sha256("\(account):\(password)")
        // First try to see if exists
        if fetch(username: account) != nil {
            // already exists -> fail
            return false
        }
        let data = Data(hash.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }
    
    static func verify(username: String, password: String) -> Bool {
        let account = username.lowercased()
        guard let stored = fetch(username: account) else { return false }
        let attempt = sha256("\(account):\(password)")
        return stored == attempt
    }
    
    private static func fetch(username: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: username,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data,
              let str = String(data: data, encoding: .utf8) else { return nil }
        return str
    }
    
    private static func sha256(_ s: String) -> String {
        let digest = SHA256.hash(data: Data(s.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
    
}

// MARK: - Supabase Login (added without deleting existing AuthView/Keychain)
struct SupabaseLoginView: View {
    @EnvironmentObject var supa: SupabaseManager
    @State private var mode: AuthMode = .login
    @State private var email = ""
    @State private var username = ""
    @State private var password = ""
    @State private var message: String?
    @State private var isBusy = false
    @State private var appleNonce: String?
    @AppStorage("session.user") private var currentUser: String = ""
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @Environment(\.colorScheme) var systemColorScheme
    
    var body: some View {
        NavigationStack {
            ZStack {
                DS.Color.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        Text(localized("auth_arkhaus_access"))
                            .font(.arkTitle())
                            .foregroundStyle(DS.Color.text)
                            .padding(.top, 24)

                        ArkCard {
                            VStack(spacing: 14) {
                                Picker("Mode", selection: $mode) {
                                    ForEach(AuthMode.allCases) {
                                        Text(localized($0.titleKey)).tag($0)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .onAppear {
                                    setupSegmentedControlAppearance()
                                }

                                VStack(spacing: 12) {
                                    if mode == .signup {
                                        ArkTextField(placeholder: "Username", text: $username, contentType: .username)
                                    }
                                    ArkTextField(placeholder: "Email", text: $email, contentType: .emailAddress)
                                    ArkSecureField(placeholder: "Password", text: $password, contentType: .password)
                                }

                                if let msg = message {
                                    Text(msg)
                                        .font(.arkBody(13))
                                        .foregroundStyle(.red)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }

                                Button {
                                    submit()
                                } label: {
                                    HStack {
                                        if isBusy { 
                                            ProgressView().tint(SwiftUI.Color(light: .white, dark: .black))
                                        }
                                        Text(mode == .login ? localized("auth_login_submit") : localized("auth_create_account"))
                                    }
                                }
                                .buttonStyle(ArkPrimaryButton())
                                .disabled(email.isEmpty || password.isEmpty || (mode == .signup && username.isEmpty) || isBusy)

                                // --- OR divider
                                HStack {
                                    Rectangle()
                                        .fill(DS.Color.stroke)
                                        .frame(height: 1)
                                    Text(localized("auth_or_divider"))
                                        .font(.arkBody(12))
                                        .foregroundStyle(DS.Color.subtext)
                                    Rectangle()
                                        .fill(DS.Color.stroke)
                                        .frame(height: 1)
                                }
                                .padding(.vertical, 6)

                                SignInWithAppleButton(.signIn) { request in
                                    let raw = randomNonceForAppleSignIn()
                                    appleNonce = raw
                                    request.requestedScopes = [.fullName, .email]
                                    request.nonce = sha256HexForAppleNonce(raw)
                                } onCompletion: { result in
                                    switch result {
                                    case .success(let authorization):
                                        guard
                                            let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                                            let tokenData = credential.identityToken,
                                            let idToken = String(data: tokenData, encoding: .utf8),
                                            let nonce = appleNonce
                                        else {
                                            message = localized("auth_apple_token_error")
                                            return
                                        }
                                        Task {
                                            isBusy = true
                                            defer { isBusy = false }
                                            do {
                                                try await supa.signInWithApple(idToken: idToken, nonce: nonce)
                                                if let uid = supa.client.auth.currentUser?.id {
                                                    currentUser = uid.uuidString
                                                }
                                                if let full = credential.fullName {
                                                    let parts = [full.givenName, full.familyName].compactMap { $0 }
                                                    if !parts.isEmpty {
                                                        try? await supa.ensureMyProfile(
                                                            displayName: parts.joined(separator: " ")
                                                        )
                                                    }
                                                }
                                                message = nil
                                            } catch {
                                                message = error.localizedDescription
                                            }
                                        }
                                    case .failure(let error):
                                        message = messageForAppleAuthorizationFailure(error)
                                    }
                                }
                                .signInWithAppleButtonStyle(systemColorScheme == .dark ? .white : .black)
                                .frame(height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .disabled(isBusy)

                                GoogleSignInButton {
                                    signInWithGoogle()
                                }
                                .frame(height: 50)
                                .disabled(isBusy)
                            }
                        }

                        Text(localized("auth_community_rules"))
                            .font(.arkBody(12))
                            .foregroundStyle(DS.Color.subtext)
                            .padding(.bottom, 8)
                    }
                    .padding(.horizontal, DS.Metric.padding)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle(localized("auth_nav_title"))
            .toolbarTitleDisplayMode(.inline)
            .tint(DS.Color.accent1)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
            .preferredColorScheme(preferredColorScheme)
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
    
    private func setupSegmentedControlAppearance() {
        // Seçili segment - HER ZAMAN beyaz yazı (siyah bg üzerinde)
        UISegmentedControl.appearance().setTitleTextAttributes([
            .foregroundColor: UIColor.white,
            .font: UIFont.systemFont(ofSize: 15, weight: .bold)
        ], for: .selected)
        
        // Seçili olmayan - adaptif (light: siyah, dark: beyaz)
        UISegmentedControl.appearance().setTitleTextAttributes([
            .foregroundColor: UIColor.secondaryLabel,
            .font: UIFont.systemFont(ofSize: 15, weight: .regular)
        ], for: .normal)
        
        // Seçili segment arka planı - HER ZAMAN siyah
        UISegmentedControl.appearance().selectedSegmentTintColor = UIColor.black
        
        // Genel arka plan - adaptif
        UISegmentedControl.appearance().backgroundColor = UIColor.systemGray5
    }

    private func submit() {
        Task {
            isBusy = true
            defer { isBusy = false }
            do {
                switch mode {
                case .signup:
                    try await supa.signUp(email: email, password: password)
                    // If email confirmation is enabled, there may be no session yet. Try to sign in right away.
                    try? await supa.signIn(email: email, password: password)
                    // Ensure a profile row exists (insert if missing, update otherwise)
                    try? await supa.ensureMyProfile(username: username, displayName: username)
                    if let uid = supa.client.auth.currentUser?.id {
                        currentUser = uid.uuidString
                    }
                    message = "Account created. If email confirmation is required, please check your inbox."
                    mode = .login
                    password = ""
                case .login:
                    try await supa.signIn(email: email, password: password)
                    // Make sure profiles row exists for this user as well
                    try? await supa.ensureMyProfile()
                    if let uid = supa.client.auth.currentUser?.id {
                        currentUser = uid.uuidString
                    }
                    message = nil
                }
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func signInWithGoogle() {
        guard let root = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap({ $0.windows })
            .first(where: { $0.isKeyWindow })?.rootViewController else {
            message = "Could not find a window to present Google Sign-In."
            return
        }

        GIDSignIn.sharedInstance.signIn(withPresenting: root) { result, error in
            if let error = error {
                message = error.localizedDescription
                return
            }
            guard
                let result = result,
                let idToken = result.user.idToken?.tokenString
            else {
                message = "Could not obtain Google ID token."
                return
            }

            let accessToken = result.user.accessToken.tokenString

            Task {
                isBusy = true
                defer { isBusy = false }
                do {
                    try await supa.signInWithIdToken(idToken: idToken, accessToken: accessToken)
                    if let uid = supa.client.auth.currentUser?.id {
                        currentUser = uid.uuidString
                    }
                    message = nil
                } catch {
                    message = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - HOME PAGE BUTTON STYLES
struct HomeGradientButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.arkBody(16).weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(DS.Grad.brandGradient)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(
                color: DS.Color.brandOrange.opacity(configuration.isPressed ? 0.2 : 0.4),
                radius: configuration.isPressed ? 4 : 8,
                x: 0,
                y: configuration.isPressed ? 2 : 4
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct HomeSecondaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.arkBody(16).weight(.semibold))
            .foregroundStyle(DS.Grad.brandGradient)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(DS.Color.card)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(DS.Grad.brandGradient, lineWidth: 2)
            )
            .shadow(
                color: DS.Color.brandPurple.opacity(configuration.isPressed ? 0.1 : 0.2),
                radius: configuration.isPressed ? 2 : 4,
                x: 0,
                y: configuration.isPressed ? 1 : 2
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct HomeGameButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.arkBody(16).weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                LinearGradient(
                    colors: [.green, .mint],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(
                color: SwiftUI.Color.green.opacity(configuration.isPressed ? 0.2 : 0.4),
                radius: configuration.isPressed ? 4 : 8,
                x: 0,
                y: configuration.isPressed ? 2 : 4
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Root gate (keeps your ContentView untouched)
struct RootView: View {
    @EnvironmentObject var supabase: SupabaseManager
    var body: some View {
        Group {
            if supabase.isAuthenticated {
                ContentView()
            } else {
                SupabaseLoginView()
            }
        }
        .task {
            if let uid = SupabaseManager.shared.client.auth.currentUser?.id {
                UserDefaults.standard.set(uid.uuidString, forKey: "session.user")
            }
        }
    }
}

#Preview {
    RootView().environmentObject(SupabaseManager.shared)
}

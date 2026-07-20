//
//  SupabaseManager.swift
//  ogrenme
//
//  Rewritten against official supabase-swift docs (2025-10-01).
//  Source patterns:
//  - Initialize client: https://supabase.com/docs/reference/swift/initializing
//  - Retrieve session: https://supabase.com/docs/reference/swift/auth-getsession
//  - Listen to auth events (AsyncSequence): https://supabase.com/docs/reference/swift/auth-onauthstatechange
//  - Sign in with email/password: https://supabase.com/docs/reference/swift/auth-signinwithpassword
//

import Foundation
import Combine
import Supabase

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Config (Info.plist)
// Add these as String entries in your target’s Info.plist:
//  - SUPABASE_URL       → e.g. https://xyzcompany.supabase.co
//  - SUPABASE_ANON_KEY  → your public anon key
enum SupabaseConfig {
    static var url: URL {
        guard
            let urlString = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
            let url = URL(string: urlString)
        else {
            fatalError("Missing or invalid SUPABASE_URL in Info.plist")
        }
        return url
    }

    static var anonKey: String {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String else {
            fatalError("Missing SUPABASE_ANON_KEY in Info.plist")
        }
        return key
    }
}

// MARK: - Manager
@MainActor
final class SupabaseManager: ObservableObject {

    // Singleton
    static let shared = SupabaseManager()

    // Public surface
    let client: SupabaseClient

    /// Current auth session (nil if signed out). Subscribe in SwiftUI via `@EnvironmentObject`.
    @Published private(set) var session: Session?
    @Published private(set) var isAuthenticated: Bool = false
    @Published var currentRole: String = "user"
    var isAdmin: Bool { currentRole == "admin" }

    // Private
    private var cancellables = Set<AnyCancellable>()

    // Init
    private init() {
        // 1) Build the client (sync, no await) — docs: "Initializing"
        // emitLocalSessionAsInitialSession: supabase-swift uyarısı ve gelecek major sürüm davranışı
        self.client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(
                auth: SupabaseClientOptions.AuthOptions(
                    emitLocalSessionAsInitialSession: true
                )
            )
        )

        // 2) Seed current (cached) session without network — docs: "Retrieve a session"
        self.session = client.auth.currentSession
        self.isAuthenticated = (self.session != nil)
        // Seed REST consumers (Announcements/Polls) with access token & user id
        if let s = self.session {
            UserDefaults.standard.set(s.accessToken, forKey: "supabase_access_token")
            UserDefaults.standard.set(s.user.id.uuidString, forKey: "supabase_user_id")
        } else {
            UserDefaults.standard.removeObject(forKey: "supabase_access_token")
            UserDefaults.standard.removeObject(forKey: "supabase_user_id")
        }

        // 3) Listen for auth changes (AsyncSequence) — docs: "Listen to auth events"
        Task { [weak self] in
            guard let self else { return }
            for await (_, newSession) in self.client.auth.authStateChanges {
                await MainActor.run {
                    self.session = newSession
                    self.isAuthenticated = (newSession != nil)
                    // Keep REST consumers in sync with auth state
                    if let s = newSession {
                        UserDefaults.standard.set(s.accessToken, forKey: "supabase_access_token")
                        UserDefaults.standard.set(s.user.id.uuidString, forKey: "supabase_user_id")
                    } else {
                        UserDefaults.standard.removeObject(forKey: "supabase_access_token")
                        UserDefaults.standard.removeObject(forKey: "supabase_user_id")
                    }
                    if self.isAuthenticated { Task { await self.refreshRole() } } else { self.currentRole = "user" }
                }
            }
        }
    }

    /// Fetch current user's role from profiles and update `currentRole`.
    @MainActor
    func refreshRole() async {
        guard let uid = client.auth.currentUser?.id else { return }
        do {
            struct RoleRow: Decodable { let role: String? }
            let rows: [RoleRow] = try await client
                .from("profiles")
                .select("role")
                .eq("id", value: uid)
                .limit(1)
                .execute()
                .value
            if let role = rows.first?.role {
                self.currentRole = role
                #if DEBUG
                print("✅ fetched role:", role)
                #endif
            }
        } catch {
            #if DEBUG
            print("❌ refreshRole error: Status Code:", (error as? URLError)?.code.rawValue ?? "N/A")
            print("❌ refreshRole error:", error.localizedDescription)
            print("❌ Error type:", type(of: error))
            print("❌ Full error:", error)
            #endif
            // Hata durumunda varsayılan role'ü koru (zaten "user" olarak başlatıldı)
        }
    }

    // MARK: - Auth helpers (align with docs)

    /// Create a user with email/password.
    func signUp(email: String, password: String) async throws {
        _ = try await client.auth.signUp(
            email: email,
            password: password
        )
        await MainActor.run {
            self.session = client.auth.currentSession
            self.isAuthenticated = (self.session != nil)
            self.exportSessionToUserDefaults()
        }
    }

    /// Sign in a user with email/password.
    func signIn(email: String, password: String) async throws {
        _ = try await client.auth.signIn(
            email: email,
            password: password
        )
        await MainActor.run {
            self.session = client.auth.currentSession
            self.isAuthenticated = (self.session != nil)
            self.exportSessionToUserDefaults()
        }
    }

    /// Sign out current user.
    func signOut() async throws {
        try await client.auth.signOut()
        await MainActor.run {
            self.session = nil
            self.isAuthenticated = false
            self.exportSessionToUserDefaults() // clears tokens from UserDefaults
        }
        // session changes will be propagated by the authStateChanges stream
    }
}

// New convenience signOutAndClearState extension
extension SupabaseManager {
    /// Sign out and clear local state (use in UI to avoid stale profile data across accounts).
    func signOutAndClearState() async {
        try? await client.auth.signOut()
        await MainActor.run {
            self.session = nil
            self.isAuthenticated = false
            self.clearCachedProfile()
            UserDefaults.standard.removeObject(forKey: "supabase_access_token")
            UserDefaults.standard.removeObject(forKey: "supabase_user_id")
        }
    }
    
    /// Delete current user's account via Edge Function (removes profile + auth user).
    /// Requires an edge function `hyper-endpoint` with service_role on the backend.
    func deleteAccount() async throws {
        guard let session = client.auth.currentSession else {
            throw URLError(.userAuthenticationRequired)
        }
        
        #if DEBUG
        print("🗑️ Attempting to delete account for user: \(session.user.id)")
        #endif
        
        // Call edge function to delete auth user + profile
        _ = try await client.functions.invoke(
            "hyper-endpoint",
            options: FunctionInvokeOptions(
                headers: ["Authorization": "Bearer \(session.accessToken)"]
            )
        )
        
        #if DEBUG
        print("✅ Account deleted via edge function")
        #endif
        
        // Sign out locally (session is already invalidated server-side)
        try await client.auth.signOut()
        
        await MainActor.run {
            self.session = nil
            self.isAuthenticated = false
            self.clearCachedProfile()
            UserDefaults.standard.removeObject(forKey: "supabase_access_token")
            UserDefaults.standard.removeObject(forKey: "supabase_user_id")
            // Clear all user-specific data
            UserDefaults.standard.removeObject(forKey: "session.user")
        }
    }

    /// Export current session tokens to UserDefaults for REST-based modules.
    func exportSessionToUserDefaults() {
        if let s = client.auth.currentSession {
            UserDefaults.standard.set(s.accessToken, forKey: "supabase_access_token")
            UserDefaults.standard.set(s.user.id.uuidString, forKey: "supabase_user_id")
        } else {
            UserDefaults.standard.removeObject(forKey: "supabase_access_token")
            UserDefaults.standard.removeObject(forKey: "supabase_user_id")
        }
    }
}

// MARK: - Auth (OpenID Connect: Google)
extension SupabaseManager {
    /// Sign in using a Google OpenID Connect ID token (and optional access token).
    /// Call this from UI after GoogleSignIn returns tokens.
    func signInWithIdToken(idToken: String, accessToken: String?) async throws {
        let creds = OpenIDConnectCredentials(
            provider: .google,
            idToken: idToken,
            accessToken: accessToken,
            nonce: nil
        )

        _ = try await client.auth.signInWithIdToken(credentials: creds)

        await MainActor.run {
            self.isAuthenticated = true
            self.session = client.auth.currentSession
            exportSessionToUserDefaults()
        }

        // Optionally ensure a profile row exists for this user.
        try? await self.ensureMyProfile()
    }

    /// Sign in with Apple (native ID token + raw nonce; nonce must match SHA256 sent to `ASAuthorizationAppleIDRequest`).
    func signInWithApple(idToken: String, nonce: String) async throws {
        let creds = OpenIDConnectCredentials(
            provider: .apple,
            idToken: idToken,
            accessToken: nil,
            nonce: nonce
        )
        _ = try await client.auth.signInWithIdToken(credentials: creds)
        await MainActor.run {
            self.isAuthenticated = true
            self.session = client.auth.currentSession
            exportSessionToUserDefaults()
        }
        try? await ensureMyProfile()
    }
}

// MARK: - Profiles (DB) — minimal helpers
struct Profile: Codable, Identifiable {
    let id: UUID
    var username: String?
    var display_name: String?
    var email: String?
    var phone: String?
    var location: String?
    var avatar_url: String?
    var bio: String?
    var socials: [String: String]?
    var created_at: Date?
    var updated_at: Date?
    // Map JSONB extras (we decode only known keys; unknown keys are ignored)
    struct Extras: Codable {
        var note: String?
        var interests: [String]?
    }
    var extras: Extras?
    /// ArkHaus puanı (supabase_points_system.sql — `profiles.points`)
    var points: Int?
}

extension SupabaseManager {
    /// Ensure a profiles row exists for the current user. If it exists, update; if not, insert.
    /// Requires RLS policy that allows INSERT/UPDATE with id = auth.uid().
    func ensureMyProfile(username: String? = nil, displayName: String? = nil) async throws {
        guard let user = client.auth.currentSession?.user else { return }
        struct Row: Encodable {
            let id: UUID
            let username: String?
            let display_name: String?
        }
        let row = Row(id: user.id, username: username, display_name: displayName)
        _ = try await client
            .from("profiles")
            .upsert(row, onConflict: "id")
            .execute()
    }

    /// Upsert current user's profile (insert if missing, update otherwise).
    func upsertMyProfile(
        username: String? = nil,
        displayName: String? = nil,
        email: String? = nil,
        bio: String? = nil,
        avatarURL: String? = nil,
        phone: String? = nil,
        location: String? = nil,
        socials: [String: String]? = nil,
        extras: [String: Any]? = nil
    ) async throws {
        guard let uid = client.auth.currentUser?.id else { throw URLError(.userAuthenticationRequired) }
        // Encode extras dictionary (if provided) into a JSON string for jsonb
        let extrasData = extras.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: []) }
        let extrasJSON = extrasData.flatMap { String(data: $0, encoding: .utf8) }
        struct Row: Encodable {
            let id: UUID
            let username: String?
            let display_name: String?
            let email: String?
            let bio: String?
            let avatar_url: String?
            let phone: String?
            let location: String?
            let socials: [String: String]?
            let extras: String?
            let updated_at: String
        }
        let row = Row(
            id: uid,
            username: username,
            display_name: displayName,
            email: email,
            bio: bio,
            avatar_url: avatarURL,
            phone: phone,
            location: location,
            socials: socials,
            extras: extrasJSON,
            updated_at: ISO8601DateFormatter().string(from: Date())
        )
        _ = try await client
            .from("profiles")
            .upsert(row, onConflict: "id")
            .execute()
        // Refresh and cache the latest profile after upsert
        if let prof = try? await fetchMyProfile() {
            cacheProfileLocally(prof)
        }
    }

    /// Update current user's profile fields by id = auth.uid().
    func updateMyProfile(
        username: String? = nil,
        displayName: String? = nil,
        email: String? = nil,
        bio: String? = nil,
        avatarURL: String? = nil,
        phone: String? = nil,
        location: String? = nil,
        socials: [String: String]? = nil,
        extras: [String: Any]? = nil
    ) async throws {
        let extrasData = extras.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: []) }
        let extrasJSON = extrasData.flatMap { String(data: $0, encoding: .utf8) }
        struct Payload: Encodable {
            let username: String?
            let display_name: String?
            let email: String?
            let bio: String?
            let avatar_url: String?
            let phone: String?
            let location: String?
            let socials: [String: String]?
            let extras: String?
            let updated_at: String
        }
        let payload = Payload(
            username: username,
            display_name: displayName,
            email: email,
            bio: bio,
            avatar_url: avatarURL,
            phone: phone,
            location: location,
            socials: socials,
            extras: extrasJSON,
            updated_at: ISO8601DateFormatter().string(from: Date())
        )
        guard let uid = client.auth.currentUser?.id else { return }
        _ = try await client
            .from("profiles")
            .update(payload)
            .eq("id", value: uid)
            .execute()
        // Refresh and cache the latest profile after update
        if let prof = try? await fetchMyProfile() {
            cacheProfileLocally(prof)
        }
    }

    /// Convenience: fetch the current user's profile row (nil if not found).
    func fetchMyProfile() async throws -> Profile? {
        guard let uid = client.auth.currentUser?.id else { return nil }
        let rows: [Profile] = try await client
            .from("profiles")
            .select()
            .eq("id", value: uid)
            .limit(1)
            .execute()
            .value
        return rows.first
    }
}

// MARK: - Profile local cache (for instant UI)
extension SupabaseManager {
    func cacheProfileLocally(_ profile: Profile) {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: "cached.profile")
        }
    }

    func loadCachedProfile() -> Profile? {
        guard let data = UserDefaults.standard.data(forKey: "cached.profile"),
              let profile = try? JSONDecoder().decode(Profile.self, from: data) else { return nil }
        return profile
    }

    func clearCachedProfile() {
        UserDefaults.standard.removeObject(forKey: "cached.profile")
    }
}

// MARK: - Leaderboard (Word Game)
extension SupabaseManager {
    struct LeaderboardRow: Codable, Identifiable {
        let user_id: UUID
        let display_name: String?
        let best_score: Int
        let updated_at: Date?
        var id: UUID { user_id }
    }

    private struct LeaderboardUpsert: Encodable {
        let user_id: UUID
        let display_name: String
        let best_score: Int
        let updated_at: String
    }

    func upsertLeaderboard(bestScore: Int, displayName: String) async throws {
        guard let uid = client.auth.currentUser?.id else { throw URLError(.userAuthenticationRequired) }
        let payload = LeaderboardUpsert(
            user_id: uid,
            display_name: displayName,
            best_score: bestScore,
            updated_at: ISO8601DateFormatter().string(from: Date())
        )
        _ = try await client
            .from("leaderboard")
            .upsert(payload, onConflict: "user_id")
            .execute()
    }

    func fetchLeaderboard(limit: Int = 50) async throws -> [LeaderboardRow] {
        let response: PostgrestResponse<[LeaderboardRow]> = try await client
            .from("leaderboard")
            .select()
            .order("best_score", ascending: false)
            .order("updated_at", ascending: true)
            .limit(limit)
            .execute()
        return response.value
    }
}

// MARK: - Storage (Event Covers)
extension SupabaseManager {
    /// Public bucket name for event covers. Make sure this exists and is public.
    static let coversBucket = "event-covers"

    /// Upload an event cover image to Storage and return its public URL string.
    /// - Parameters:
    ///   - rawData: Original image data selected by the admin.
    ///   - preferMaxWidth: If the image is wider than this, it will be resized proportionally before upload.
    ///   - jpegQuality: JPEG compression quality (0.0 - 1.0). PNGs will be preserved if detected.
    /// - Returns: Public URL string to be stored in `events.cover_url`.
    @discardableResult
    func uploadEventCover(
        _ rawData: Data,
        preferMaxWidth: CGFloat = 1600,
        jpegQuality: CGFloat = 0.8
    ) async throws -> String {
        let prepared = resizeIfNeeded(rawData, maxWidth: preferMaxWidth, jpegQuality: jpegQuality)
        let (mime, ext) = detectMimeAndExt(for: prepared)
        let objectPath = "events/\(UUID().uuidString).\(ext)"

        try await client.storage
            .from(Self.coversBucket)
            .upload(objectPath, data: prepared, options: .init(contentType: mime, upsert: true))

        let publicURL = try client.storage
            .from(Self.coversBucket)
            .getPublicURL(path: objectPath)
            .absoluteString
        return publicURL
    }

    /// `.../object/public/event-covers/<object path>` içindeki nesne yolu (örn. `events/uuid.jpg`).
    /// Supabase Swift `getPublicURL` biçimi: `.../object/public/<bucket>/<path>` (host üzerinde `/storage/v1` öneki olabilir).
    func storageObjectPathFromPublicCoverURL(_ url: URL) -> String? {
        let bucket = Self.coversBucket
        let segments = url.path.split(separator: "/").map(String.init)
        for i in 0 ..< max(0, segments.count - 2) {
            if segments[i].lowercased() == "object",
               segments[i + 1].lowercased() == "public",
               segments[i + 2].caseInsensitiveCompare(bucket) == .orderedSame {
                let rest = segments.dropFirst(i + 3).joined(separator: "/")
                if !rest.isEmpty { return rest.removingPercentEncoding ?? rest }
            }
        }
        let s = url.absoluteString
        let markers = [
            "/storage/v1/object/public/\(bucket)/",
            "/object/public/\(bucket)/",
        ]
        for marker in markers {
            if let range = s.range(of: marker, options: .caseInsensitive) {
                var raw = String(s[range.upperBound...])
                if let q = raw.firstIndex(of: "?") { raw = String(raw[..<q]) }
                if let h = raw.firstIndex(of: "#") { raw = String(raw[..<h]) }
                let decoded = raw.removingPercentEncoding ?? raw
                if !decoded.isEmpty { return decoded }
            }
        }
        return nil
    }

    /// Önce herkese açık URL; başarısız veya boşsa (ör. bucket private) oturumla Storage indirme.
    func downloadEventCoverData(publicURL: URL) async throws -> Data {
        var req = URLRequest(url: publicURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        var sessionError: Error?
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            if (200 ... 299).contains(code), data.count >= 32 {
                return data
            }
        } catch {
            sessionError = error
        }
        guard let path = storageObjectPathFromPublicCoverURL(publicURL) else {
            let msg = sessionError?.localizedDescription ?? "URL is not a Supabase public cover link and direct download failed."
            throw NSError(domain: "EventCover", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return try await client.storage.from(Self.coversBucket).download(path: trimmed)
    }

    /// Delete an event cover by its public URL (best-effort; ignores errors).
    /// Use when you delete the event and want to optionally remove its cover from Storage.
    func deleteEventCoverIfPossible(publicURL: String) async {
        guard
            let url = URL(string: publicURL),
            let objectPath = storageObjectPathFromPublicCoverURL(url)
        else { return }
        do {
            try await client.storage
                .from(Self.coversBucket)
                .remove(paths: [objectPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))])
        } catch {
            #if DEBUG
            print("⚠️ deleteEventCoverIfPossible error:", error.localizedDescription)
            #endif
        }
    }

    // MARK: - Image helpers (local)
    /// Detect PNG/JPEG mime & extension quickly from file signature.
    private func detectMimeAndExt(for data: Data) -> (mime: String, ext: String) {
        if data.count >= 8 {
            let h = [UInt8](data.prefix(8))
            // PNG: 89 50 4E 47 0D 0A 1A 0A
            if h[0] == 0x89 && h[1] == 0x50 && h[2] == 0x4E && h[3] == 0x47 && h[4] == 0x0D && h[5] == 0x0A && h[6] == 0x1A && h[7] == 0x0A {
                return ("image/png", "png")
            }
        }
        if data.count >= 3 {
            let h3 = [UInt8](data.prefix(3))
            // JPG: FF D8 FF
            if h3[0] == 0xFF && h3[1] == 0xD8 && h3[2] == 0xFF {
                return ("image/jpeg", "jpg")
            }
        }
        return ("image/jpeg", "jpg")
    }

    /// Resize large images and compress to JPEG for bandwidth/storage efficiency.
    /// If the source decodes as an image but is already small, it is just recompressed.
    private func resizeIfNeeded(_ data: Data, maxWidth: CGFloat, jpegQuality: CGFloat) -> Data {
        #if canImport(UIKit)
        guard let img = UIImage(data: data) else { return data }
        let w = img.size.width
        if w <= maxWidth {
            return img.jpegData(compressionQuality: jpegQuality) ?? data
        }
        let scale = maxWidth / w
        let size = CGSize(width: maxWidth, height: img.size.height * scale)
        UIGraphicsBeginImageContextWithOptions(size, true, 1.0)
        img.draw(in: CGRect(origin: .zero, size: size))
        let out = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return out?.jpegData(compressionQuality: jpegQuality) ?? data
        #else
        return data
        #endif
    }
}

// MARK: - Auth headers for REST consumers
extension SupabaseManager {
    /// Current access token (prefer live session; else UserDefaults fallback)
    var accessTokenString: String? {
        if let t = client.auth.currentSession?.accessToken { return t }
        return UserDefaults.standard.string(forKey: "supabase_access_token")
    }

    /// Build standard REST headers (Bearer + apikey). Returns nil if not signed in.
    func makeAuthHeaders(profile: String = "public") -> [String: String]? {
        guard let token = accessTokenString else { return nil }
        return [
            "Authorization": "Bearer \(token)",
            "apikey": SupabaseConfig.anonKey,
            "Content-Type": "application/json",
            "Content-Profile": profile   // POST/PATCH
            // "Accept-Profile": profile  // For GET requests if needed
        ]
    }

    /// Quick debug: check which user the server sees for this token
    /// Requires a SQL function on the server:
    ///   create or replace function public.whoami()
    ///   returns uuid language sql stable security definer
    ///   as $$ select auth.uid(); $$;
    func whoAmI() async -> String {
        guard
            let url = URL(string: "\(SupabaseConfig.url)/rest/v1/rpc/whoami"),
            let token = accessTokenString
        else { return "no url/token" }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("public", forHTTPHeaderField: "Content-Profile")
        req.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? -1
            return "status=\(status) body=\(String(data: data, encoding: .utf8) ?? "nil")"
        } catch {
            return "error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Poll votes via supabase-swift (recommended)
extension SupabaseManager {
    private struct VoteInsert: Encodable {
        let announcement_id: UUID
        let option_index: Int
    }
    private struct VoteUpdate: Encodable {
        let option_index: Int
    }

    /// Insert (vote). RLS: INSERT allowed if auth.uid() present; trigger sets user_id.
    func insertVote(announcementID: UUID, optionIndex: Int) async throws -> Void {
        guard client.auth.currentSession != nil else { throw URLError(.userAuthenticationRequired) }
        let payload = VoteInsert(announcement_id: announcementID, option_index: optionIndex)
        _ = try await client
            .from("poll_votes")
            .insert(payload, returning: .minimal) // Prefer: return=minimal
            .execute()
    }

    /// Update existing vote for this announcement (change option).
    func updateVote(announcementID: UUID, optionIndex: Int) async throws -> Void {
        guard let uid = client.auth.currentSession?.user.id else { throw URLError(.userAuthenticationRequired) }
        let payload = VoteUpdate(option_index: optionIndex)
        _ = try await client
            .from("poll_votes")
            .update(payload)
            .eq("announcement_id", value: announcementID)
            .eq("user_id", value: uid)
            .execute()
    }
}

// MARK: - Usage in SwiftUI (example)
/*
 @main
 struct AppMain: App {
     @StateObject private var supabase = SupabaseManager.shared

     var body: some Scene {
         WindowGroup {
             ContentView()
                 .environmentObject(supabase)
         }
     }
 }

 struct ContentView: View {
     @EnvironmentObject var supabase: SupabaseManager

     var body: some View {
         VStack(spacing: 12) {
             if supabase.isAuthenticated {
                 Text("Signed in")
             } else {
                 Text("Signed out")
             }
         }
     }
 }
*/

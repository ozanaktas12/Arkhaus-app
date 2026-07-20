//
//  AnnouncementsModule.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 30.10.2025.
//


import SwiftUI
import Foundation

// DEBUG: reflect exactly what's on the server (avoid local cache masking issues)
private let SERVER_FIRST_DEBUG = true

extension Notification.Name {
    static let announcementsShouldRefresh = Notification.Name("announcementsShouldRefresh")
}

// MARK: - Types
enum AnnouncementType: String, Codable {
    case standard
    case poll
}

// MARK: - Model
struct Announcement: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var summary: String?
    var link: URL?
    var imageData: Data?
    var createdAt: Date
    var type: AnnouncementType = .standard
    var pollOptions: [String]? = nil
    var remotePollId: String? = nil

    init(id: UUID = UUID(),
         title: String,
         summary: String? = nil,
         link: URL? = nil,
         imageData: Data? = nil,
         createdAt: Date = Date(),
         type: AnnouncementType = .standard,
         pollOptions: [String]? = nil,
         remotePollId: String? = nil) {
        self.id = id
        self.title = title
        self.summary = summary
        self.link = link
        self.imageData = imageData
        self.createdAt = createdAt
        self.type = type
        self.pollOptions = pollOptions
        self.remotePollId = remotePollId
    }
}

// MARK: - Store (şimdilik UserDefaults; sonra Supabase’e çevireceğiz)
@MainActor
final class AnnouncementsStore: ObservableObject {
    private let storageKey = "arkhaus.announcements.v1"

    @Published var items: [Announcement] = []

    init() { load() }

    func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([Announcement].self, from: data) {
            items = decoded.sorted { $0.createdAt > $1.createdAt }
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func add(_ a: Announcement) {
        items.insert(a, at: 0)
        save()
    }

    func remove(_ id: UUID) {
        if let i = items.firstIndex(where: { $0.id == id }) {
            items.remove(at: i)
            save()
        }
    }
}

// MARK: - Supabase REST (Announcements + Polls)
enum SupaEnv {
    static var baseURL: String? { Bundle.main.infoDictionary?["SUPABASE_URL"] as? String }
    static var anonKey: String? { Bundle.main.infoDictionary?["SUPABASE_ANON_KEY"] as? String }
    static var accessToken: String? { UserDefaults.standard.string(forKey: "supabase_access_token") }
}

struct SupaAnnouncementsService {
    struct AnnRow: Decodable {
        let id: String
        let kind: String
        let title: String
        let summary: String?
        let options: [String]?
        let created_at: String
    }

    // Decode common PostgREST error shape for clearer alerts
    private static func decodePostgRESTError(_ data: Data) -> String {
        struct Err: Decodable { let message: String?; let details: String?; let hint: String? }
        if let e = try? JSONDecoder().decode(Err.self, from: data) {
            var parts: [String] = []
            if let m = e.message, !m.isEmpty { parts.append(m) }
            if let d = e.details, !d.isEmpty { parts.append(d) }
            if let h = e.hint, !h.isEmpty { parts.append("hint: " + h) }
            if !parts.isEmpty { return parts.joined(separator: " | ") }
        }
        return String(data: data, encoding: .utf8) ?? "(empty body)"
    }

    static func fetchAll() async throws -> [Announcement] {
        guard let base = SupaEnv.baseURL,
              let anon = SupaEnv.anonKey,
              let url = URL(string: "\(base)/rest/v1/announcements?select=id,kind,title,summary,options,created_at&order=created_at.desc") else {
            return []
        }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(anon, forHTTPHeaderField: "apikey")
        req.setValue("public", forHTTPHeaderField: "Accept-Profile")
        if let token = SupaEnv.accessToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
        let rows = try JSONDecoder().decode([AnnRow].self, from: data)

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return rows.compactMap { r in
            let created = iso.date(from: r.created_at) ?? Date()
            // Use server id for remote actions; keep local UUID for UI by deriving from server id for stability
            let localId = UUID(uuidString: r.id) ?? UUID()
            let type: AnnouncementType = (r.kind == "poll") ? .poll : .standard
            return Announcement(
                id: localId,
                title: r.title,
                summary: r.summary,
                createdAt: created,
                type: type,
                pollOptions: r.options,
                // store server announcement id in remotePollId field for remote ops
                remotePollId: r.id
            )
        }
    }

    static func createAnnouncement(title: String, summary: String?, kind: AnnouncementType, options: [String]?) async throws -> String {
        guard let token = SupaEnv.accessToken else {
            throw NSError(domain: "SupaAnnouncementsService",
                          code: 401,
                          userInfo: [NSLocalizedDescriptionKey: "Giriş yapılmadan Supabase'e yazılamaz. Lütfen hesabınızla giriş yapın."])
        }
        guard let base = SupaEnv.baseURL,
              let anon = SupaEnv.anonKey,
              let url = URL(string: "\(base)/rest/v1/announcements") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(anon, forHTTPHeaderField: "apikey")
        req.setValue("return=representation", forHTTPHeaderField: "Prefer")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("public", forHTTPHeaderField: "Content-Profile")
        let resolvedKind = (kind == .poll ? "poll" : "standard")
        var body: [String: Any] = [
            "kind": resolvedKind,
            "title": title
        ]
        if let summary = summary { body["summary"] = summary }
        if let options = options, !options.isEmpty { body["options"] = options }
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        #if DEBUG
        print("POST /announcements body:", String(data: req.httpBody ?? Data(), encoding: .utf8) ?? "nil")
        #endif
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let body = decodePostgRESTError(data)
            throw NSError(domain: "SupaAnnouncementsService", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "createAnnouncement failed (\(http.statusCode)): \(body)"])
        }
        struct CreatedRow: Decodable { let id: String }
        if let created = try? JSONDecoder().decode([CreatedRow].self, from: data), let first = created.first {
            return first.id
        }
        throw NSError(domain: "SupaAnnouncementsService",
                      code: -2,
                      userInfo: [NSLocalizedDescriptionKey: "Sunucu yeni duyuruyu geri döndürmedi (Prefer=representation). Lütfen tekrar deneyin."])
    }

    static func deleteAnnouncement(id: String) async throws {
        guard let token = SupaEnv.accessToken else {
            throw NSError(domain: "SupaAnnouncementsService",
                          code: 401,
                          userInfo: [NSLocalizedDescriptionKey: "Silmek için oturum gerekiyor. Lütfen giriş yapın."])
        }
        guard let base = SupaEnv.baseURL,
              let anon = SupaEnv.anonKey,
              let url = URL(string: "\(base)/rest/v1/announcements?id=eq.\(id)") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(anon, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("public", forHTTPHeaderField: "Content-Profile")

        let (_, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw NSError(domain: "SupaAnnouncementsService", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Sunucuda silme başarısız (\(http.statusCode))"])
        }
    }
}

extension AnnouncementsStore {
    func refreshFromRemote() async {
        do {
            let remote = try await SupaAnnouncementsService.fetchAll()
            if SERVER_FIRST_DEBUG {
                self.items = remote
            } else {
                if !remote.isEmpty {
                    self.items = remote
                }
            }
            // Remote veriyi UserDefaults'a kaydet — bir sonraki açılışta
            // ağ beklenmeden anında gösterilsin.
            self.save()
        } catch {
            // Hata durumunda yerel cache korunur
        }
    }
}

// MARK: - View: Şerit
struct AnnouncementsStrip: View {
    @ObservedObject var store: AnnouncementsStore
    var showAdminControls: Bool = false

    @State private var showAddSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(localized("home_announcements_title"))
                    .font(.arkBody(14).weight(.semibold))
                    .foregroundStyle(DS.Color.subtext)
                Spacer()
                if showAdminControls {
                    Button {
                        showAddSheet = true
                    } label: {
                        Label(localized("home_announcements_add"), systemImage: "plus.circle")
                    }
                    .buttonStyle(.bordered)
                }
            }

            if store.items.isEmpty {
                Text(localized("home_announcements_empty"))
                    .font(.arkBody())
                    .foregroundStyle(DS.Color.subtext)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(store.items) { a in
                            AnnouncementCard(a: a, showDelete: showAdminControls) { store.remove(a.id) }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddAnnouncementSheet { new in store.add(new) }
                .environmentObject(SupabaseManager.shared)
        }
        .task { await store.refreshFromRemote() }
        .onReceive(NotificationCenter.default.publisher(for: .announcementsShouldRefresh)) { _ in
            Task { await store.refreshFromRemote() }
        }
    }
}

// MARK: - View: Kart
private struct AnnouncementCard: View {
    let a: Announcement
    var showDelete: Bool = false
    var onDelete: () -> Void

    @State private var showDetail = false
    @State private var askDelete = false
    @StateObject private var pollVM = PollViewModel()

    var body: some View {
        // Main content
        VStack(alignment: .leading, spacing: 8) {
            // Tıklanınca detay açılan metin alanı
            VStack(alignment: .leading, spacing: 6) {
                Text(a.title)
                    .font(.arkBody(16).weight(.semibold))
                    .foregroundStyle(DS.Color.text)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 8) // üstten biraz boşluk
                    .padding(.trailing, showDelete ? 36 : 0) // çöp kutusu için sağdan boşluk

                if a.type == .poll, let opts = a.pollOptions, !opts.isEmpty {
                    // Kartta compact görünüm - sadece ilk 2 seçenek
                    PollBlockCompact(announcement: a, options: opts, vm: pollVM, maxOptions: 2)
                    
                    // "Tümünü Gör" işareti
                    if opts.count > 2 {
                        HStack {
                            Text("Tümünü görmek için dokun")
                                .font(.arkBody(10))
                                .foregroundStyle(DS.Color.subtext.opacity(0.7))
                            Spacer()
                            Image(systemName: "chevron.right.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(DS.Grad.brandGradient)
                        }
                        .padding(.top, 2)
                    }
                } else if let summary = a.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.arkBody(13))
                        .foregroundStyle(DS.Color.subtext)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                showDetail = true  // Poll da duyuru da detay açar
            }

            Spacer(minLength: 0)
        }
        .task(id: a.id) {
            guard a.type == .poll else { return }
            pollVM.configure(announcement: a)
            pollVM.load()
        }
        .padding(10)
        .frame(width: 240, height: 160, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(DS.Color.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(DS.Color.stroke, lineWidth: 1)
        )
        // Delete button pinned to the absolute top-right corner
        .overlay(alignment: .topTrailing) {
            if showDelete {
                Button(role: .destructive) {
                    askDelete = true
                } label: {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(8)
                        .background(
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [.red, .pink],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                        .foregroundStyle(.white)
                        .shadow(color: SwiftUI.Color.red.opacity(0.4), radius: 4, x: 0, y: 2)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
                .padding(.trailing, 6)
                .confirmationDialog("Bu duyuruyu silmek istiyor musun?", isPresented: $askDelete) {
                    Button("Sil", role: .destructive) {
                        Task {
                            if let serverId = a.remotePollId, !serverId.isEmpty {
                                do {
                                    try await SupaAnnouncementsService.deleteAnnouncement(id: serverId)
                                } catch {
                                    // Optional: surface error
                                }
                            }
                            onDelete()
                            NotificationCenter.default.post(name: .announcementsShouldRefresh, object: nil)
                        }
                    }
                    Button("İptal", role: .cancel) {}
                }
            }
        }
        .shadow(color: SwiftUI.Color(light: .black.opacity(0.05), dark: .black.opacity(0.3)), 
               radius: DS.Metric.shadow, x: 0, y: 4)
        .sheet(isPresented: $showDetail) {
            // Dinamik detay sayfası - poll veya duyuru
            if a.type == .poll {
                PollDetailSheet(announcement: a, pollVM: pollVM)
            } else {
                AnnouncementDetailView(a: a)
            }
        }
    }
}

// MARK: - View: Ekleme Sheet
private struct AddAnnouncementSheet: View {
    var onSave: (Announcement) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var supabase: SupabaseManager
    @State private var type: AnnouncementType = .standard
    @State private var options: [String] = ["", ""]
    @State private var title: String = ""
    @State private var summary: String = ""
    @State private var showError = false
    @State private var errorMessage = ""

    var valid: Bool {
        let titleOK = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if type == .standard { return titleOK }
        // Oylama için admin kontrolü ve en az 2 seçenek
        if type == .poll {
            if !supabase.isAdmin { return false }
            let filled = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            return titleOK && filled.count >= 2
        }
        return titleOK
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Tür") {
                    Picker("Tür", selection: $type) {
                        Text("Duyuru").tag(AnnouncementType.standard)
                        if supabase.isAdmin {
                            Text("Oylama").tag(AnnouncementType.poll)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(!supabase.isAdmin && type == .poll)
                    
                    if !supabase.isAdmin && type == .poll {
                        Text("Oylama oluşturmak için admin yetkisi gereklidir.")
                            .font(.arkBody(12))
                            .foregroundStyle(DS.Color.warn)
                            .padding(.top, 4)
                    }
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)

                Section("Başlık") {
                    TextField("Duyuru başlığı", text: $title)
                        .foregroundColor(DS.Color.text)
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)

                Section("Özet") {
                    TextEditor(text: $summary)
                        .frame(minHeight: 100)
                        .scrollContentBackground(.hidden)
                        .background(DS.Color.card)
                        .foregroundColor(DS.Color.text)
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)

                if type == .poll && supabase.isAdmin {
                    Section("Seçenekler (2-5)") {
                        ForEach(options.indices, id: \.self) { i in
                            HStack {
                                TextField("Seçenek \(i+1)", text: Binding(
                                    get: { options[i] },
                                    set: { options[i] = $0 }
                                ))
                                if options.count > 2 {
                                    Button(role: .destructive) { options.remove(at: i) } label: {
                                        Image(systemName: "minus.circle.fill")
                                    }
                                }
                            }
                        }
                        if options.count < 5 {
                            Button {
                                options.append("")
                            } label: {
                                Label("Seçenek Ekle", systemImage: "plus.circle")
                            }
                        }
                    }
                    .listRowBackground(DS.Color.card)
                    .foregroundStyle(DS.Color.text)
                }
            }
            .background(DS.Color.bg)
            .tint(DS.Color.accent1)
            .scrollContentBackground(.hidden)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
            .navigationTitle("Yeni Duyuru")
            .alert("Kayıt başarısız", isPresented: $showError, actions: {
                Button("Tamam", role: .cancel) { }
            }, message: {
                Text(errorMessage.isEmpty ? "Bilinmeyen hata." : errorMessage)
            })
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        Task {
                            let cleaned = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

                            if SupaEnv.baseURL != nil, SupaEnv.anonKey != nil {
                                do {
                                    let annId = try await SupaAnnouncementsService.createAnnouncement(
                                        title: title,
                                        summary: summary.isEmpty ? nil : summary,
                                        kind: type,
                                        options: (type == .poll ? cleaned : nil)
                                    )
                                    onSave(Announcement(id: UUID(),
                                                        title: title,
                                                        summary: summary.isEmpty ? nil : summary,
                                                        createdAt: Date(),
                                                        type: type,
                                                        pollOptions: (type == .poll ? cleaned : nil),
                                                        remotePollId: annId))
                                    NotificationCenter.default.post(name: .announcementsShouldRefresh, object: nil)
                                    dismiss()
                                } catch {
                                    let msg = (error as NSError).userInfo[NSLocalizedDescriptionKey] as? String ?? error.localizedDescription
                                    self.errorMessage = msg
                                    self.showError = true
                                }
                            } else {
                                onSave(Announcement(title: title,
                                                    summary: summary.isEmpty ? nil : summary,
                                                    type: type,
                                                    pollOptions: (type == .poll ? cleaned : nil)))
                                dismiss()
                            }
                        }
                    }
                    .disabled(!valid)
                    .buttonStyle(.borderedProminent)
                    .tint(DS.Color.accent1)
                }
            }
            .interactiveDismissDisabled(showError)
        }
    }
}

// MARK: - View: Detay
private struct AnnouncementDetailView: View {
    let a: Announcement
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                // Full-bleed background to avoid side gutters
                DS.Color.bg
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(a.title)
                            .font(.arkBody(20).weight(.semibold))
                            .foregroundStyle(DS.Color.text)
                            .multilineTextAlignment(.leading)

                        if let summary = a.summary, !summary.isEmpty {
                            Text(summary)
                                .font(.arkBody())
                                .foregroundStyle(DS.Color.text)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Duyuru")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Poll UI (Compact - Kartta Kullanılır)
private struct PollBlockCompact: View {
    let announcement: Announcement
    let options: [String]
    @ObservedObject var vm: PollViewModel
    var maxOptions: Int = 2  // Kartta kaç seçenek gösterilecek
    
    var body: some View {
        let showResults = vm.myVote != nil
        let totalVotes = vm.counts.reduce(0, +)
        let total = max(totalVotes, 1)
        let limitedOptions = Array(options.prefix(maxOptions))
        
        return VStack(alignment: .leading, spacing: 8) {
            // Sadece ilk N seçeneği göster
            ForEach(0..<limitedOptions.count, id: \.self) { i in
                PollOptionRowCompact(
                    option: limitedOptions[i],
                    index: i,
                    count: vm.counts[safe: i] ?? 0,
                    total: total,
                    isMyVote: vm.myVote == i,
                    showResults: showResults,
                    onTap: {
                        if vm.myVote == nil {
                            vm.vote(optionIndex: i)
                        } else if vm.myVote != i {
                            vm.changeVote(optionIndex: i)
                        }
                    }
                )
            }
            
            // Özet bilgi - sadece oy verilmişse
            if showResults {
                HStack {
                    Text("Toplam: \(totalVotes) oy")
                        .font(.arkBody(10).weight(.semibold))
                        .foregroundStyle(DS.Grad.brandGradient)
                    Spacer()
                }
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 4)
    }
}

// Helper view for compact poll option row
private struct PollOptionRowCompact: View {
    let option: String
    let index: Int
    let count: Int
    let total: Int
    let isMyVote: Bool
    let showResults: Bool
    let onTap: () -> Void
    
    var body: some View {
        let pct = Double(count) / Double(total)
        
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(option)
                    .font(.arkBody(12).weight(isMyVote ? .semibold : .regular))
                    .foregroundStyle(isMyVote ? DS.Color.brandOrange : DS.Color.text)
                    .lineLimit(1)
                Spacer()
                if showResults {
                    Text("\(Int(pct * 100))%")
                        .font(.arkBody(11).weight(.medium))
                        .foregroundStyle(DS.Color.subtext)
                }
            }
            
            // Mini progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(SwiftUI.Color(light: .gray.opacity(0.12), dark: .white.opacity(0.06)))
                        .frame(height: 8)
                    
                    if showResults {
                        Group {
                            if isMyVote {
                                Capsule()
                                    .fill(DS.Grad.brandGradient)
                                    .frame(width: max(12, CGFloat(pct) * geo.size.width), height: 8)
                            } else {
                                Capsule()
                                    .fill(DS.Color.brandPurple.opacity(0.4))
                                    .frame(width: max(12, CGFloat(pct) * geo.size.width), height: 8)
                            }
                        }
                        .animation(.easeInOut(duration: 0.3), value: pct)
                    }
                }
            }
            .frame(height: 8)
            .contentShape(Rectangle())
            .onTapGesture {
                onTap()
            }
        }
    }
}

// MARK: - Poll Detail Sheet (Tam Detay Sayfası)
private struct PollDetailSheet: View {
    let announcement: Announcement
    @ObservedObject var pollVM: PollViewModel
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ZStack {
                DS.Color.bg.ignoresSafeArea()
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // Başlık
                        Text(announcement.title)
                            .font(.arkBody(22).weight(.bold))
                            .foregroundStyle(DS.Grad.brandGradient)
                            .multilineTextAlignment(.leading)
                            .padding(.top, 8)
                        
                        // Özet (varsa)
                        if let summary = announcement.summary, !summary.isEmpty {
                            Text(summary)
                                .font(.arkBody(15))
                                .foregroundStyle(DS.Color.subtext)
                                .multilineTextAlignment(.leading)
                        }
                        
                        Divider()
                            .padding(.vertical, 8)
                        
                        // TAM Poll Blok - TÜM seçenekler
                        if let opts = announcement.pollOptions, !opts.isEmpty {
                            PollBlock(
                                announcement: announcement,
                                options: opts,
                                vm: pollVM
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("Oylama")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                        .foregroundStyle(DS.Color.text)
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Poll UI (Full - Detay Sayfasında Kullanılır)
private struct PollBlock: View {
    let announcement: Announcement
    let options: [String]
    @ObservedObject var vm: PollViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let showResults = vm.myVote != nil
            let totalVotes = vm.counts.reduce(0, +)
            let total = max(totalVotes, 1)

            ForEach(options.indices, id: \.self) { i in
                let count = vm.counts[safe: i] ?? 0
                let pct = Double(count) / Double(total)
                let isMyVote = vm.myVote == i

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(options[i])
                            .font(.arkBody(13).weight(isMyVote ? .semibold : .regular))
                            .foregroundStyle(isMyVote ? DS.Color.accent1 : DS.Color.text)
                        Spacer()
                        if showResults {
                            HStack(spacing: 4) {
                                Text("\(count)")
                                    .font(.arkBody(12).weight(.medium))
                                    .foregroundStyle(DS.Color.subtext)
                                Text("(\(Int(pct * 100))%)")
                                    .font(.arkBody(12))
                                    .foregroundStyle(DS.Color.subtext.opacity(0.8))
                            }
                        }
                    }

                    // Her zaman tıklanabilir (oy vermek veya değiştirmek için)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(SwiftUI.Color(light: .gray.opacity(0.15), dark: .white.opacity(0.08)))
                                .frame(height: 12)
                            
                            if showResults {
                                Capsule()
                                    .fill(
                                        isMyVote 
                                        ? DS.Grad.brandGradient
                                        : LinearGradient(
                                            colors: [DS.Color.brandOrange.opacity(0.5), DS.Color.brandPurple.opacity(0.5)],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: max(16, CGFloat(pct) * geo.size.width), height: 12)
                                    .animation(.easeInOut(duration: 0.3), value: pct)
                                    .shadow(
                                        color: (isMyVote ? DS.Color.brandOrange : DS.Color.brandPurple).opacity(0.3),
                                        radius: 3,
                                        x: 0,
                                        y: 1
                                    )
                            }
                        }
                    }
                    .frame(height: 12)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if let current = vm.myVote {
                            if current != i {
                                // Oyunu değiştir
                                vm.changeVote(optionIndex: i)
                            }
                        } else {
                            // İlk oy ver
                            vm.vote(optionIndex: i)
                        }
                    }
                }
            }

            Divider()
                .padding(.top, 8)
                .padding(.bottom, 6)
            
            HStack {
                if showResults {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Toplam oy: \(totalVotes)")
                            .font(.arkBody(12).weight(.bold))
                            .foregroundStyle(DS.Grad.brandGradient)
                        Text("Oyunu değiştirmek için farklı seçeneğe dokun")
                            .font(.arkBody(9))
                            .foregroundStyle(DS.Color.subtext.opacity(0.8))
                    }
                } else {
                    Text("Oy verdikten sonra sonuçları göreceksin")
                        .font(.arkBody(11).weight(.medium))
                        .foregroundStyle(DS.Color.subtext)
                }
                Spacer()
            }
            .padding(.top, 2)
            
            if let msg = vm.errorMessage, !msg.isEmpty {
                Text(msg)
                    .font(.arkBody(11))
                    .foregroundStyle(DS.Color.danger)
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Poll ViewModel with Supabase REST + local fallback
@MainActor
final class PollViewModel: ObservableObject {
    @Published var counts: [Int] = []
    @Published var myVote: Int? = nil
    @Published var isSubmitting = false
    @Published var errorMessage: String? = nil

    private var announcement: Announcement?

    func configure(announcement: Announcement) {
        self.announcement = announcement
        // Seçenek sayısını hemen ayarla — poll bloğu veri gelmeden önce de render edilsin.
        if let options = announcement.pollOptions, !options.isEmpty {
            self.counts = Array(repeating: 0, count: options.count)
        }
    }

    func load() {
        guard let a = announcement, a.type == .poll, let options = a.pollOptions else { return }
        Task {
            // 1) Önce kendi oyumu kontrol et
            let hasVoted = await loadMyVoteRemote()
            
            if hasVoted && self.myVote != nil {
                // 2) Oy verdiysem sayımları Supabase'ten çek (RLS politikası oy verenlere izin verir)
                let _ = await loadRemote()
            } else {
                // 3) Henüz oy vermedim, sonuçlar gizli - hizayı koru
                await MainActor.run {
                    self.counts = Array(repeating: 0, count: options.count)
                }
            }
        }
    }

    func vote(optionIndex: Int) {
        guard let _ = announcement, let _ = announcement?.pollOptions, myVote == nil else { return }
        isSubmitting = true
        Task {
            _ = await submitRemote(optionIndex: optionIndex, optimistic: false)
            isSubmitting = false
        }
    }

    // MARK: - Remote (Supabase REST) — fill in Info.plist + accessToken in defaults
    private func supabaseURL() -> String? {
        (Bundle.main.infoDictionary?["SUPABASE_URL"] as? String)
    }
    private func accessToken() -> String? {
        // Your auth flow should store the session access token here.
        UserDefaults.standard.string(forKey: "supabase_access_token")
    }

    private func loadRemote() async -> Bool {
        guard let a = announcement,
              let urlBase = supabaseURL(),
              let annId = a.remotePollId, !annId.isEmpty,
              let token = accessToken(),
              let url = URL(string: "\(urlBase)/rest/v1/poll_votes?announcement_id=eq.\(annId)&select=option_index") else {
            return false
        }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("public", forHTTPHeaderField: "Accept-Profile")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let anon = Bundle.main.infoDictionary?["SUPABASE_ANON_KEY"] as? String {
            req.setValue(anon, forHTTPHeaderField: "apikey")
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return false }
            struct Row: Decodable { let option_index: Int }
            let rows = try JSONDecoder().decode([Row].self, from: data)
            let optionsCount = announcement?.pollOptions?.count ?? 0
            var c = Array(repeating: 0, count: optionsCount)
            // Count votes per option
            for r in rows {
                if r.option_index >= 0 && r.option_index < c.count {
                    c[r.option_index] += 1
                }
            }
            await MainActor.run { self.counts = c }
            return true
        } catch {
            #if DEBUG
            print("❌ loadRemote error:", error)
            #endif
            return false
        }
    }

    private func loadMyVoteRemote() async -> Bool {
        guard let a = announcement,
              let urlBase = supabaseURL(),
              let annId = a.remotePollId, !annId.isEmpty,
              let token = accessToken(),
              let userId = UserDefaults.standard.string(forKey: "supabase_user_id"),
              let url = URL(string: "\(urlBase)/rest/v1/poll_votes?announcement_id=eq.\(annId)&user_id=eq.\(userId)&select=option_index&limit=1") else {
            return false
        }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("public", forHTTPHeaderField: "Accept-Profile")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let anon = Bundle.main.infoDictionary?["SUPABASE_ANON_KEY"] as? String {
            req.setValue(anon, forHTTPHeaderField: "apikey")
        }
        do {
            struct Row: Decodable { let option_index: Int }
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return false }
            
            // 404 veya boş sonuç = oy vermemiş
            if http.statusCode == 404 {
                await MainActor.run { self.myVote = nil }
                return false
            }
            
            guard (200..<300).contains(http.statusCode) else { return false }
            let rows = try JSONDecoder().decode([Row].self, from: data)
            if let r = rows.first {
                await MainActor.run { self.myVote = r.option_index }
                return true
            } else {
                await MainActor.run { self.myVote = nil }
                return false
            }
        } catch {
            #if DEBUG
            print("❌ loadMyVoteRemote error:", error)
            #endif
            return false
        }
    }
    func changeVote(optionIndex: Int) {
        guard let _ = announcement, let _ = announcement?.pollOptions, let current = myVote, current != optionIndex else { return }
        isSubmitting = true
        Task {
            let ok = await submitRemote(optionIndex: optionIndex, optimistic: false)
            if !ok {
                self.errorMessage = self.errorMessage ?? "Oy değiştirilemedi."
            }
            isSubmitting = false
        }
    }

    func submitRemote(optionIndex: Int, optimistic: Bool = true) async -> Bool {
        guard let a = announcement,
              let annId = a.remotePollId,
              let token = accessToken(),
              let userId = UserDefaults.standard.string(forKey: "supabase_user_id") else {
            await MainActor.run {
                self.errorMessage = "Oylama için oturum bulunamadı."
            }
            return false
        }
        
        // Önce mevcut oyu kontrol et
        let hasExistingVote = self.myVote != nil
        
        if hasExistingVote {
            // Mevcut oy varsa UPDATE yap (PATCH)
            return await updateVoteRemote(announcementId: annId, optionIndex: optionIndex, token: token, userId: userId)
        } else {
            // Yeni oy ekle (POST)
            return await insertVoteRemote(announcementId: annId, optionIndex: optionIndex, token: token, userId: userId)
        }
    }
    
    private func insertVoteRemote(announcementId: String, optionIndex: Int, token: String, userId: String) async -> Bool {
        guard let urlBase = supabaseURL() else {
            await MainActor.run {
                self.errorMessage = "Geçersiz URL."
            }
            return false
        }
        
        let urlString = "\(urlBase)/rest/v1/poll_votes"
        guard let url = URL(string: urlString) else {
            await MainActor.run {
                self.errorMessage = "Geçersiz URL."
            }
            return false
        }
        
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("return=representation", forHTTPHeaderField: "Prefer")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let anon = Bundle.main.infoDictionary?["SUPABASE_ANON_KEY"] as? String {
            req.setValue(anon, forHTTPHeaderField: "apikey")
        }
        req.setValue("public", forHTTPHeaderField: "Content-Profile")
        
        // user_id'yi body'ye ekleme - trigger otomatik olarak auth.uid() ile ayarlayacak
        // Ama RLS policy kontrolü için userId göndermekte sorun yok, trigger override edecek
        let body: [String: Any] = [
            "announcement_id": announcementId,
            "option_index": optionIndex
            // user_id trigger tarafından otomatik ayarlanacak (auth.uid())
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])
        
        #if DEBUG
        if let bodyData = req.httpBody, let bodyString = String(data: bodyData, encoding: .utf8) {
            print("📤 INSERT vote request body: \(bodyString)")
        }
        #endif

        return await executeVoteRequest(req: req)
    }
    
    private func updateVoteRemote(announcementId: String, optionIndex: Int, token: String, userId: String) async -> Bool {
        guard let urlBase = supabaseURL() else {
            await MainActor.run {
                self.errorMessage = "Geçersiz URL."
            }
            return false
        }
        
        // URL encoding için UUID'leri doğru şekilde encode et
        let encodedAnnId = announcementId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? announcementId
        let encodedUserId = userId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? userId
        
        let urlString = "\(urlBase)/rest/v1/poll_votes?announcement_id=eq.\(encodedAnnId)&user_id=eq.\(encodedUserId)"
        guard let url = URL(string: urlString) else {
            await MainActor.run {
                self.errorMessage = "Geçersiz URL."
            }
            return false
        }
        
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("return=representation", forHTTPHeaderField: "Prefer")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let anon = Bundle.main.infoDictionary?["SUPABASE_ANON_KEY"] as? String {
            req.setValue(anon, forHTTPHeaderField: "apikey")
        }
        req.setValue("public", forHTTPHeaderField: "Content-Profile")
        
        let body: [String: Any] = [
            "option_index": optionIndex
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])
        
        #if DEBUG
        print("📤 PATCH vote request URL: \(url.absoluteString)")
        if let bodyData = req.httpBody, let bodyString = String(data: bodyData, encoding: .utf8) {
            print("📤 PATCH vote request body: \(bodyString)")
        }
        #endif

        return await executeVoteRequest(req: req)
    }
    
    private func executeVoteRequest(req: URLRequest) async -> Bool {
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                await MainActor.run {
                    self.errorMessage = "Sunucu yanıt vermedi."
                }
                return false
            }
            
            if http.statusCode == 200 || http.statusCode == 201 || http.statusCode == 204 {
                // Başarılı - oyumu ve sayımları yeniden yükle
                _ = await self.loadMyVoteRemote()
                _ = await self.loadRemote()
                await MainActor.run {
                    self.errorMessage = nil
                }
                return true
            } else {
                let errorBody = String(data: data, encoding: .utf8) ?? "Bilinmeyen hata"
                #if DEBUG
                print("❌ Vote request error (\(http.statusCode)): \(errorBody)")
                #endif
                
                // Hata mesajını parse et
                if let errorJson = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let message = errorJson["message"] as? String {
                    await MainActor.run {
                        self.errorMessage = message
                    }
                } else {
                    await MainActor.run {
                        self.errorMessage = "Oy gönderilemedi (\(http.statusCode)): \(errorBody.prefix(100))"
                    }
                }
                return false
            }
        } catch {
            await MainActor.run {
                self.errorMessage = "Ağ hatası: \(error.localizedDescription)"
            }
            #if DEBUG
            print("❌ Vote request exception: \(error)")
            #endif
            return false
        }
    }

    // MARK: - Remote vote helpers
    private func deleteExistingVoteRemote() async -> Bool {
        guard let a = announcement,
              let urlBase = supabaseURL(),
              let annId = a.remotePollId,
              let token = accessToken(),
              let url = URL(string: "\(urlBase)/rest/v1/poll_votes?announcement_id=eq.\(annId)") else {
            return false
        }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let anon = Bundle.main.infoDictionary?["SUPABASE_ANON_KEY"] as? String {
            req.setValue(anon, forHTTPHeaderField: "apikey")
        }
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return false }
            return (200..<300).contains(http.statusCode)
        } catch { return false }
    }

    private func replaceVoteRemote(newIndex: Int) async -> Bool {
        return await submitRemote(optionIndex: newIndex, optimistic: false)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else { return nil }
        return self[index]
    }
}


import Supabase
import SwiftUI
import UIKit
import PhotosUI
import EventKit
import UniformTypeIdentifiers

/// iOS 17+ PhotosPicker ile Data.self doğrudan yüklenemiyor; bu Transferable HEIC vb. formatları destekler.
private struct ImageFile: Transferable {
    let data: Data
    
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { received in
            if let ui = UIImage(data: received) {
                return ImageFile(data: ui.jpegData(compressionQuality: 0.85) ?? received)
            }
            return ImageFile(data: received)
        }
    }
}

// MARK: - Model
struct Event: Identifiable, Codable, Equatable {
    let id: UUID
    let title: String
    let date: String
    let location: String
    let lumaURL: URL?          // Opsiyonel — harici link (Luma vb.)
    let coverURL: URL?
    let mapQuery: String
    let startDate: Date?
    let endDate: Date?
    var subtitle: String?

    // Optional extras
    var details: String?
    var imageData: Data?
    /// Admin: herkese onaylı katılımcı sayısı + bar gösterilsin mi
    var showPublicAttendeeCount: Bool = false
}


// MARK: - Screen
struct EventsView: View {
    @EnvironmentObject var supabase: SupabaseManager
    @State private var showingProposalSheet = false
    @State private var showingAddEventSheet = false
    @State private var events: [Event] = []
    @State private var selectedEvent: Event? = nil
    @State private var registrationByEvent: [UUID: EventRegistration] = [:]
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @Environment(\.colorScheme) var systemColorScheme

    var body: some View {
        NavigationStack {
            // Foreground content without background image
            ScrollView {
                LazyVStack(spacing: 20) { // add a bit more space between events
                    ForEach(events, id: \.id) { e in
                        EventRow(
                            e: e,
                            isAdmin: supabase.isAdmin,
                            isAuthenticated: supabase.isAuthenticated,
                            myRegistration: registrationByEvent[e.id],
                            onTap: { selectedEvent = e },
                            onDelete: {
                                Task { await deleteEvent(id: e.id) }
                            }
                        )
                        .frame(maxWidth: 620, alignment: .center)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(DS.Color.bg)
            .navigationTitle(localized("events_title"))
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
                if supabase.isAdmin {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showingAddEventSheet = true
                        } label: {
                            Label(localized("events_add_event"), systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(.bordered)
                        .tint(DS.Color.brandOrange)
                        .accessibilityLabel(localized("events_add_event_accessibility"))
                    }
                }
                if supabase.isAdmin {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            NotificationManager.shared.scheduleEventNotification(
                                title: localized("events_new_event_notification_title"),
                                body: localized("events_new_event_notification_body")
                            )
                        } label: {
                            Label(localized("events_push_notification"), systemImage: "bell.badge.fill")
                        }
                        .buttonStyle(.bordered)
                        .tint(DS.Color.brandPurple)
                        .accessibilityLabel(localized("events_test_notification_accessibility"))
                    }
                }
            }
            .sheet(isPresented: $showingAddEventSheet) {
                AddEventSheet {
                    Task { await loadPublished() }
                }
                .environmentObject(supabase)
            }
            .sheet(item: $selectedEvent) { e in
                EventDetailSheet(
                    e: e,
                    isAdmin: supabase.isAdmin,
                    onClose: { selectedEvent = nil },
                    onDelete: {
                        Task {
                            await deleteEvent(id: e.id)
                            await MainActor.run { selectedEvent = nil }
                        }
                    }
                )
                .environmentObject(supabase)
                .preferredColorScheme(preferredColorScheme)
            }
            .task {
                await loadPublished()
                await loadMyRegistrations()
            }
            .onChange(of: selectedEvent) { _, newVal in
                if newVal == nil { Task { await loadMyRegistrations() } }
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

    private struct EventRowDTO: Decodable {
        let id: UUID
        let title: String
        let subtitle: String?
        let location: String?
        let starts_at: String
        let ends_at: String?
        let cover_url: String?
        let details: String?
        let luma_url: String?
        let status: String?
        let show_in_app: Bool?
        let created_at: String?
        let show_public_attendee_count: Bool?
    }

    private func loadPublished() async {
        do {
            let rows: [EventRowDTO] = try await supabase.client
                .from("events")
                .select("id,title,subtitle,location,starts_at,ends_at,cover_url,details,luma_url,status,show_in_app,created_at,show_public_attendee_count")
                .eq("status", value: "published")
                .eq("show_in_app", value: true)
                .order("starts_at", ascending: false)   // newest/upcoming first
                .order("created_at", ascending: false)  // tiebreaker if same starts_at
                .limit(100)
                .execute()
                .value
            let iso = ISO8601DateFormatter()
            let out: [Event] = rows.map { row in
                let startDate = iso.date(from: row.starts_at)
                let endDate = row.ends_at.flatMap { iso.date(from: $0) }
                let dateStr: String = {
                    if let d = iso.date(from: row.starts_at) {
                        let df = DateFormatter()
                        df.locale = Locale(identifier: "tr_TR")
                        df.dateStyle = .medium
                        df.timeStyle = .short
                        return df.string(from: d)
                    }
                    return row.starts_at
                }()
                let lumaURL: URL? = row.luma_url.flatMap { URL(string: $0) }
                // Remove any "LUMA:" line from details for display
                let cleanedDetails: String? = { () -> String? in
                    guard var d = row.details else { return nil }
                    if let range = d.range(of: #"(?m)^LUMA:.*\n?"#, options: .regularExpression) {
                        d.removeSubrange(range)
                    }
                    let trimmed = d.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                }()
                let coverURL = row.cover_url.flatMap { URL(string: $0) }
                return Event(
                    id: row.id,
                    title: row.title,
                    date: dateStr,
                    location: row.location ?? "Arkhaus",
                    lumaURL: lumaURL,
                    coverURL: coverURL,
                    mapQuery: row.location ?? "Terrace, Fulya, Hakkı Yeten Cd. No:13 Kat:18, 34365 Şişli/İstanbul",
                    startDate: startDate,
                    endDate: endDate,
                    subtitle: row.subtitle,
                    details: cleanedDetails,
                    imageData: nil,
                    showPublicAttendeeCount: row.show_public_attendee_count ?? false
                )
            }
            await MainActor.run { self.events = out }
            Task { purgeCoverCache(keeping: Set(out.map { $0.id })) }
        } catch {
#if DEBUG
            print("❌ loadPublished error: Status Code:", (error as? URLError)?.code.rawValue ?? "N/A")
            print("❌ loadPublished error:", error.localizedDescription)
            if let urlError = error as? URLError {
                print("❌ URL Error details:", urlError.localizedDescription)
            }
            // Supabase hatalarını daha detaylı logla
            print("❌ Error type:", type(of: error))
            print("❌ Full error:", error)
#endif
            // Hata durumunda boş liste göster, kullanıcıya bilgi ver
            await MainActor.run {
                self.events = []
            }
        }
    }

    /// Remove cached cover images that no longer correspond to any current event.
    private func purgeCoverCache(keeping ids: Set<UUID>) {
        let fm = FileManager.default
        guard let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("covers", isDirectory: true) else { return }
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for url in items {
            let name = url.deletingPathExtension().lastPathComponent
            if let uuid = UUID(uuidString: name), ids.contains(uuid) {
                continue
            }
            try? fm.removeItem(at: url)
        }
    }

    // DTO for fetching cover_url before deletion
    private struct CoverRow: Decodable {
        let cover_url: String?
    }

    private func deleteEvent(id: UUID) async {
        // 0) Optimistic UI: remove locally first (snapshot old state in case of failure)
        let previous = await MainActor.run { self.events }
        await MainActor.run {
            withAnimation(.easeInOut) {
                self.events.removeAll { $0.id == id }
            }
        }
        do {
            // 1) Read cover_url (best-effort)
            let rows: [CoverRow] = try await supabase.client
                .from("events")
                .select("cover_url")
                .eq("id", value: id.uuidString)
                .limit(1)
                .execute()
                .value
            let coverURLString = rows.first?.cover_url

            // 2) Delete the DB row
            try await supabase.client
                .from("events")
                .delete()
                .eq("id", value: id.uuidString)
                .execute()

            // 3) Optionally remove Storage object (public bucket) if exists
            if let coverURLString, !coverURLString.isEmpty {
                await supabase.deleteEventCoverIfPossible(publicURL: coverURLString)
            }

            // 4) Background refresh to confirm (non-blocking)
            Task { await loadPublished() }
        } catch {
            // Rollback UI if server deletion failed
            await MainActor.run {
                withAnimation(.easeInOut) {
                    self.events = previous
                }
            }
#if DEBUG
            print("❌ deleteEvent error:", error.localizedDescription)
#endif
        }
    }

    private func loadMyRegistrations() async {
        guard supabase.isAuthenticated else {
            await MainActor.run { registrationByEvent = [:] }
            return
        }
        do {
            let regs = try await EventRegistrationService.myRegistrations()
            var dict: [UUID: EventRegistration] = [:]
            for r in regs {
                dict[r.eventId] = r
            }
            await MainActor.run { registrationByEvent = dict }
        } catch {
            await MainActor.run { registrationByEvent = [:] }
        }
    }

    private func firstURL(in text: String) -> URL? {
        // simple regex to capture http/https URLs
        let pattern = #"(https?:\/\/[^\s]+)"#
        if let range = text.range(of: pattern, options: .regularExpression) {
            return URL(string: String(text[range]))
        }
        return nil
    }
}

// MARK: - Row
struct EventRow: View {
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var supabase: SupabaseManager
    let e: Event
    let isAdmin: Bool
    var isAuthenticated: Bool = false
    var myRegistration: EventRegistration? = nil
    var onTap: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    @State private var showDeleteConfirm = false
    @State private var isDeleting = false
    @State private var loadedImageData: Data? = nil
    @State private var showCalendarAlert = false
    @State private var calendarMessage: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let data = loadedImageData ?? e.imageData, let ui = UIImage(data: data) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 210)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .cornerRadius(12)
            }
            Text(e.title)
                .font(.system(size: 18, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(3)
                .foregroundColor(DS.Color.text)

            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "clock.fill")
                        .foregroundColor(DS.Color.brandOrange)
                    Text(e.date)
                        .foregroundColor(DS.Color.text)
                }
                Button {
                    openMaps(for: e.mapQuery)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "mappin.circle.fill")
                            .foregroundColor(DS.Color.brandPurple)
                        Text(e.location)
                            .foregroundColor(DS.Color.text)
                    }
                }
                .buttonStyle(.plain)
            }
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.9)

            if let details = e.details, !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(details)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(DS.Color.text)
                    .lineLimit(3)
            }

            // Biletim / Katıl — liste kartında kısa gösterim (sadece giriş yapmış kullanıcılar için)
            if isAuthenticated, onTap != nil {
                HStack(spacing: 8) {
                    if let reg = myRegistration, reg.status == "approved" {
                        Button {
                            onTap?()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "ticket.fill")
                                Text(localized("events_show_ticket"))
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(DS.Grad.brandGradient)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    } else if myRegistration == nil {
                        Button {
                            onTap?()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "person.badge.plus")
                                Text(localized("events_join"))
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(DS.Grad.brandGradient)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
            }

            HStack(spacing: 10) {
                ShareLink(item: {
                    var s = "\(e.title)\n\(e.date)\n\(e.location)"
                    if let url = e.lumaURL { s += "\n\(url.absoluteString)" }
                    return s
                }()) {
                    Image(systemName: "square.and.arrow.up.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(DS.Color.brandPurple)
                        .padding(10)
                        .background(DS.Color.card)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(DS.Color.brandPurple, lineWidth: 2))
                }
                .disabled(isDeleting)

                Button {
                    addToCalendar()
                } label: {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(DS.Color.brandPurple)
                        .padding(10)
                        .background(DS.Color.card)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(DS.Color.brandPurple, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .disabled(isDeleting)

                if isAdmin {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        HStack(spacing: 6) {
                            if isDeleting {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "trash")
                            }
                            Text(isDeleting ? localized("events_deleting") : localized("events_delete"))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.small)
                    .disabled(isDeleting)
                }
            }
            .contentShape(Rectangle())
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(DS.Color.card)
                .allowsHitTesting(false)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(DS.Color.stroke, lineWidth: 1)
        )
        .shadow(color: SwiftUI.Color(light: .black.opacity(0.05), dark: .black.opacity(0.3)), 
               radius: DS.Metric.shadow, x: 0, y: 4)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
        .clipped()
        .alert(localized("events_delete_confirm_title"), isPresented: $showDeleteConfirm) {
            Button(localized("events_delete_confirm_button"), role: .destructive) {
                if !isDeleting {
                    isDeleting = true
                    onDelete?()
                }
            }
            Button(localized("events_delete_confirm_cancel"), role: .cancel) { }
        } message: {
            Text(String(format: localized("events_delete_confirm_message"), e.title))
        }
        .overlay {
            if isDeleting {
                Color.black.opacity(0.05)
                    .ignoresSafeArea()
            }
        }
        .alert(localized("events_calendar_alert_title"), isPresented: $showCalendarAlert) {
            Button(localized("events_calendar_ok"), role: .cancel) { }
        } message: {
            Text(calendarMessage)
        }
        .task(id: "\(e.id.uuidString)-\(e.coverURL?.absoluteString ?? "")") {
            guard loadedImageData == nil else { return }
            guard let url = e.coverURL else { return }
            if let data = loadCoverFromDisk(for: e.id) {
                loadedImageData = data
                return
            }
            do {
                let data = try await supabase.downloadEventCoverData(publicURL: url)
                loadedImageData = data
                saveCoverToDisk(data, for: e.id)
            } catch {
#if DEBUG
                print("❌ EventRow cover load:", error.localizedDescription)
#endif
            }
        }
    }

    private func openMaps(for query: String) {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        if let url = URL(string: "http://maps.apple.com/?q=\(encoded)") {
            openURL(url)
        }
    }

    private func coversDir() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("covers", isDirectory: true)
    }
    private func coverPath(for id: UUID) -> URL? {
        guard let dir = coversDir() else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("\(id.uuidString).img", conformingTo: .data)
    }
    private func saveCoverToDisk(_ data: Data, for id: UUID) {
        guard let url = coverPath(for: id) else { return }
        try? data.write(to: url, options: .atomic)
    }
    private func loadCoverFromDisk(for id: UUID) -> Data? {
        guard let url = coverPath(for: id) else { return nil }
        return try? Data(contentsOf: url)
    }
    
    private func addToCalendar() {
        guard let start = e.startDate else {
            calendarMessage = localized("events_calendar_no_date")
            showCalendarAlert = true
            return
        }
        let end = e.endDate ?? start.addingTimeInterval(3600) // varsayılan 1 saat
        let store = EKEventStore()
        let completion: (Bool, Error?) -> Void = { granted, error in
            DispatchQueue.main.async {
                if let error = error {
                    calendarMessage = String(format: localized("events_calendar_no_access"), error.localizedDescription)
                    showCalendarAlert = true
                    return
                }
                guard granted else {
                    calendarMessage = localized("events_calendar_permission_denied")
                    showCalendarAlert = true
                    return
                }
                
                let ekEvent = EKEvent(eventStore: store)
                ekEvent.title = e.title
                ekEvent.startDate = start
                ekEvent.endDate = end
                ekEvent.location = e.location
                ekEvent.notes = e.details
                ekEvent.url = e.lumaURL
                ekEvent.calendar = store.defaultCalendarForNewEvents
                // Alarmlar: 1 gün ve 2 saat önce
                ekEvent.alarms = [
                    EKAlarm(relativeOffset: -24 * 60 * 60),
                    EKAlarm(relativeOffset: -2 * 60 * 60)
                ]
                
                do {
                    try store.save(ekEvent, span: .thisEvent)
                    calendarMessage = localized("events_calendar_added")
                } catch {
                    calendarMessage = String(format: localized("events_calendar_save_failed"), error.localizedDescription)
                }
                showCalendarAlert = true
            }
        }
        
        if #available(iOS 17.0, *) {
            store.requestWriteOnlyAccessToEvents(completion: completion)
        } else {
            store.requestAccess(to: .event, completion: completion)
        }
    }
}

// MARK: - Event Detail Sheet
private struct EventDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var supabase: SupabaseManager
    let e: Event
    let isAdmin: Bool
    var onClose: () -> Void
    var onDelete: (() -> Void)?
    var onRegistrationChange: (() -> Void)?
    @State private var bigImage: UIImage?
    @State private var myRegistration: EventRegistration?
    @State private var participants: [EventRegistration] = []
    @State private var isJoining = false
    @State private var participantsLoading = false
    @State private var showQRScanner = false
    @State private var showTicket = false
    @State private var coverDetailFailed = false
    @State private var participantFilter: ParticipantFilter = .all
    @State private var showPublicAttendeeCountLocal: Bool
    @State private var approvedCount: Int?
    @State private var approvedCountLoading = false
    @State private var savingPublicCountToggle = false

    private enum ParticipantFilter: String, CaseIterable {
        case all, pending, approved, rejected
    }

    init(e: Event, isAdmin: Bool, onClose: @escaping () -> Void, onDelete: (() -> Void)? = nil, onRegistrationChange: (() -> Void)? = nil) {
        self.e = e
        self.isAdmin = isAdmin
        self.onClose = onClose
        self.onDelete = onDelete
        self.onRegistrationChange = onRegistrationChange
        _showPublicAttendeeCountLocal = State(initialValue: e.showPublicAttendeeCount)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let img = bigImage {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 280)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .cornerRadius(14)
                    } else if e.coverURL != nil {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14).fill(DS.Color.card)
                            if !coverDetailFailed {
                                ProgressView()
                            }
                        }
                        .frame(height: 280)
                    }

                    Text(e.title)
                        .font(.title2.weight(.bold))
                        .foregroundColor(DS.Color.text)

                    if let subtitle = e.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundColor(DS.Color.subtext)
                    }

                    HStack(spacing: 12) {
                        HStack(spacing: 6) {
                            Image(systemName: "clock.fill")
                                .foregroundColor(DS.Color.brandOrange)
                            Text(e.date)
                                .foregroundColor(DS.Color.text)
                        }
                        Button {
                            openMaps(for: e.mapQuery)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "mappin.circle.fill")
                                    .foregroundColor(DS.Color.brandPurple)
                                Text(e.location)
                                    .foregroundColor(DS.Color.text)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .font(.caption.weight(.medium))

                    if let details = e.details, !details.isEmpty {
                        Text(details)
                            .font(.body)
                            .foregroundStyle(DS.Color.text)
                    }

                    // MARK: - Katılım (Biletim / Katıl) — tüm kullanıcılar için
                    eventParticipationSection

                    if showPublicAttendeeCountLocal {
                        publicApprovedCountSection
                    }

                    HStack(spacing: 10) {
                        if let url = e.lumaURL {
                            Link(destination: url) {
                                HStack(spacing: 8) {
                                    Image(systemName: "link.circle.fill")
                                    Text(localized("events_external_link"))
                                        .font(.system(size: 15, weight: .bold))
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .background(DS.Color.card)
                                .foregroundColor(DS.Color.accent1)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(DS.Color.accent1, lineWidth: 2))
                            }
                        }

                        ShareLink(item: {
                            var s = "\(e.title)\n\(e.date)\n\(e.location)"
                            if let url = e.lumaURL { s += "\n\(url.absoluteString)" }
                            return s
                        }()) {
                            Image(systemName: "square.and.arrow.up.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(DS.Color.brandPurple)
                                .padding(11)
                                .background(DS.Color.card)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(DS.Color.brandPurple, lineWidth: 2))
                        }

                        if isAdmin {
                            Button(role: .destructive) {
                                onDelete?()
                            } label: {
                                Label(localized("events_delete"), systemImage: "trash")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                            .controlSize(.regular)
                        }
                    }

                    // MARK: - Admin: Katılımcılar
                    if isAdmin {
                        adminParticipantsSection
                    }
                }
                .padding(16)
            }
            .background(DS.Color.bg)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("events_detail_close")) { onClose(); dismiss() }
                }
            }
            .navigationTitle(localized("events_detail_title"))
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await loadCoverForDetailIfNeeded()
                await loadMyRegistration()
                if isAdmin { await loadParticipants() }
                await loadApprovedCountIfNeeded()
            }
            .onChange(of: showPublicAttendeeCountLocal) { _, new in
                if new { Task { await loadApprovedCountIfNeeded() } }
                else { Task { await MainActor.run { approvedCount = nil } } }
            }
            .fullScreenCover(isPresented: $showQRScanner) {
                EventQRScannerSheet(
                    eventId: e.id,
                    onScanned: { payload, approve in
                        showQRScanner = false
                        Task {
                            do {
                                let ok = try await EventRegistrationService.processQRPayload(
                                    eventId: UUID(uuidString: payload.e)!,
                                    userId: UUID(uuidString: payload.u)!,
                                    qrToken: payload.t,
                                    newStatus: approve ? "approved" : "rejected"
                                )
                                if ok {
                                    await loadParticipants()
                                    if showPublicAttendeeCountLocal { await loadApprovedCountIfNeeded() }
                                }
                            } catch {}
                        }
                    },
                    onCancel: { showQRScanner = false }
                )
            }
        }
    }

    private var eventParticipationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text(localized("events_participation_title"))
                .font(.headline)
                .foregroundColor(DS.Color.text)

            if let reg = myRegistration {
                if reg.status == "approved" {
                    if showTicket {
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
                                .frame(width: 160, height: 160)
                                .padding(12)
                                .background(DS.Color.card)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.Color.stroke, lineWidth: 1))
                        }
                    } else {
                        Button {
                            showTicket = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "ticket.fill")
                                Text(localized("events_show_ticket"))
                            }
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(DS.Grad.brandGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: statusIcon(for: reg.status))
                            .foregroundColor(statusColor(for: reg.status))
                        Text(localized("events_status_\(reg.status)"))
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(DS.Color.text)
                    }
                }
            } else {
                Button {
                    joinEvent()
                } label: {
                    HStack(spacing: 8) {
                        if isJoining {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "person.badge.plus")
                        }
                        Text(localized("events_join"))
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(DS.Grad.brandGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(isJoining)
                .buttonStyle(.plain)
            }
        }
    }

    /// İsim yok — sadece onaylı sayı + bar (admin bu görünümü aç/kapatabilir)
    private var publicApprovedCountSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            Text(localized("events_public_approved_title"))
                .font(.headline)
                .foregroundColor(DS.Color.text)
            if approvedCountLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                let n = approvedCount ?? 0
                Text(String(format: localized("events_public_approved_count_format"), n))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(DS.Color.subtext)
                GeometryReader { geo in
                    let ratio = min(Double(max(0, n)) / 40.0, 1.0)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(DS.Color.card)
                        Capsule()
                            .fill(DS.Grad.brandGradient)
                            .frame(width: max(4, geo.size.width * CGFloat(ratio)))
                    }
                }
                .frame(height: 10)
            }
        }
    }

    private var adminParticipantsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            HStack {
                Text(localized("events_participants_title"))
                    .font(.headline)
                    .foregroundColor(DS.Color.text)
                Spacer()
                Button {
                    showQRScanner = true
                } label: {
                    Label(localized("events_scan_qr"), systemImage: "qrcode.viewfinder")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .tint(DS.Color.accent1)
            }

            Toggle(isOn: Binding(
                get: { showPublicAttendeeCountLocal },
                set: { new in
                    showPublicAttendeeCountLocal = new
                    Task { await saveShowPublicCount(new) }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(localized("events_participants_show_public_count"))
                        .font(.subheadline.weight(.medium))
                    Text(localized("events_participants_show_public_count_footer"))
                        .font(.caption)
                        .foregroundColor(DS.Color.subtext)
                }
            }
            .disabled(savingPublicCountToggle)
            .tint(DS.Color.accent1)

            Picker("", selection: $participantFilter) {
                Text(localized("events_participants_filter_all")).tag(ParticipantFilter.all)
                Text(localized("events_participants_filter_pending")).tag(ParticipantFilter.pending)
                Text(localized("events_participants_filter_approved")).tag(ParticipantFilter.approved)
                Text(localized("events_participants_filter_rejected")).tag(ParticipantFilter.rejected)
            }
            .pickerStyle(.segmented)

            if !participants.isEmpty {
                Text(String(format: localized("events_participants_summary"), countsSummary.pending, countsSummary.approved, countsSummary.rejected))
                    .font(.caption)
                    .foregroundColor(DS.Color.subtext)
            }

            if participantsLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else if participants.isEmpty {
                Text(localized("events_participants_empty"))
                    .font(.subheadline)
                    .foregroundColor(DS.Color.subtext)
                    .padding(.vertical, 8)
            } else if filteredParticipants.isEmpty {
                Text(localized("events_participants_filter_empty"))
                    .font(.subheadline)
                    .foregroundColor(DS.Color.subtext)
                    .padding(.vertical, 8)
            } else {
                ForEach(filteredParticipants) { p in
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.displayName ?? String(p.userId.uuidString.prefix(8)))
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(DS.Color.text)
                            Text(localized("events_status_\(p.status)"))
                                .font(.caption)
                                .foregroundColor(statusColor(for: p.status))
                        }
                        Spacer(minLength: 8)
                        participantActionButtons(for: p)
                    }
                    .padding(12)
                    .background(DS.Color.card)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(DS.Color.stroke, lineWidth: 1))
                }
            }
        }
    }

    private var filteredParticipants: [EventRegistration] {
        switch participantFilter {
        case .all: return participants
        case .pending: return participants.filter { $0.status == "pending" }
        case .approved: return participants.filter { $0.status == "approved" }
        case .rejected: return participants.filter { $0.status == "rejected" }
        }
    }

    private var countsSummary: (pending: Int, approved: Int, rejected: Int) {
        let p = participants.filter { $0.status == "pending" }.count
        let a = participants.filter { $0.status == "approved" }.count
        let r = participants.filter { $0.status == "rejected" }.count
        return (p, a, r)
    }

    @ViewBuilder
    private func participantActionButtons(for p: EventRegistration) -> some View {
        switch p.status {
        case "pending":
            HStack(spacing: 8) {
                Button {
                    approveReject(reg: p, status: "approved")
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                }
                .buttonStyle(.plain)
                Button {
                    approveReject(reg: p, status: "rejected")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.red)
                }
                .buttonStyle(.plain)
            }
        case "approved":
            Button {
                approveReject(reg: p, status: "rejected")
            } label: {
                Label(localized("events_participants_reject"), systemImage: "xmark.circle.fill")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .tint(.red)
        case "rejected":
            Button {
                approveReject(reg: p, status: "approved")
            } label: {
                Label(localized("events_participants_approve_again"), systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .tint(.green)
        default:
            EmptyView()
        }
    }

    private func statusIcon(for status: String) -> String {
        switch status {
        case "approved": return "checkmark.circle.fill"
        case "rejected": return "xmark.circle.fill"
        default: return "clock.fill"
        }
    }

    private func statusColor(for status: String) -> Color {
        switch status {
        case "approved": return .green
        case "rejected": return .red
        default: return DS.Color.brandOrange
        }
    }

    private func loadCoverForDetailIfNeeded() async {
        guard let url = e.coverURL else { return }
        do {
            let data = try await supabase.downloadEventCoverData(publicURL: url)
            if let ui = UIImage(data: data) {
                await MainActor.run { bigImage = ui }
            } else {
                await MainActor.run { coverDetailFailed = true }
            }
        } catch {
            await MainActor.run { coverDetailFailed = true }
        }
    }

    private func loadMyRegistration() async {
        do {
            let reg = try await EventRegistrationService.myRegistration(for: e.id)
            await MainActor.run { myRegistration = reg }
        } catch {}
    }

    private func loadParticipants() async {
        await MainActor.run { participantsLoading = true }
        do {
            let list = try await EventRegistrationService.fetchParticipants(eventId: e.id)
            await MainActor.run {
                participants = list
                participantsLoading = false
            }
        } catch {
            await MainActor.run { participantsLoading = false }
        }
    }

    private func loadApprovedCountIfNeeded() async {
        guard showPublicAttendeeCountLocal else {
            await MainActor.run { approvedCount = nil; approvedCountLoading = false }
            return
        }
        await MainActor.run { approvedCountLoading = true }
        do {
            let n = try await EventRegistrationService.approvedCount(eventId: e.id)
            await MainActor.run {
                approvedCount = n
                approvedCountLoading = false
            }
        } catch {
            await MainActor.run {
                approvedCount = nil
                approvedCountLoading = false
            }
        }
    }

    private func saveShowPublicCount(_ value: Bool) async {
        let revertTo = !value
        await MainActor.run { savingPublicCountToggle = true }
        do {
            try await supabase.client
                .from("events")
                .update(["show_public_attendee_count": value])
                .eq("id", value: e.id.uuidString)
                .execute()
            await MainActor.run { savingPublicCountToggle = false }
        } catch {
            await MainActor.run {
                savingPublicCountToggle = false
                showPublicAttendeeCountLocal = revertTo
            }
        }
    }

    private func joinEvent() {
        guard !isJoining else { return }
        isJoining = true
        Task {
            do {
                let reg = try await EventRegistrationService.join(eventId: e.id)
                await MainActor.run {
                    myRegistration = reg
                    isJoining = false
                    onRegistrationChange?()
                }
                if showPublicAttendeeCountLocal { await loadApprovedCountIfNeeded() }
            } catch {
                await MainActor.run { isJoining = false }
            }
        }
    }

    private func approveReject(reg: EventRegistration, status: String) {
        Task {
            do {
                try await EventRegistrationService.setStatus(registrationId: reg.id, status: status)
                await loadParticipants()
                if showPublicAttendeeCountLocal { await loadApprovedCountIfNeeded() }
            } catch {}
        }
    }

    private func openMaps(for query: String) {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        if let url = URL(string: "http://maps.apple.com/?q=\(encoded)") {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - QR Scanner Sheet (Admin)
private struct EventQRScannerSheet: View {
    let eventId: UUID
    var onScanned: (EventQRPayload, _ approve: Bool) -> Void
    var onCancel: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pendingPayload: EventQRPayload?
    @State private var showActionSheet = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                QRScannerView(
                    onScan: { payload in
                        guard UUID(uuidString: payload.e) == eventId else { return }
                        pendingPayload = payload
                        showActionSheet = true
                    },
                    onCancel: { onCancel(); dismiss() }
                )
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("events_detail_close")) {
                        onCancel()
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
            .confirmationDialog(localized("events_qr_scan_action_title"), isPresented: $showActionSheet) {
                Button(localized("events_qr_approve")) {
                    if let p = pendingPayload {
                        onScanned(p, true)
                        dismiss()
                    }
                }
                Button(localized("events_qr_reject"), role: .destructive) {
                    if let p = pendingPayload {
                        onScanned(p, false)
                        dismiss()
                    }
                }
                Button(localized("events_delete_confirm_cancel"), role: .cancel) {
                    pendingPayload = nil
                }
            } message: {
                Text(localized("events_qr_scan_action_message"))
            }
        }
    }
}

// MARK: - Add Event Sheet
private struct AddEventSheet: View {
    private struct NewEventInsert: Encodable {
        let title: String
        let subtitle: String?
        let location: String?
        let starts_at: String
        let ends_at: String?
        let details: String?
        let status: String
        let show_in_app: Bool
        let show_public_attendee_count: Bool
        let luma_url: String?
        let cover_url: String?
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var supabase: SupabaseManager

    @State private var title: String = ""
    @State private var subtitle: String = ""
    @State private var startDate: Date = Date()
    @State private var endDate: Date = Date().addingTimeInterval(3600)
    @State private var useEndDate: Bool = false
    @State private var location: String = "Arkhaus"
    @State private var details: String = ""
    @State private var externalLink: String = ""
    @State private var coverURLText: String = ""
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var imageData: Data? = nil
    @State private var isSaving: Bool = false
    @State private var showPublicAttendeeCountOnCreate = false
    @State private var saveError: String?

    let onSaved: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(localized("events_form_title"), text: $title)
                        .foregroundColor(DS.Color.text)
                    TextField(localized("events_form_subtitle"), text: $subtitle)
                        .foregroundColor(DS.Color.text)
                } header: {
                    Text(localized("events_form_basic"))
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)

                Section {
                    DatePicker(localized("events_form_start"), selection: $startDate, displayedComponents: [.date, .hourAndMinute])
                    Toggle(localized("events_form_use_end"), isOn: $useEndDate)
                    if useEndDate {
                        DatePicker(localized("events_form_end"), selection: $endDate, displayedComponents: [.date, .hourAndMinute])
                    }
                } header: {
                    Text(localized("events_form_datetime"))
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)
                .tint(.white)

                Section {
                    TextField(localized("events_form_location"), text: $location)
                        .foregroundColor(DS.Color.text)
                } header: {
                    Text(localized("events_form_place"))
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)

                Section {
                    TextEditor(text: $details)
                        .frame(minHeight: 140)
                        .scrollContentBackground(.hidden)
                        .background(DS.Color.card)
                        .foregroundColor(DS.Color.text)
                } header: {
                    Text(localized("events_form_description"))
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)

                Section {
                    VStack(alignment: .leading, spacing: 0) {
                        if let data = imageData, let ui = UIImage(data: data) {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 220)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .cornerRadius(12)
                                .padding(.bottom, 16)
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            Text(localized("events_form_cover_gallery_title"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DS.Color.subtext)
                            PhotosPicker(selection: $pickerItem, matching: .images) {
                                Label(localized("events_form_pick_photo"), systemImage: "photo.on.rectangle.angled")
                                    .font(.body.weight(.medium))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 14)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DS.Color.accent1)
                            .onChange(of: pickerItem) { _, item in
                                guard let item else { return }
                                Task {
                                    if let result = try? await item.loadTransferable(type: ImageFile.self) {
                                        await MainActor.run { imageData = result.data }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())

                        Divider()
                            .padding(.vertical, 18)

                        VStack(alignment: .leading, spacing: 10) {
                            Text(localized("events_form_cover_url_title"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DS.Color.subtext)
                            TextField(localized("events_form_cover_url_placeholder"), text: $coverURLText)
                                .textInputAutocapitalization(.never)
                                .keyboardType(.URL)
                                .autocorrectionDisabled()
                                .foregroundColor(DS.Color.text)
                                .padding(12)
                                .background(DS.Color.bg.opacity(0.6))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(DS.Color.stroke, lineWidth: 1)
                                )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text(localized("events_form_cover"))
                }
                .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 14, trailing: 16))
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)

                Section {
                    TextField("https://…", text: $externalLink)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .foregroundColor(DS.Color.text)
                } header: {
                    Text(localized("events_form_external_link"))
                } footer: {
                    Text(localized("events_form_external_footer"))
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)

                Section {
                    Toggle(localized("events_form_show_public_count"), isOn: $showPublicAttendeeCountOnCreate)
                } footer: {
                    Text(localized("events_form_show_public_count_footer"))
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)
                .tint(DS.Color.accent1)
            }
            .background(DS.Color.bg)
            .tint(DS.Color.accent1)
            .scrollContentBackground(.hidden)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
            .navigationTitle(localized("events_form_nav_title"))
            .alert(localized("events_cover_upload_failed_title"), isPresented: Binding(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )) {
                Button(localized("events_calendar_ok"), role: .cancel) { saveError = nil }
            } message: {
                Text(saveError ?? "")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("events_detail_close")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        HStack(spacing: 8) {
                            Text(localized("common_save"))
                            if isSaving { ProgressView().controlSize(.small) }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DS.Color.accent1)
                    .foregroundColor(SwiftUI.Color(light: .white, dark: .black))
                    .disabled(!isValid || isSaving)
                }
            }
        }
    }

    private var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !isSaving else { return }
        isSaving = true
        let iso = ISO8601DateFormatter()
        let starts = iso.string(from: startDate)
        let ends: String? = useEndDate ? iso.string(from: endDate) : nil
        let sub = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let loc = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let det = details.trimmingCharacters(in: .whitespacesAndNewlines)
        let link = externalLink.trimmingCharacters(in: .whitespacesAndNewlines)
        var lumaURL: String? = nil
        if !link.isEmpty, let u = URL(string: link), ["http","https"].contains(u.scheme?.lowercased() ?? "") {
            lumaURL = u.absoluteString
        }
        let coverURLClean = coverURLText.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            var coverValue: String? = coverURLClean.isEmpty ? nil : coverURLClean
            if coverValue == nil, let data = imageData {
                do {
                    coverValue = try await supabase.uploadEventCover(data)
                } catch {
                    await MainActor.run {
                        saveError = localized("events_cover_upload_failed_body") + "\n\n" + error.localizedDescription
                        isSaving = false
                    }
                    return
                }
            }

            do {
                let payload = NewEventInsert(
                    title: t,
                    subtitle: sub.isEmpty ? nil : sub,
                    location: loc.isEmpty ? "Arkhaus" : loc,
                    starts_at: starts,
                    ends_at: ends,
                    details: det.isEmpty ? nil : det,
                    status: "published",
                    show_in_app: true,
                    show_public_attendee_count: showPublicAttendeeCountOnCreate,
                    luma_url: lumaURL,
                    cover_url: coverValue
                )
                try await supabase.client.from("events").insert(payload).execute()
                await MainActor.run { onSaved(); dismiss() }
            } catch {
#if DEBUG
                print("❌ insert:", error)
#endif
            }
            await MainActor.run { isSaving = false }
        }
    }
}

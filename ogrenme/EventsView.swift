import Supabase
import SwiftUI
import PhotosUI
import EventKit

// MARK: - Model
struct Event: Identifiable, Codable, Equatable {
    let id: UUID
    let title: String
    let date: String
    let location: String
    let lumaURL: URL
    let coverURL: URL?
    let mapQuery: String
    let startDate: Date?
    let endDate: Date?

    // Optional extras
    var details: String?
    var imageData: Data?
}


// MARK: - Screen
struct EventsView: View {
    @EnvironmentObject var supabase: SupabaseManager
    @State private var showingProposalSheet = false
    @State private var showingAddEventSheet = false
    @State private var events: [Event] = []
    @State private var selectedEvent: Event? = nil
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @Environment(\.colorScheme) var systemColorScheme

    var body: some View {
        NavigationStack {
            // Foreground content without background image
            ScrollView {
                LazyVStack(spacing: 20) { // add a bit more space between events
                    ForEach(events, id: \.id) { e in
                        EventRow(e: e, isAdmin: supabase.isAdmin, onDelete: {
                            Task { await deleteEvent(id: e.id) }
                        })
                        .frame(maxWidth: 620, alignment: .center)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedEvent = e
                        }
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
                .preferredColorScheme(preferredColorScheme)
            }
            .task { await loadPublished() }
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
    }

    private func loadPublished() async {
        do {
            let rows: [EventRowDTO] = try await supabase.client
                .from("events")
                .select("id,title,subtitle,location,starts_at,ends_at,cover_url,details,luma_url,status,show_in_app,created_at")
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
                // Prefer explicit column; fallback to a URL inside details
                let lumaURL: URL = {
                    if let s = row.luma_url, let u = URL(string: s) { return u }
                    if let details = row.details, let u = firstURL(in: details) { return u }
                    return URL(string: "https://example.com")!
                }()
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
                    mapQuery: "Terrace, Fulya, Hakkı Yeten Cd. No:13 Kat:18, 34365 Şişli/İstanbul",
                    startDate: startDate,
                    endDate: endDate,
                    details: cleanedDetails,
                    imageData: nil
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
    let e: Event
    let isAdmin: Bool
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
                    .frame(height: 160)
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

            HStack(spacing: 10) {
                let isLuma = e.lumaURL.host?.contains("lu.ma") == true
                Link(destination: e.lumaURL) {
                    HStack(spacing: 8) {
                        Image(systemName: "link.circle.fill")
                                Text(isLuma ? localized("events_view_on_luma") : localized("events_open_link"))
                                    .font(.system(size: 15, weight: .bold))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(DS.Grad.brandGradient)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                    .shadow(color: DS.Color.brandOrange.opacity(0.3), radius: 6, x: 0, y: 3)
                }
                .disabled(isDeleting)

                ShareLink(item: e.lumaURL) {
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
        .task {
            guard loadedImageData == nil else { return }
            guard let url = e.coverURL else { return }
            if let data = loadCoverFromDisk(for: e.id) {
                loadedImageData = data
                return
            }
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                loadedImageData = data
                saveCoverToDisk(data, for: e.id)
            } catch {
                // silently ignore; image is optional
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
    let e: Event
    let isAdmin: Bool
    var onClose: () -> Void
    var onDelete: (() -> Void)?
    @State private var bigImage: UIImage?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let img = bigImage {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 220)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .cornerRadius(14)
                    } else if let url = e.coverURL {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .empty:
                                ZStack {
                                    RoundedRectangle(cornerRadius: 14).fill(DS.Color.card)
                                    ProgressView()
                                }
                                .frame(height: 220)
                            case .success(let image):
                                image
                                    .resizable()
                                    .scaledToFill()
                                    .frame(height: 220)
                                    .frame(maxWidth: .infinity)
                                    .clipped()
                                    .cornerRadius(14)
                            case .failure:
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(DS.Color.card)
                                    .frame(height: 220)
                            @unknown default:
                                EmptyView()
                            }
                        }
                    }

                    Text(e.title)
                        .font(.title2.weight(.bold))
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

                    if let details = e.details, !details.isEmpty {
                        Text(details)
                            .font(.body)
                            .foregroundStyle(DS.Color.text)
                    }

                    HStack(spacing: 10) {
                        let isLuma = e.lumaURL.host?.contains("lu.ma") == true
                        Link(destination: e.lumaURL) {
                            HStack(spacing: 8) {
                                Image(systemName: "link.circle.fill")
                                Text(isLuma ? localized("events_view_on_luma") : localized("events_open_link"))
                                    .font(.system(size: 15, weight: .bold))
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(DS.Grad.brandGradient)
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                            .shadow(color: DS.Color.brandOrange.opacity(0.3), radius: 8, x: 0, y: 4)
                        }

                        ShareLink(item: e.lumaURL) {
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
        }
    }

    private func openMaps(for query: String) {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        if let url = URL(string: "http://maps.apple.com/?q=\(encoded)") {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Add Event Sheet
private struct AddEventSheet: View {
    private struct NewEventInsert: Encodable {
        let title: String
        let location: String?
        let starts_at: String
        let details: String?
        let status: String
        let show_in_app: Bool
        let luma_url: String?
        let cover_url: String?
    }

    // Storage bucket configuration
    private let coversBucket = "event-covers" // make sure this bucket exists and is public
    private func detectMimeAndExt(for data: Data) -> (mime: String, ext: String) {
        // very small signature check (PNG/JPEG), default jpeg
        if data.count >= 8 {
            let header = [UInt8](data.prefix(8))
            // PNG: 89 50 4E 47 0D 0A 1A 0A
            if header[0] == 0x89 && header[1] == 0x50 && header[2] == 0x4E && header[3] == 0x47 {
                return ("image/png", "png")
            }
        }
        if data.count >= 3 {
            let header3 = [UInt8](data.prefix(3))
            // JPG: FF D8 FF
            if header3[0] == 0xFF && header3[1] == 0xD8 && header3[2] == 0xFF {
                return ("image/jpeg", "jpg")
            }
        }
        return ("image/jpeg", "jpg")
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var supabase: SupabaseManager

    // Fixed location and map for all events
    private let fixedLocation = "Arkhaus"
    private let fixedMapQuery = "Terrace, Fulya, Hakkı Yeten Cd. No:13 Kat:18, 34365 Şişli/İstanbul"

    // Form fields
    @State private var title: String = ""
    @State private var lumaLink: String = ""
    @State private var startDate: Date = Date()
    @State private var details: String = ""
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var imageData: Data? = nil

    // Callback
    let onSaved: () -> Void
    @State private var coverURLText: String = ""
    @State private var isSaving: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Etkinlik Bilgileri") {
                    TextField("Etkinlik Adı", text: $title)
                        .foregroundColor(DS.Color.text)
                    TextField("Luma Linki (https://…)", text: $lumaLink)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .foregroundColor(DS.Color.text)
                    TextField("Kapak Görseli URL (opsiyonel, https://…)", text: $coverURLText)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .foregroundColor(DS.Color.text)
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)
                Section("Tarih ve Saat") {
                    DatePicker("Başlangıç", selection: $startDate, displayedComponents: [.date, .hourAndMinute])
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)
                .tint(.white)
                Section("Konum") {
                    HStack {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundColor(DS.Color.accent1)
                        Text(fixedLocation)
                            .foregroundColor(DS.Color.text)
                    }
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)
                Section("Fotoğraf") {
                    VStack(alignment: .leading, spacing: 8) {
                        if let data = imageData, let ui = UIImage(data: data) {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 180)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .cornerRadius(12)
                        } else {
                            Text("Bir kapak fotoğrafı ekleyin (opsiyonel)")
                                .font(.footnote)
                                .foregroundColor(DS.Color.subtext)
                        }
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label("Fotoğraf Seç", systemImage: "photo")
                        }
                        .onChange(of: pickerItem) { _, newItem in
                            guard let item = newItem else { return }
                            Task {
                                if let data = try? await item.loadTransferable(type: Data.self) {
                                    await MainActor.run { self.imageData = data }
                                }
                            }
                        }
                    }
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)
                Section("Açıklama") {
                    TextEditor(text: $details)
                        .frame(minHeight: 120)
                        .scrollContentBackground(.hidden)
                        .background(DS.Color.card)
                        .foregroundColor(DS.Color.text)
                }
                .listRowBackground(DS.Color.card)
                .foregroundStyle(DS.Color.text)
            }
            .background(DS.Color.bg)
            .tint(DS.Color.accent1)
            .scrollContentBackground(.hidden)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(DS.Color.bg, for: .navigationBar)
            .navigationTitle("Yeni Etkinlik")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        HStack(spacing: 8) {
                            Text("Kaydet")
                            if isSaving {
                                ProgressView()
                                    .controlSize(.small)
                            }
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
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard let url = URL(string: lumaLink.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(url.scheme?.lowercased()) else { return false }
        return true
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        guard let luma = URL(string: lumaLink.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(luma.scheme?.lowercased()) else { return }
        if isSaving { return }
        isSaving = true
        let iso = ISO8601DateFormatter()
        let starts = iso.string(from: startDate)
        let extra = details.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullDetails = extra.isEmpty ? nil : extra
        let coverURLClean = coverURLText.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            var coverValue: String? = coverURLClean.isEmpty ? nil : coverURLClean

            // If no cover URL provided but a local image is picked, upload it to Storage and use its public URL
            if coverValue == nil, let data = self.imageData {
                let (mime, ext) = detectMimeAndExt(for: data)
                let objectPath = "events/\(UUID().uuidString).\(ext)"
                do {
                    try  await supabase.client.storage
                        .from(coversBucket)
                        .upload(objectPath, data: data, options: .init(contentType: mime, upsert: true))
                    // build public URL (bucket must be public)
                    coverValue = try supabase.client.storage
                        .from(coversBucket)
                        .getPublicURL(path: objectPath)
                        .absoluteString
                } catch {
#if DEBUG
                    print("❌ storage upload error:", error.localizedDescription)
#endif
                }
            }

            do {
                let payload = NewEventInsert(
                    title: trimmedTitle,
                    location: fixedLocation,
                    starts_at: starts,
                    details: fullDetails,
                    status: "published",
                    show_in_app: true,
                    luma_url: luma.absoluteString,
                    cover_url: coverValue
                )
                try await supabase.client
                    .from("events")
                    .insert(payload)
                    .execute()
                await MainActor.run {
                    onSaved()
                    dismiss()
                }
                await MainActor.run { isSaving = false }
            } catch {
#if DEBUG
                print("❌ insert event error:", error.localizedDescription)
#endif
                await MainActor.run { isSaving = false }
            }
        }
    }
}

//
//  EventRegistrationService.swift
//  ogrenme
//
//  Etkinlik QR Katılım Sistemi — Supabase event_registrations CRUD
//

import Foundation
import Supabase

// MARK: - Model
struct EventRegistration: Identifiable, Codable, Equatable {
    let id: UUID
    let eventId: UUID
    let userId: UUID
    var status: String  // "pending" | "approved" | "rejected"
    let qrToken: String
    let createdAt: Date
    var updatedAt: Date?
    var displayName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case eventId = "event_id"
        case userId = "user_id"
        case status
        case qrToken = "qr_token"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case displayName = "display_name"
    }
}

// MARK: - QR Payload (QR kod içeriği)
struct EventQRPayload: Codable {
    let e: String  // event_id
    let u: String  // user_id
    let t: String  // qr_token
}

// MARK: - Service
@MainActor
enum EventRegistrationService {
    private static var client: SupabaseClient { SupabaseManager.shared.client }

    /// Kullanıcı etkinliğe katılım talebi oluşturur. QR token otomatik üretilir.
    static func join(eventId: UUID) async throws -> EventRegistration {
        guard let userId = client.auth.currentUser?.id else {
            throw NSError(domain: "EventRegistrationService", code: 401,
                         userInfo: [NSLocalizedDescriptionKey: "Giriş yapılmadan katılım talebi oluşturulamaz."])
        }
        let qrToken = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16).lowercased()
        struct InsertPayload: Encodable {
            let event_id: UUID
            let user_id: UUID
            let status: String
            let qr_token: String
        }
        let payload = InsertPayload(
            event_id: eventId,
            user_id: userId,
            status: "pending",
            qr_token: String(qrToken)
        )
        struct InsertRow: Decodable {
            let id: UUID
            let event_id: UUID
            let user_id: UUID
            let status: String
            let qr_token: String
            let created_at: String
        }
        let rows: [InsertRow] = try await client
            .from("event_registrations")
            .insert(payload)
            .select()
            .execute()
            .value
        guard let row = rows.first else {
            throw NSError(domain: "EventRegistrationService", code: -1,
                         userInfo: [NSLocalizedDescriptionKey: "Kayıt oluşturuldu ancak yanıt alınamadı."])
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let created = iso.date(from: row.created_at) ?? Date()
        return EventRegistration(
            id: row.id,
            eventId: row.event_id,
            userId: row.user_id,
            status: row.status,
            qrToken: row.qr_token,
            createdAt: created,
            updatedAt: nil,
            displayName: nil
        )
    }

    /// Mevcut kullanıcının belirli bir etkinlik için kaydını getirir (varsa).
    static func myRegistration(for eventId: UUID) async throws -> EventRegistration? {
        guard let userId = client.auth.currentUser?.id else { return nil }
        struct Row: Decodable {
            let id: UUID
            let event_id: UUID
            let user_id: UUID
            let status: String
            let qr_token: String
            let created_at: String
            let updated_at: String?
        }
        let rows: [Row] = try await client
            .from("event_registrations")
            .select()
            .eq("event_id", value: eventId)
            .eq("user_id", value: userId)
            .limit(1)
            .execute()
            .value
        guard let row = rows.first else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let created = iso.date(from: row.created_at) ?? Date()
        let updated = row.updated_at.flatMap { iso.date(from: $0) }
        return EventRegistration(
            id: row.id,
            eventId: row.event_id,
            userId: row.user_id,
            status: row.status,
            qrToken: row.qr_token,
            createdAt: created,
            updatedAt: updated,
            displayName: nil
        )
    }

    /// Mevcut kullanıcının tüm kayıtlarını getirir (profil "Etkinlik QR Kodlarım" için).
    static func myRegistrations() async throws -> [EventRegistration] {
        guard let userId = client.auth.currentUser?.id else { return [] }
        struct Row: Decodable {
            let id: UUID
            let event_id: UUID
            let user_id: UUID
            let status: String
            let qr_token: String
            let created_at: String
            let updated_at: String?
        }
        let rows: [Row] = try await client
            .from("event_registrations")
            .select()
            .eq("user_id", value: userId)
            .order("created_at", ascending: false)
            .execute()
            .value
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return rows.map { row in
            let created = iso.date(from: row.created_at) ?? Date()
            let updated = row.updated_at.flatMap { iso.date(from: $0) }
            return EventRegistration(
                id: row.id,
                eventId: row.event_id,
                userId: row.user_id,
                status: row.status,
                qrToken: row.qr_token,
                createdAt: created,
                updatedAt: updated,
                displayName: nil
            )
        }
    }

    /// Admin: Belirli etkinliğin katılımcılarını getirir. display_name için profiles ayrı çekilir.
    static func fetchParticipants(eventId: UUID) async throws -> [EventRegistration] {
        struct Row: Decodable {
            let id: UUID
            let event_id: UUID
            let user_id: UUID
            let status: String
            let qr_token: String
            let created_at: String
            let updated_at: String?
        }
        let rows: [Row] = try await client
            .from("event_registrations")
            .select()
            .eq("event_id", value: eventId)
            .order("created_at", ascending: false)
            .execute()
            .value
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let userIds = Set(rows.map { $0.user_id })
        var names: [UUID: String] = [:]
        if !userIds.isEmpty {
            struct ProfileRow: Decodable { let id: UUID; let display_name: String?; let username: String? }
            let profiles: [ProfileRow] = (try? await client
                .from("profiles")
                .select("id,display_name,username")
                .in("id", values: Array(userIds))
                .execute()
                .value) ?? []
            for p in profiles {
                names[p.id] = p.display_name ?? p.username ?? p.id.uuidString.prefix(8).description
            }
        }
        return rows.map { row in
            let created = iso.date(from: row.created_at) ?? Date()
            let updated = row.updated_at.flatMap { iso.date(from: $0) }
            let name = names[row.user_id] ?? String(row.user_id.uuidString.prefix(8))
            return EventRegistration(
                id: row.id,
                eventId: row.event_id,
                userId: row.user_id,
                status: row.status,
                qrToken: row.qr_token,
                createdAt: created,
                updatedAt: updated,
                displayName: name
            )
        }
    }

    /// Herkese açık: onaylı katılımcı sayısı (isim yok). RPC SECURITY DEFINER.
    static func approvedCount(eventId: UUID) async throws -> Int {
        struct Params: Encodable {
            let p_event_id: UUID
        }
        struct Row: Decodable {
            let approved_count: Int
        }
        let rows: [Row] = try await client
            .rpc("event_approved_count", params: Params(p_event_id: eventId))
            .execute()
            .value
        return rows.first?.approved_count ?? 0
    }

    /// Admin: Kaydı onayla veya reddet.
    static func setStatus(registrationId: UUID, status: String) async throws {
        guard status == "approved" || status == "rejected" else { return }
        try await client
            .from("event_registrations")
            .update(["status": status])
            .eq("id", value: registrationId)
            .execute()
    }

    /// Admin: QR payload ile kaydı bul ve güncelle. event_id, user_id, qr_token eşleşmeli.
    static func processQRPayload(eventId: UUID, userId: UUID, qrToken: String, newStatus: String) async throws -> Bool {
        guard newStatus == "approved" || newStatus == "rejected" else { return false }
        struct Row: Decodable { let id: UUID }
        let rows: [Row] = try await client
            .from("event_registrations")
            .select("id")
            .eq("event_id", value: eventId)
            .eq("user_id", value: userId)
            .eq("qr_token", value: qrToken)
            .limit(1)
            .execute()
            .value
        guard let row = rows.first else { return false }
        try await setStatus(registrationId: row.id, status: newStatus)
        return true
    }

    /// QR kod için JSON string üretir.
    static func qrPayloadString(eventId: UUID, userId: UUID, qrToken: String) -> String {
        let payload = EventQRPayload(e: eventId.uuidString, u: userId.uuidString, t: qrToken)
        let data = (try? JSONEncoder().encode(payload)) ?? Data()
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}

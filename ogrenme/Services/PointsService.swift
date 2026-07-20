//
//  PointsService.swift
//  ogrenme
//
//  Supabase RPC: claim_points_daily_login, claim_points_session, claim_points_daily_game
//  Etkinlik onayı puanı sunucu trigger ile (supabase_points_system.sql)
//

import Foundation
import Supabase

extension Notification.Name {
    static let arkhausPointsDidUpdate = Notification.Name("arkhausPointsDidUpdate")
}

@MainActor
enum PointsService {
    private static var client: SupabaseClient { SupabaseManager.shared.client }

    struct ClaimRow: Decodable {
        let ok: Bool
        let points_awarded: Int
        let total_points: Int
    }

    /// Günlük ilk açılışta (UTC) bir kez +5.
    static func claimDailyLoginPoints() async {
        guard client.auth.currentUser != nil else { return }
        do {
            let rows: [ClaimRow] = try await client
                .rpc("claim_points_daily_login")
                .execute()
                .value
            if rows.first?.ok == true {
                NotificationCenter.default.post(name: .arkhausPointsDidUpdate, object: nil)
            }
        } catch {
#if DEBUG
            print("⚠️ claim_points_daily_login:", error.localizedDescription)
#endif
        }
    }

    /// Aktif oturumda 5 dakikada bir sunucu tarafından +15 (rate limit RPC içinde).
    static func claimSessionPoints() async {
        guard client.auth.currentUser != nil else { return }
        do {
            let rows: [ClaimRow] = try await client
                .rpc("claim_points_session")
                .execute()
                .value
            if rows.first?.ok == true {
                NotificationCenter.default.post(name: .arkhausPointsDidUpdate, object: nil)
            }
        } catch {
#if DEBUG
            print("⚠️ claim_points_session:", error.localizedDescription)
#endif
        }
    }

    /// Günde bir kez mini oyun oynanınca +10.
    static func claimDailyGamePoints() async {
        guard client.auth.currentUser != nil else { return }
        do {
            let rows: [ClaimRow] = try await client
                .rpc("claim_points_daily_game")
                .execute()
                .value
            if rows.first?.ok == true {
                NotificationCenter.default.post(name: .arkhausPointsDidUpdate, object: nil)
            }
        } catch {
#if DEBUG
            print("⚠️ claim_points_daily_game:", error.localizedDescription)
#endif
        }
    }
}

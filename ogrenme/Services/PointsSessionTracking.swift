//
//  PointsSessionTracking.swift
//  ogrenme
//
//  Uygulama ön plandayken periyodik olarak claim_points_session RPC çağrılır (5 dk aralık sunucuda da sınırlı).
//

import SwiftUI

struct PointsSessionTrackingModifier: ViewModifier {
    @EnvironmentObject private var supa: SupabaseManager
    @Environment(\.scenePhase) private var scenePhase
    @State private var sessionTimer: Timer?

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase) { _, new in
                if new == .active, supa.isAuthenticated {
                    Task {
                        await PointsService.claimDailyLoginPoints()
                        await PointsService.claimSessionPoints()
                    }
                    startTimer()
                } else {
                    stopTimer()
                }
            }
            .onChange(of: supa.isAuthenticated) { _, auth in
                if auth, scenePhase == .active {
                    Task {
                        await PointsService.claimDailyLoginPoints()
                        await PointsService.claimSessionPoints()
                    }
                    startTimer()
                } else if !auth {
                    stopTimer()
                }
            }
            .onAppear {
                if scenePhase == .active, supa.isAuthenticated {
                    Task {
                        await PointsService.claimDailyLoginPoints()
                        await PointsService.claimSessionPoints()
                    }
                    startTimer()
                }
            }
    }

    private func startTimer() {
        stopTimer()
        let t = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in
            Task { @MainActor in
                await PointsService.claimSessionPoints()
            }
        }
        sessionTimer = t
        RunLoop.main.add(t, forMode: .common)
    }

    private func stopTimer() {
        sessionTimer?.invalidate()
        sessionTimer = nil
    }
}

extension View {
    func pointsSessionTracking() -> some View {
        modifier(PointsSessionTrackingModifier())
    }
}

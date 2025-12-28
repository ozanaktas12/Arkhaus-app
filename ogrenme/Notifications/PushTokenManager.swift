//
//  PushTokenManager.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 19.09.2025.
//

import Foundation

/// Remote push'a geçtiğimizde APNs token'ını saklamak ve backend'e göndermek için basit bir katman.
final class PushTokenManager {
    static let shared = PushTokenManager()
    private init() {}

    private(set) var apnsToken: String?

    /// AppDelegate'den çağrılacak.
    func updateAPNsToken(_ token: String) {
        apnsToken = token
        // TODO: Developer hesabı geldiğinde backend'e POST et:
        // örn: POST /api/registerDevice { token, platform: "ios" }
        // Backend URL'ini hazır olduğunda buraya ekleyeceğiz.
        #if DEBUG
        print("[PushTokenManager] APNs token:", token)
        #endif
    }
}

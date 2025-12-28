//
//  ogrenmeApp.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 28.08.2025.
//

import SwiftUI
import GoogleSignIn
import ReownAppKit

@main
struct ogrenmeApp: App {
    
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(SupabaseManager.shared)
                .onOpenURL { url in

                    // Google Sign-In callback
                    GIDSignIn.sharedInstance.handle(url)
                }
        }
    }
}

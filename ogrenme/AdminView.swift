//
//  AdminView.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 15.10.2025.
//


import SwiftUI

// MARK: - Root Admin Screen
struct AdminView: View {
    @AppStorage("userPreferredColorScheme") private var userPreferredColorScheme: String = "system"
    @Environment(\.colorScheme) var systemColorScheme
    
    var body: some View {
        NavigationStack {
            ZStack {
                DS.Color.bg.ignoresSafeArea()
                
                List {
                    NavigationLink("Manage Announcements") { AdminAnnouncementsView() }
                        .listRowBackground(DS.Color.card)
                    NavigationLink("User Roles") { AdminRolesView() }
                        .listRowBackground(DS.Color.card)
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Admin")
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarBackground(DS.Color.bg, for: .navigationBar)
        .toolbarColorScheme(colorSchemeForToolbar, for: .navigationBar)
        .tint(DS.Color.accent1)
        .preferredColorScheme(preferredColorScheme)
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

// MARK: - Announcements (stub)
struct AdminAnnouncementsView: View {
    var body: some View {
        Text("Announcements Manager")
            .font(.title3)
            .foregroundColor(DS.Color.text)
            .padding()
            .navigationTitle("Announcements")
            .background(DS.Color.bg)
    }
}

// MARK: - User Roles (stub)
struct AdminRolesView: View {
    var body: some View {
        Text("User Roles")
            .font(.title3)
            .foregroundColor(DS.Color.text)
            .padding()
            .navigationTitle("User Roles")
            .background(DS.Color.bg)
    }
}

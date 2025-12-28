//
//  LocalizationHelper.swift
//  ogrenme
//
//  Created for custom app language switching
//

import Foundation

/// Custom localization that respects the app's language setting
enum AppLocalization {
    static func localize(_ key: String, comment: String = "") -> String {
        // Get the user's selected language
        let language = UserDefaults.standard.string(forKey: "appLanguage") ?? "tr"
        
        // Get the bundle for the selected language
        guard let path = Bundle.main.path(forResource: language, ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            // Fallback to main bundle if language bundle not found
            return NSLocalizedString(key, bundle: .main, comment: comment)
        }
        
        // Return localized string from the selected language bundle
        return NSLocalizedString(key, bundle: bundle, comment: comment)
    }
}

/// Global helper function
func localized(_ key: String, comment: String = "") -> String {
    AppLocalization.localize(key, comment: comment)
}

/// String extension for easier use
extension String {
    var localized: String {
        AppLocalization.localize(self)
    }
    
    func localized(comment: String = "") -> String {
        AppLocalization.localize(self, comment: comment)
    }
}


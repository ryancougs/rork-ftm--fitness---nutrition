//
//  Theme.swift
//  FTMFitnessNutrition
//

import SwiftUI

/// Centralized design tokens for FTMFitnessNutrition.
/// Warm light theme (Dec 2026): warm off-white canvas (#F7F5F2), white cards
/// with a soft shadow, deep navy text (#141A2E) instead of black, and a rich
/// trans blue (#2A9FD8) as the single action color. Trans pink (#E88AA0)
/// appears only as small highlights and, with blue, in the home-header wash.
/// Every color in the app resolves here. The app is locked to light mode in
/// FTMFitnessNutritionApp so system sheets, menus and nav titles match.
enum TF {
    // MARK: Surfaces
    static let bg = Color(red: 0.969, green: 0.961, blue: 0.949)        // #F7F5F2 warm canvas
    static let card = Color.white                                       // #FFFFFF card
    static let input = Color(red: 0.945, green: 0.933, blue: 0.918)     // #F1EEEA fields, chips, rows
    static let border = Color(red: 0.914, green: 0.894, blue: 0.867)    // #E9E4DD soft hairlines
    static let shadow = Color(red: 0.078, green: 0.102, blue: 0.180).opacity(0.06) // navy-tinted card shadow

    // MARK: Accents
    static let blue = Color(red: 0.165, green: 0.624, blue: 0.847)      // #2A9FD8 primary action
    static let pink = Color(red: 0.910, green: 0.541, blue: 0.627)      // #E88AA0 small highlights only

    // MARK: Text
    static let text = Color(red: 0.078, green: 0.102, blue: 0.180)      // #141A2E deep navy
    static let textSecondary = Color(red: 0.420, green: 0.439, blue: 0.522) // #6B7085
    /// Text/icons placed on a blue or other filled accent.
    static let onAccent = Color.white

    // MARK: Status (deepened so they read on white)
    static let success = Color(red: 0.133, green: 0.647, blue: 0.357)   // #22A55B
    static let warning = Color(red: 0.898, green: 0.604, blue: 0.043)   // #E59A0B
    static let danger = Color(red: 0.898, green: 0.282, blue: 0.302)    // #E5484D

    // MARK: Semantic aliases
    static let hunger = warning
    static let protein = success
    static let carbs = warning
    static let fat = pink
    static let cal = blue

    /// The single blue+pink gradient — used only on the home header (with the logo).
    static let accentGradient = LinearGradient(
        colors: [blue.opacity(0.14), pink.opacity(0.12)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Solid hero cards (Train, Profile, Community, Check-in): blue into a
    /// deeper blue, white text on top.
    static let heroGradient = LinearGradient(
        colors: [Color(red: 0.200, green: 0.659, blue: 0.886), Color(red: 0.118, green: 0.475, blue: 0.769)], // #33A8E2 -> #1E79C4
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // MARK: Spacing scale (4 / 8 / 12 / 16 / 24 / 32)
    static let space1: CGFloat = 4
    static let space2: CGFloat = 8
    static let space3: CGFloat = 12
    static let space4: CGFloat = 16
    static let space5: CGFloat = 24
    static let space6: CGFloat = 32

    // MARK: Corners (12–16)
    static let cornerL: CGFloat = 16
    static let cornerM: CGFloat = 14
    static let cornerS: CGFloat = 12
}

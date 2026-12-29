//
//  WinsView.swift
//  FTMFitnessNutrition
//

import SwiftUI
import UIKit

// MARK: - Your wins (streak, this week, badges)

struct WinsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                WinsContent()
                    .padding(16)
            }
            .background(TF.bg.ignoresSafeArea())
            .navigationTitle("Your wins")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(TF.blue)
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

struct WinsContent: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let stats = app.winsCalculator.stats
        VStack(alignment: .leading, spacing: 16) {
            TFHeroBanner {
                HStack(spacing: 14) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 34))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stats.currentStreak == 0 ? "Start a streak today" : "\(stats.currentStreak)-day tracking streak")
                            .font(.title3.weight(.bold))
                        Text(stats.longestStreak == 0 ? "Log any food to begin." : "Your longest: \(stats.longestStreak) \(stats.longestStreak == 1 ? "day" : "days")")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }
            WeekSummaryCard(title: "This week so far", summary: app.thisWeekSummary)
            if app.lastWeekSummary.hasActivity {
                WeekSummaryCard(title: "Last week", summary: app.lastWeekSummary)
            }
            Text("Badges")
                .font(.title3.weight(.bold))
                .foregroundStyle(TF.text)
                .padding(.top, 4)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Badge.allCases) { badge in
                    badgeTile(badge)
                }
            }
        }
    }

    private func badgeTile(_ badge: Badge) -> some View {
        let earned = app.wins.earned[badge.rawValue] != nil
        return VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(earned ? TF.blue : TF.input)
                    .frame(width: 48, height: 48)
                Image(systemName: earned ? badge.icon : "lock.fill")
                    .foregroundStyle(earned ? TF.onAccent : TF.textSecondary)
            }
            Text(badge.title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(earned ? TF.text : TF.textSecondary)
            Text(badge.goal)
                .font(.caption2)
                .foregroundStyle(TF.textSecondary)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 136)
        .background(RoundedRectangle(cornerRadius: TF.cornerM).fill(TF.card))
        .overlay(RoundedRectangle(cornerRadius: TF.cornerM).strokeBorder(TF.border, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.title), \(earned ? "earned" : "locked"). \(badge.goal)")
    }
}

// MARK: - Week summary

struct WeekSummaryCard: View {
    @Environment(AppModel.self) private var app
    let title: String
    let summary: WeekSummary

    var body: some View {
        TFCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(TF.textSecondary)
                Text(summary.headline)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(TF.text)
                    .fixedSize(horizontal: false, vertical: true)
                WeekStatTiles(summary: summary)
                ForEach(summary.records.prefix(5), id: \.self) { record in
                    HStack(spacing: 8) {
                        Image(systemName: "trophy.fill")
                            .foregroundStyle(TF.warning)
                        Text(record.exercise)
                            .foregroundStyle(TF.text)
                        Spacer(minLength: 8)
                        Text(app.recordLabel(record))
                            .fontWeight(.semibold)
                            .foregroundStyle(TF.text)
                    }
                    .font(.footnote)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct WeekStatTiles: View {
    let summary: WeekSummary

    var body: some View {
        HStack(spacing: 8) {
            tile("\(summary.workouts)/\(summary.plannedWorkouts)", "workouts", TF.blue)
            tile("\(summary.records.count)", summary.records.count == 1 ? "new PR" : "new PRs", TF.warning)
            tile("\(summary.proteinDays)/7", "protein", TF.protein)
            tile("\(summary.trackedDays)/7", "tracked", TF.pink)
        }
    }

    private func tile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline.weight(.heavy))
                .foregroundStyle(color)
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(TF.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10).fill(TF.input))
        .accessibilityElement(children: .combine)
    }
}

/// Opens once at the start of a new week with last week's results.
struct WeeklySummarySheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "star.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(TF.blue)
                .padding(.top, 28)
            Text("Your week in review")
                .font(.title2.weight(.bold))
                .foregroundStyle(TF.text)
            WeekSummaryCard(title: "Last week", summary: app.lastWeekSummary)
            Text("New week, new wins. Keep going.")
                .font(.subheadline)
                .foregroundStyle(TF.textSecondary)
            Spacer(minLength: 0)
            TFButton(title: "Let's go", systemImage: nil, style: .primary) { dismiss() }
        }
        .padding(20)
        .background(TF.bg.ignoresSafeArea())
    }
}

// MARK: - Celebrations

/// Shows queued celebrations one at a time on top of the tabs.
struct CelebrationOverlay: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        ZStack(alignment: .top) {
            if let current = app.celebrations.first {
                switch current.style {
                // Pinned to the top; without the frame it sits mid-screen.
                case .toast: toast(current).frame(maxHeight: .infinity, alignment: .top)
                case .full: full(current)
                }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: app.celebrations.first?.id)
    }

    private func dismiss(_ celebration: Celebration) {
        app.celebrations.removeAll { $0.id == celebration.id }
    }

    private func toast(_ c: Celebration) -> some View {
        Button { dismiss(c) } label: {
            HStack(spacing: 12) {
                Image(systemName: c.icon)
                    .font(.title3)
                    .foregroundStyle(TF.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(TF.text)
                    Text(c.message)
                        .font(.footnote)
                        .foregroundStyle(TF.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: TF.cornerL)
                    .fill(TF.card)
                    .shadow(color: .black.opacity(0.15), radius: 14, y: 6)
            )
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .buttonStyle(.plain)
        .transition(.move(edge: .top).combined(with: .opacity))
        .id(c.id)
        .task {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            dismiss(c)
        }
    }

    private func full(_ c: Celebration) -> some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { dismiss(c) }
            CelebrationCard(celebration: c) { dismiss(c) }
                .padding(28)
            ConfettiView()
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .transition(.opacity)
        .id(c.id)
        .accessibilityAddTraits(.isModal)
        .task { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }
}

struct CelebrationCard: View {
    let celebration: Celebration
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(TF.heroGradient).frame(width: 88, height: 88)
                Image(systemName: celebration.icon)
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(TF.onAccent)
            }
            Text(celebration.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(TF.text)
                .multilineTextAlignment(.center)
            Text(celebration.message)
                .font(.subheadline)
                .foregroundStyle(TF.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            TFButton(title: "Keep going", systemImage: nil, style: .primary, action: onDone)
                .padding(.top, 4)
        }
        .padding(24)
        .background(RoundedRectangle(cornerRadius: 24).fill(TF.card))
    }
}

/// A few seconds of falling confetti. Nothing moves with Reduce Motion on.
struct ConfettiView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Piece {
        let x = Double.random(in: 0...1)
        let delay = Double.random(in: 0...0.8)
        let speed = Double.random(in: 0.35...0.6)
        let sway = Double.random(in: 8...30)
        let spin = Double.random(in: 1...4)
        let color = [TF.blue, TF.pink, TF.warning, TF.success].randomElement() ?? TF.blue
    }

    @State private var pieces = (0..<70).map { _ in Piece() }
    @State private var start = Date()
    @State private var finished = false

    var body: some View {
        if !reduceMotion && !finished {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let elapsed = timeline.date.timeIntervalSince(start)
                    for piece in pieces {
                        let t = elapsed - piece.delay
                        guard t > 0 else { continue }
                        let y = t * piece.speed * size.height - 20
                        guard y < size.height + 20 else { continue }
                        var copy = context
                        copy.translateBy(x: piece.x * size.width + sin(t * 3) * piece.sway, y: y)
                        copy.rotate(by: .radians(t * piece.spin))
                        copy.fill(Path(CGRect(x: -4, y: -6, width: 8, height: 12)), with: .color(piece.color))
                    }
                }
            }
            .task {
                try? await Task.sleep(for: .seconds(4))
                finished = true
            }
        }
    }
}

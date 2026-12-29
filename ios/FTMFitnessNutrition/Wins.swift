//
//  Wins.swift
//  FTMFitnessNutrition
//
//  Streaks, personal records, badges and the weekly summary. Everything is
//  worked out from the food and workout logs already on the phone. Rewards
//  are for showing up (logging, training, protein), never for eating less.
//

import Foundation

// MARK: - Saved state

struct WinsState: Codable, Equatable {
    /// Badge id → day it was earned. Kept even if the logs change later.
    var earned: [String: String] = [:]
    /// Exercise id → name for everything ever logged. Rebuilding a plan gives
    /// exercises new ids, and the same lift can sit on two days of a plan, so
    /// records are matched by name.
    var exerciseNames: [String: String] = [:]
    /// Monday (yyyy-MM-dd) of the last week whose summary was shown.
    var lastSummaryWeek: String? = nil
}

// MARK: - Results

struct PersonalRecord: Equatable, Hashable {
    let day: String
    let exercise: String
    let weight: Double   // kg, 0 = bodyweight
    let reps: Int
}

struct WeekSummary: Equatable {
    let start: Date
    let workouts: Int
    let plannedWorkouts: Int
    let sets: Int
    let records: [PersonalRecord]
    let proteinDays: Int
    let trackedDays: Int

    var hasActivity: Bool { workouts > 0 || trackedDays > 0 }

    /// Leads with the best thing that happened.
    var headline: String {
        if plannedWorkouts > 0, workouts >= plannedWorkouts, trackedDays == 7 { return "A perfect week" }
        if records.count == 1 { return "You hit a new personal record" }
        if records.count > 1 { return "You hit \(records.count) new personal records" }
        if plannedWorkouts > 0, workouts >= plannedWorkouts { return "You did every planned workout" }
        if trackedDays == 7 { return "You tracked every single day" }
        if proteinDays >= 5 { return "You hit your protein \(proteinDays) days out of 7" }
        if workouts > 0 { return workouts == 1 ? "You got a workout in" : "You trained \(workouts) times" }
        if trackedDays > 0 { return trackedDays == 1 ? "You started tracking" : "You tracked \(trackedDays) days" }
        return "A fresh week"
    }
}

struct WinsStats: Equatable {
    var workouts = 0
    var records = 0
    var currentStreak = 0
    var longestStreak = 0
    var bestProteinWeek = 0
    var bestTrainingWeek = 0
}

struct Celebration: Identifiable, Equatable {
    enum Style { case toast, full }
    let id = UUID()
    let style: Style
    let icon: String
    let title: String
    let message: String
}

// MARK: - Badges

enum Badge: String, CaseIterable, Identifiable {
    case firstWorkout, workouts10, workouts25, workouts50, workouts100
    case fullTrainingWeek
    case firstRecord, records10, records25
    case streak3, streak7, streak14, streak30, streak100
    case proteinWeek

    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstWorkout: "First workout"
        case .workouts10: "10 workouts"
        case .workouts25: "25 workouts"
        case .workouts50: "50 workouts"
        case .workouts100: "100 workouts"
        case .fullTrainingWeek: "Full training week"
        case .firstRecord: "First PR"
        case .records10: "10 PRs"
        case .records25: "25 PRs"
        case .streak3: "3-day streak"
        case .streak7: "Full week streak"
        case .streak14: "2-week streak"
        case .streak30: "30-day streak"
        case .streak100: "100-day streak"
        case .proteinWeek: "Protein week"
        }
    }

    /// How to earn it, shown while it's locked.
    var goal: String {
        switch self {
        case .firstWorkout: "Finish your first session"
        case .workouts10: "Train 10 times"
        case .workouts25: "Train 25 times"
        case .workouts50: "Train 50 times"
        case .workouts100: "Train 100 times"
        case .fullTrainingWeek: "Do every planned workout in a week"
        case .firstRecord: "Beat your best on any exercise"
        case .records10: "Hit 10 personal records"
        case .records25: "Hit 25 personal records"
        case .streak3: "Track food 3 days in a row"
        case .streak7: "Track food 7 days in a row"
        case .streak14: "Track food 14 days in a row"
        case .streak30: "Track food 30 days in a row"
        case .streak100: "Track food 100 days in a row"
        case .proteinWeek: "Hit your protein 5 days in a week"
        }
    }

    /// Shown once, when it's earned.
    var congrats: String {
        switch self {
        case .firstWorkout: "Congrats on your first workout. Starting is the hardest part, and you just did it."
        case .workouts10: "Ten workouts done. This is turning into a habit."
        case .workouts25: "Twenty-five workouts. Your body knows the routine by now."
        case .workouts50: "Fifty workouts. That's real, earned consistency."
        case .workouts100: "One hundred workouts. Take a second and be proud of that."
        case .fullTrainingWeek: "Every planned workout, done. Great week."
        case .firstRecord: "Your first personal record. You're stronger than you were."
        case .records10: "Ten personal records. Keep adding to the list."
        case .records25: "Twenty-five personal records. Look how far you've come."
        case .streak3: "Three days of tracking in a row. Nice start."
        case .streak7: "Good job! A full week of tracking, every single day."
        case .streak14: "Two straight weeks of tracking. That's commitment."
        case .streak30: "Thirty days in a row. Tracking is just what you do now."
        case .streak100: "One hundred days in a row. Incredible."
        case .proteinWeek: "You hit your protein 5 days this week. Your muscles say thanks."
        }
    }

    var icon: String {
        switch self {
        case .firstWorkout, .workouts10, .workouts25, .workouts50, .workouts100: "dumbbell.fill"
        case .fullTrainingWeek: "calendar"
        case .firstRecord, .records10, .records25: "trophy.fill"
        case .streak3, .streak7, .streak14, .streak30, .streak100: "flame.fill"
        case .proteinWeek: "bolt.fill"
        }
    }

    func isEarned(_ s: WinsStats, plannedWorkouts: Int) -> Bool {
        switch self {
        case .firstWorkout: s.workouts >= 1
        case .workouts10: s.workouts >= 10
        case .workouts25: s.workouts >= 25
        case .workouts50: s.workouts >= 50
        case .workouts100: s.workouts >= 100
        case .fullTrainingWeek: plannedWorkouts > 0 && s.bestTrainingWeek >= plannedWorkouts
        case .firstRecord: s.records >= 1
        case .records10: s.records >= 10
        case .records25: s.records >= 25
        case .streak3: s.longestStreak >= 3
        case .streak7: s.longestStreak >= 7
        case .streak14: s.longestStreak >= 14
        case .streak30: s.longestStreak >= 30
        case .streak100: s.longestStreak >= 100
        case .proteinWeek: s.bestProteinWeek >= 5
        }
    }
}

// MARK: - The math

/// Reads the logs and works out streaks, records and weekly totals.
struct WinsCalculator {
    let foodLog: [String: [LoggedFood]]
    let exerciseLogs: [String: [UUID: ExerciseLog]]
    /// Exercise id (uuidString) → name.
    let exerciseNames: [String: String]
    let proteinTarget: Int
    let plannedWorkouts: Int
    let today: String
    /// Today only counts as a workout once the session is finished, so
    /// "first workout" doesn't pop up after a single set.
    let todaySessionDone: Bool

    // MARK: Days

    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        return c
    }()

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func date(_ key: String) -> Date? { formatter.date(from: key) }

    static func shift(_ key: String, by days: Int) -> String {
        guard let d = date(key), let moved = calendar.date(byAdding: .day, value: days, to: d) else { return key }
        return formatter.string(from: moved)
    }

    /// Monday of the week a day belongs to.
    static func weekStart(of key: String) -> String {
        guard let d = date(key) else { return key }
        let weekday = calendar.component(.weekday, from: d) // 1 = Sunday
        return shift(key, by: -((weekday + 5) % 7))
    }

    // MARK: Tracking

    func isTracked(_ day: String) -> Bool { !(foodLog[day] ?? []).isEmpty }

    func hitProtein(_ day: String) -> Bool {
        guard proteinTarget > 0, let foods = foodLog[day], !foods.isEmpty else { return false }
        return Int(foods.reduce(0) { $0 + $1.protein }.rounded()) >= proteinTarget
    }

    /// Days in a row ending today, or yesterday while today is still open.
    var currentStreak: Int {
        var day = isTracked(today) ? today : Self.shift(today, by: -1)
        var count = 0
        while isTracked(day) {
            count += 1
            day = Self.shift(day, by: -1)
        }
        return count
    }

    private var longestStreak: Int {
        var best = 0, run = 0
        var previous: String? = nil
        for day in foodLog.keys.filter(isTracked).sorted() {
            run = previous.map { Self.shift($0, by: 1) == day } == true ? run + 1 : 1
            best = max(best, run)
            previous = day
        }
        return best
    }

    // MARK: Training

    private func sets(on day: String) -> Int {
        (exerciseLogs[day] ?? [:]).values.reduce(0) { $0 + $1.sets.count }
    }

    /// One record per exercise per day: the day's best set, when it beats
    /// every earlier day. More weight wins; at the same weight, more reps
    /// wins. The first time an exercise is logged sets the baseline and
    /// doesn't count.
    var records: [PersonalRecord] {
        var best: [String: LoggedSet] = [:]
        var result: [PersonalRecord] = []
        for day in exerciseLogs.keys.sorted() {
            // The same lift can be logged under two ids in one day.
            var top: [String: (name: String, set: LoggedSet)] = [:]
            for (id, log) in exerciseLogs[day] ?? [:] {
                guard let set = log.sets.max(by: { Self.beats($1, $0) }) else { continue }
                let name = exerciseNames[id.uuidString] ?? id.uuidString
                let key = Self.normalized(name)
                if let current = top[key], !Self.beats(set, current.set) { continue }
                top[key] = (name, set)
            }
            for (key, entry) in top.sorted(by: { $0.key < $1.key }) {
                guard let previous = best[key] else {
                    best[key] = entry.set
                    continue
                }
                if Self.beats(entry.set, previous) {
                    best[key] = entry.set
                    result.append(PersonalRecord(day: day, exercise: entry.name,
                                                 weight: entry.set.weight, reps: entry.set.reps))
                }
            }
        }
        return result
    }

    static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// Weights within 50 g count as equal, so switching between lbs and kg
    /// never creates a record out of rounding.
    static func beats(_ a: LoggedSet, _ b: LoggedSet) -> Bool {
        if abs(a.weight - b.weight) > 0.05 { return a.weight > b.weight }
        return a.reps > b.reps
    }

    // MARK: Totals

    var stats: WinsStats {
        let workoutDays = exerciseLogs.keys.filter { sets(on: $0) > 0 && ($0 != today || todaySessionDone) }
        let trainingWeeks = Dictionary(grouping: workoutDays, by: Self.weekStart).values.map(\.count)
        let proteinWeeks = Dictionary(grouping: foodLog.keys.filter(hitProtein), by: Self.weekStart).values.map(\.count)
        return WinsStats(
            workouts: workoutDays.count,
            records: records.count,
            currentStreak: currentStreak,
            longestStreak: longestStreak,
            bestProteinWeek: proteinWeeks.max() ?? 0,
            bestTrainingWeek: trainingWeeks.max() ?? 0
        )
    }

    /// `weekStart` is a Monday key.
    func summary(weekStart: String) -> WeekSummary {
        let days = (0..<7).map { Self.shift(weekStart, by: $0) }
        let inWeek = Set(days)
        return WeekSummary(
            start: Self.date(weekStart) ?? Date(),
            workouts: days.filter { sets(on: $0) > 0 }.count,
            plannedWorkouts: plannedWorkouts,
            sets: days.reduce(0) { $0 + sets(on: $1) },
            records: records.filter { inWeek.contains($0.day) },
            proteinDays: days.filter(hitProtein).count,
            trackedDays: days.filter(isTracked).count
        )
    }
}

// MARK: - App hooks

extension AppModel {
    private var allExerciseNames: [String: String] {
        var names = wins.exerciseNames
        for program in programs + [personalProgram].compactMap({ $0 }) {
            for exercise in program.days.flatMap(\.exercises) {
                names[exercise.id.uuidString] = exercise.name
            }
        }
        return names
    }

    var winsCalculator: WinsCalculator {
        WinsCalculator(
            foodLog: foodLog, exerciseLogs: exerciseLogs, exerciseNames: allExerciseNames,
            proteinTarget: profile.targetProtein, plannedWorkouts: profile.daysPerWeek,
            today: todayKey, todaySessionDone: isTodaySessionDone
        )
    }

    /// Every exercise in today's session has at least one set.
    var isTodaySessionDone: Bool {
        guard let day = todayWorkout, !day.exercises.isEmpty else { return false }
        return day.exercises.allSatisfy { !log(forExercise: $0.id).sets.isEmpty }
    }

    var thisWeekSummary: WeekSummary {
        winsCalculator.summary(weekStart: WinsCalculator.weekStart(of: todayKey))
    }

    private var lastWeekKey: String {
        WinsCalculator.shift(WinsCalculator.weekStart(of: todayKey), by: -7)
    }

    var lastWeekSummary: WeekSummary { winsCalculator.summary(weekStart: lastWeekKey) }

    /// Last week's summary opens by itself once, the first time the app is
    /// opened in a new week, and only if there's something to celebrate.
    func takeWeeklySummaryIfDue() -> Bool {
        guard wins.lastSummaryWeek != lastWeekKey, lastWeekSummary.hasActivity else { return false }
        wins.lastSummaryWeek = lastWeekKey
        save()
        return true
    }

    /// Remember the names of the current plan's exercises, so records survive
    /// a plan rebuild.
    func rememberExerciseNames() {
        wins.exerciseNames = allExerciseNames.filter { id, _ in
            guard let uuid = UUID(uuidString: id) else { return false }
            return exerciseLogs.values.contains { $0[uuid] != nil }
        }
    }

    /// Existing members on their first launch with badges: mark what they've
    /// already earned without a pile of pop-ups.
    func seedWins() {
        rememberExerciseNames()
        let stats = winsCalculator.stats
        for badge in Badge.allCases where badge.isEarned(stats, plannedWorkouts: profile.daysPerWeek) {
            wins.earned[badge.rawValue] = todayKey
        }
    }

    /// Award anything new. Returns the badges that were just earned.
    @discardableResult
    func checkWins(celebrate: Bool = true) -> [Badge] {
        let stats = winsCalculator.stats
        let new = Badge.allCases.filter {
            wins.earned[$0.rawValue] == nil && $0.isEarned(stats, plannedWorkouts: profile.daysPerWeek)
        }
        guard !new.isEmpty else { return [] }
        for badge in new {
            wins.earned[badge.rawValue] = todayKey
            // The first PR gets its own message naming the lift.
            if celebrate, badge != .firstRecord {
                celebrations.append(Celebration(style: .full, icon: badge.icon,
                                                title: badge.title, message: badge.congrats))
            }
        }
        save()
        return new
    }

    /// Called around logging a set: PRs, finished sessions, then badges.
    func celebrateSet(before: (records: [PersonalRecord], sessionDone: Bool)) {
        let calculator = winsCalculator
        let new = calculator.records.filter { record in
            record.day == todayKey
                && !before.records.contains { $0.day == record.day && $0.exercise == record.exercise }
        }
        let badges = checkWins()
        for record in new {
            celebrations.append(Celebration(
                style: .toast, icon: "trophy.fill",
                title: badges.contains(.firstRecord) ? "Your first PR!" : "New PR!",
                message: "\(record.exercise): \(recordLabel(record))"))
        }
        if !before.sessionDone, isTodaySessionDone, !badges.contains(.firstWorkout) {
            celebrations.append(Celebration(style: .toast, icon: "checkmark.seal.fill",
                                            title: "Session done", message: "Every exercise logged. Go eat something good."))
        }
    }

    func recordLabel(_ record: PersonalRecord) -> String {
        "\(weightLabel(fromKg: record.weight)) × \(record.reps)"
    }
}

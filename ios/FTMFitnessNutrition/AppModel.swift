//
//  AppModel.swift
//  FTMFitnessNutrition
//

import SwiftUI

/// Main tab selection, hoisted here so Home cards can deep-link
/// into other tabs (e.g. "start today's workout" → Train).
enum AppTab: Hashable, CaseIterable {
    case home, train, eat, community, profile

    var label: String {
        switch self {
        case .home: "Home"
        case .train: "Train"
        case .eat: "Nutrition"
        case .community: "Community"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house.fill"
        case .train: "dumbbell.fill"
        case .eat: "fork.knife"
        case .community: "person.3.fill"
        case .profile: "person.crop.circle"
        }
    }
}

/// Top-level app state: session, profile, and logged data.
/// All local for this first version; persisted via @SceneStorage / AppStorage
/// through a simple JSON file in the documents directory.
@MainActor
@Observable
final class AppModel {

    enum SessionState: Equatable {
        case unauthenticated
        case needsIntake
        case ready
    }

    var session: SessionState = .unauthenticated
    var profile: UserProfile = UserProfile()

    /// True for the first moments of launch while a cloud session is restored.
    var isRestoringSession: Bool = true

    /// Onboarding-once guard: set when intake completes, checked at launch so
    /// returning users never see onboarding again — even if a cloud check
    /// hiccups. Mirrored in UserDefaults for extra resilience.
    var hasCompletedOnboarding: Bool = false

    /// Recently logged foods (device-local, newest first) — pinned in Add Food.
    var recentFoods: [FoodItem] = []

    /// Favorited foods (device-local) — pinned in Add Food.
    var favoriteFoods: [FoodItem] = []

    // Logged data keyed by ISO date string (yyyy-MM-dd).
    var foodLog: [String: [LoggedFood]] = [:]
    var exerciseLogs: [String: [UUID: ExerciseLog]] = [:]   // date → exerciseID → log

    // Ready-made plans with stable ids so logged sets survive relaunches.
    var programs: [WorkoutProgram] = SampleData.programs.map { $0.stabilized(namespace: $0.name) }

    /// The user's personalized program: built by AI from the plan builder
    /// (Premium), or by the on-device plan engine until they've done that.
    var personalProgram: WorkoutProgram? = nil

    /// Answers from the Premium plan builder. Phone only.
    var planIntake: PlanIntake? = nil

    /// Opens the plan builder sheet from anywhere (Train, Profile, after
    /// someone starts Premium).
    var showPlanBuilder: Bool = false

    /// Set when a training-relevant profile change happens after an AI plan
    /// was built: we never silently replace an AI plan, we offer a rebuild.
    var aiPlanNeedsRefresh: Bool = UserDefaults.standard.bool(forKey: "tf.aiPlanNeedsRefresh") {
        didSet { UserDefaults.standard.set(aiPlanNeedsRefresh, forKey: "tf.aiPlanNeedsRefresh") }
    }

    /// Starter list (household servings) merged with the bundled USDA-derived
    /// database (FoodsDatabase.json) so search covers hundreds of foods.
    var foodDatabase: [FoodItem] = SampleData.foods + AppModel.bundledFoods

    /// Foods decoded once from the bundled FoodsDatabase.json, minus the
    /// starter items already present in SampleData.foods.
    private static let bundledFoods: [FoodItem] = {
        struct Row: Decodable {
            let name: String; let serving: String
            let calories: Int; let protein: Int; let carbs: Int; let fat: Int
        }
        guard let url = Bundle.main.url(forResource: "FoodsDatabase", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rows = try? JSONDecoder().decode([Row].self, from: data) else { return [] }
        let starterNames = Set(SampleData.foods.map { $0.name.lowercased() })
        return rows
            .filter { !starterNames.contains($0.name.lowercased()) }
            .map { row -> FoodItem in
                // Rows quoted per 100 g become weighable: the serving picker
                // can then scale them by grams/ounces.
                let normalized = row.serving.lowercased().replacingOccurrences(of: " ", with: "")
                let isPer100g = normalized == "100g"
                return FoodItem(
                    name: row.name, serving: row.serving,
                    calories: row.calories, protein: row.protein,
                    carbs: row.carbs, fat: row.fat,
                    source: .local,
                    kcalPer100g: isPer100g ? Double(row.calories) : nil,
                    proteinPer100g: isPer100g ? Double(row.protein) : nil,
                    carbsPer100g: isPer100g ? Double(row.carbs) : nil,
                    fatPer100g: isPer100g ? Double(row.fat) : nil
                )
            }
    }()

    // Coach content (static sample data)
    var coachUpdates: [CoachUpdate] = SampleData.coachUpdates
    var supplements: [Supplement] = SampleData.supplements

    /// Badges and streak bookkeeping, persisted. See Wins.swift.
    var wins = WinsState()

    /// Congratulations waiting to be shown, oldest first.
    var celebrations: [Celebration] = []

    // Weekly check-ins, persisted.
    var checkIns: [WeeklyCheckIn] = []

    // Selection state for the current day on Train tab (persisted in-memory).
    var selectedProgramID: UUID? = nil

    /// Ready-made plan the user picked to follow (any tier). Stored by name
    /// because sample program ids are regenerated each launch.
    var chosenProgramName: String? = UserDefaults.standard.string(forKey: "chosenProgramName") {
        didSet { UserDefaults.standard.set(chosenProgramName, forKey: "chosenProgramName") }
    }

    var chosenProgram: WorkoutProgram? {
        guard let chosenProgramName else { return nil }
        return programs.first { $0.name == chosenProgramName }
    }

    /// The plan Today's Session follows: a picked ready-made plan first, then
    /// the custom plan (Premium only), then the first ready-made plan.
    var activeProgram: WorkoutProgram? {
        if let chosenProgram { return chosenProgram }
        if StoreService.shared.isPremium, let personalProgram { return personalProgram }
        return programs.first
    }

    func isActive(_ program: WorkoutProgram) -> Bool {
        activeProgram?.id == program.id
    }

    /// Follow this plan. Picking the custom plan clears the ready-made choice.
    func follow(_ program: WorkoutProgram) {
        chosenProgramName = (program.id == personalProgram?.id) ? nil : program.name
    }
    var selectedDayID: UUID? = nil

    // MARK: Units & reminders (device settings)

    enum WeightUnit: String, CaseIterable {
        case lbs, kg
        var label: String { rawValue }
    }

    /// Display unit for lifting weights. Sets are always stored in kg.
    var weightUnit: WeightUnit = WeightUnit(rawValue: UserDefaults.standard.string(forKey: "tf.weightUnit") ?? "")
        ?? (Locale.current.measurementSystem == .metric ? .kg : .lbs) {
        didSet { UserDefaults.standard.set(weightUnit.rawValue, forKey: "tf.weightUnit") }
    }

    func displayWeight(fromKg kg: Double) -> Double {
        weightUnit == .kg ? kg : kg * 2.20462
    }

    func kg(fromDisplay value: Double) -> Double {
        weightUnit == .kg ? value : value / 2.20462
    }

    /// "60 kg" / "135 lbs" with no trailing .0
    func weightLabel(fromKg kg: Double) -> String {
        // Sets logged with no weight are bodyweight sets (push-ups, pull-ups).
        if kg <= 0 { return "Bodyweight" }
        let v = (displayWeight(fromKg: kg) * 10).rounded() / 10
        let text = v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
        return "\(text) \(weightUnit.label)"
    }

    /// Weekly Sunday check-in reminder on/off.
    var checkInRemindersOn: Bool = UserDefaults.standard.object(forKey: "tf.checkInReminders") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(checkInRemindersOn, forKey: "tf.checkInReminders")
            if checkInRemindersOn {
                Task { await CheckInReminder.requestAndSchedule() }
            } else {
                CheckInReminder.cancel()
            }
        }
    }

    // MARK: Training weekdays & session override

    /// Weekdays (1 = Sun ... 7 = Sat, Monday-first order) the user picked.
    /// Ignored when it doesn't match daysPerWeek (falls back to defaults).
    var customTrainingWeekdays: [Int] = UserDefaults.standard.array(forKey: "tf.trainingWeekdays") as? [Int] ?? [] {
        didSet { UserDefaults.standard.set(customTrainingWeekdays, forKey: "tf.trainingWeekdays") }
    }

    var trainingWeekdays: [Int] {
        if customTrainingWeekdays.count == profile.daysPerWeek { return customTrainingWeekdays }
        return SampleData.preferredTrainingDays(weekly: profile.daysPerWeek)
    }

    /// Monday-first ordering for weekday numbers (1 = Sun ... 7 = Sat).
    nonisolated static func mondayFirst(_ days: some Sequence<Int>) -> [Int] {
        days.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }
    }

    /// Saves picked weekdays and keeps daysPerWeek (and the plan) in step.
    func setTrainingWeekdays(_ days: Set<Int>) {
        let ordered = Self.mondayFirst(days)
        customTrainingWeekdays = ordered
        if ordered.count != profile.daysPerWeek {
            updateProfile { $0.daysPerWeek = ordered.count }
        }
    }

    /// "yyyy-MM-dd|<day uuid>": a session the user chose for one specific day
    /// (train on a rest day, or swap today's session).
    private var sessionOverride: String? = UserDefaults.standard.string(forKey: "tf.sessionOverride") {
        didSet { UserDefaults.standard.set(sessionOverride, forKey: "tf.sessionOverride") }
    }

    func chooseTodaySession(_ day: WorkoutDay?) {
        sessionOverride = day.map { "\(todayKey)|\($0.id.uuidString)" }
    }

    /// True when today's session was picked by hand.
    var hasTodayOverride: Bool { overriddenTodayDay != nil }

    private var overriddenTodayDay: WorkoutDay? {
        guard let sessionOverride else { return nil }
        let parts = sessionOverride.split(separator: "|").map(String.init)
        guard parts.count == 2, parts[0] == todayKey,
              let id = UUID(uuidString: parts[1]) else { return nil }
        return activeProgram?.days.first { $0.id == id }
    }

    /// Community users this person blocked (lowercased user ids). Their posts
    /// are hidden everywhere in the feed. Device-local.
    var blockedUserIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "tf.blockedUserIDs") ?? []) {
        didSet { UserDefaults.standard.set(Array(blockedUserIDs), forKey: "tf.blockedUserIDs") }
    }

    func block(userID: String) {
        blockedUserIDs.insert(userID.lowercased())
    }

    func isBlocked(_ userID: String) -> Bool {
        blockedUserIDs.contains(userID.lowercased())
    }

    // Active main tab, so Home cards can deep-link into other tabs.
    var selectedTab: AppTab = .home

    /// One-shot dismissible soft offer shown when onboarding completes.
    /// Consumed by MainTabView; never re-shown for the same completion.
    var showPostOnboardingPaywall: Bool = false

    /// The calendar day the screens were last drawn for. The app often stays
    /// open in the background overnight; refreshDay() bumps this when it
    /// comes back on a new day so every "today" screen redraws.
    private(set) var dayStamp: String = ""

    func refreshDay() {
        let now = Self.dateKey(Date())
        if now != dayStamp { dayStamp = now }
    }

    // Today's date key
    var todayKey: String {
        _ = dayStamp
        return Self.dateKey(Date())
    }

    init() {
        dayStamp = Self.dateKey(Date())
        load()
        // The cloud session is the source of truth; handleAppLaunch() resolves it.
    }

    // MARK: - Auth (Supabase, email + password)

    /// Restore any persisted cloud session at launch, then sync state from the cloud.
    func handleAppLaunch() async {
        // Notification permission is requested from MainTabView once the user
        // is signed in; asking here froze the launch splash behind the prompt.
        defer { isRestoringSession = false }
        guard await SupabaseService.shared.restoreSession() else { return }
        if let userID = SupabaseService.shared.currentUserID {
            StoreService.shared.identify(userID: userID)
        }
        await restoreFromCloud()
    }

    func signUp(name: String, email: String, password: String) async throws {
        let result = try await SupabaseService.shared.signUp(email: email, password: password)
        if result.needsEmailConfirmation {
            throw SupabaseService.AuthError.emailConfirmationRequired
        }
        // A new account never inherits what the last person on this phone
        // logged. Without this their food, workouts and check-ins showed up
        // in the new account, and the check-ins were later uploaded to it.
        resetLocalAccountData()
        var p = UserProfile()
        p.name = name
        p.email = email
        p.applyDefaultTargets()
        profile = p
        session = .needsIntake
        if let userID = SupabaseService.shared.currentUserID {
            StoreService.shared.identify(userID: userID)
        }
        save()
    }

    func logIn(email: String, password: String) async throws {
        let result = try await SupabaseService.shared.signIn(email: email, password: password)
        await finishSignIn(email: result.email ?? email)
    }

    /// Shared tail of every sign-in (password, or a password reset code):
    /// start fresh if it's a different account, then pull the cloud profile.
    func finishSignIn(email: String) async {
        // A different account signing in on this device starts fresh locally.
        if profile.email.caseInsensitiveCompare(email) != .orderedSame {
            resetLocalAccountData()
        }
        profile.email = email
        if let userID = SupabaseService.shared.currentUserID {
            StoreService.shared.identify(userID: userID)
        }
        await restoreFromCloud()
        save()
    }

    func logOut() {
        session = .unauthenticated
        showPostOnboardingPaywall = false
        StoreService.shared.reset()
        Task { await SupabaseService.shared.signOut() }
    }

    /// Deletes the account everywhere — cloud (auth user cascades to all data
    /// tables) and local storage. Throws when the server-side delete fails so
    /// the caller can keep the account intact and surface the error.
    func deleteAccount() async throws {
        if SupabaseService.shared.currentUserID != nil {
            try await SupabaseService.shared.deleteAccount()
        }
        // The account is gone on the server; drop the saved login too.
        // Otherwise the next launch restored the dead session and dropped
        // the person into onboarding for an account that no longer exists.
        await SupabaseService.shared.signOut()
        StoreService.shared.reset()
        wipeLocalData()
    }

    private func wipeLocalData() {
        resetLocalAccountData()
        showPlanBuilder = false
        selectedTab = .home
        showPostOnboardingPaywall = false
        session = .unauthenticated
        save()
    }

    /// Clears everything that belongs to one person: their logs, plan,
    /// check-ins and photos, and their per-person settings. Used when an
    /// account is deleted and whenever a different account takes over this
    /// phone (log in or sign up).
    private func resetLocalAccountData() {
        profile = UserProfile()
        foodLog.removeAll()
        exerciseLogs.removeAll()
        wins = WinsState()
        celebrations.removeAll()
        checkIns.removeAll()
        deleteAllCheckInPhotos()
        personalProgram = nil
        chosenProgramName = nil
        customTrainingWeekdays = []
        sessionOverride = nil
        blockedUserIDs = []
        planIntake = nil
        aiPlanNeedsRefresh = false
        hasCompletedOnboarding = false
        recentFoods.removeAll()
        favoriteFoods.removeAll()
        UserDefaults.standard.removeObject(forKey: "tf.planBuilderInvited")
        UserDefaults.standard.removeObject(forKey: "tf.aiScanConsent")
    }

    /// Merge the cloud profile and check-ins into local state after sign-in
    /// or session restore. Local logs (food/workout) remain device-local in v1.
    private func restoreFromCloud() async {
        let row: SupabaseService.ProfileRow?
        switch await SupabaseService.shared.fetchProfileResult() {
        case .failed:
            // Offline or a server hiccup: go by what this phone knows. Only
            // the onboarding flag counts. A name alone isn't proof (sign-up
            // saves the name before onboarding starts), and using it let
            // people skip onboarding and the trial offer by reopening the app.
            session = hasCompletedOnboarding ? .ready : .needsIntake
            return
        case .missing:
            row = nil
        case .found(let found):
            row = found
        }

        // The cloud row only gets a name once onboarding is finished.
        let cloudName = row?.name ?? ""
        if let row, !cloudName.isEmpty {
            profile.name = cloudName
            if let email = row.email { profile.email = email }
            if let g = row.goal, let goal = FitnessGoal(rawValue: g) { profile.goal = goal }
            if let e = row.experience, let exp = ExperienceLevel(rawValue: e) { profile.experience = exp }
            if let ls = row.lifestyle, let l = Lifestyle(rawValue: ls) { profile.lifestyle = l }
            if let eq = row.equipment, let eqAccess = EquipmentAccess(rawValue: eq) { profile.equipment = eqAccess }
            if let d = row.daysPerWeek, (2...6).contains(d) { profile.daysPerWeek = d }
            if let bw = row.bodyweightKg { profile.bodyweightKg = bw }
            if let h = row.heightCm { profile.heightCm = h }
            if let a = row.age { profile.age = a }
            if let c = row.targetCalories { profile.targetCalories = c }
            if let p = row.targetProtein { profile.targetProtein = p }
            if let cb = row.targetCarbs { profile.targetCarbs = cb }
            if let f = row.targetFat { profile.targetFat = f }
            hasCompletedOnboarding = true
        } else {
            if let email = row?.email, profile.email.isEmpty { profile.email = email }
            if hasCompletedOnboarding, !profile.name.isEmpty {
                // Onboarding was finished on this phone but the profile never
                // reached the server (no signal at the time). Send it now so
                // it isn't lost on a new phone.
                await SupabaseService.shared.syncProfile(profile)
            }
        }

        if personalProgram == nil, hasCompletedOnboarding {
            regeneratePlan()
        }

        // Merge cloud check-ins into any local ones (union by week start).
        let cloudRows = await SupabaseService.shared.fetchCheckIns()
        let cloudWeeks = cloudRows.compactMap { SupabaseService.date(fromKey: $0.weekStart) }
        // Re-upload any local check-in that never reached the server (e.g. it
        // was saved offline), so nothing is lost on logout or a new phone.
        for local in checkIns where !cloudWeeks.contains(where: { $0.isSameDay(as: local.weekStart) }) {
            await SupabaseService.shared.syncCheckIn(local)
        }
        for cloudRow in cloudRows {
            guard let weekStart = SupabaseService.date(fromKey: cloudRow.weekStart),
                  let adherence = WorkoutAdherence(rawValue: cloudRow.workoutAdherence),
                  let feeling = ProgressFeeling(rawValue: cloudRow.progressFeeling),
                  !checkIns.contains(where: { $0.weekStart.isSameDay(as: weekStart) })
            else { continue }
            checkIns.append(WeeklyCheckIn(
                weekStart: weekStart,
                energy: cloudRow.energy,
                sleep: cloudRow.sleep,
                stress: cloudRow.stress,
                hunger: cloudRow.hunger,
                workoutAdherence: adherence,
                progressFeeling: feeling,
                notes: cloudRow.notes
            ))
        }
        checkIns.sort { $0.weekStart > $1.weekStart }

        // A completed cloud profile (or the local flag) means intake is done:
        // never bounce returning users back to onboarding.
        session = hasCompletedOnboarding ? .ready : .needsIntake
    }

    func completeIntake(goal: FitnessGoal, experience: ExperienceLevel, daysPerWeek: Int,
                        lifestyle: Lifestyle, equipment: EquipmentAccess,
                        bodyweightKg: Double?, heightCm: Double?, age: Int?) {
        profile.goal = goal
        profile.experience = experience
        profile.daysPerWeek = daysPerWeek
        profile.lifestyle = lifestyle
        profile.equipment = equipment
        profile.bodyweightKg = bodyweightKg
        profile.heightCm = heightCm
        profile.age = age
        profile.applyDefaultTargets()
        regeneratePlan()
        hasCompletedOnboarding = true
        session = .ready
        showPostOnboardingPaywall = true
        save()
        Task { await SupabaseService.shared.syncProfile(profile) }
    }

    func updateProfile(_ mutation: (inout UserProfile) -> Void) {
        let old = profile
        let oldGoal = profile.goal
        let oldExperience = profile.experience
        let oldDays = profile.daysPerWeek
        let oldLifestyle = profile.lifestyle
        let oldEquipment = profile.equipment
        let hadRecommendedTargets = Self.hasRecommendedTargets(old)
        mutation(&profile)
        // Goal or lifestyle changes recompute fueling targets (they feed the
        // activity math); any training-relevant change rebuilds the program.
        if oldGoal != profile.goal || oldLifestyle != profile.lifestyle {
            profile.applyDefaultTargets()
        } else if hadRecommendedTargets,
                  old.bodyweightKg != profile.bodyweightKg || old.heightCm != profile.heightCm
                    || old.age != profile.age || oldDays != profile.daysPerWeek {
            // Weight, height, age and training days feed the calorie math
            // too. Updating them used to leave the targets stale. Targets
            // someone set by hand (Premium) are left alone.
            profile.applyDefaultTargets()
        }
        if oldGoal != profile.goal || oldExperience != profile.experience
            || oldDays != profile.daysPerWeek || oldEquipment != profile.equipment {
            if personalProgram?.isAIBuilt == true {
                aiPlanNeedsRefresh = true
            } else {
                regeneratePlan()
            }
        }
        save()
        Task { await SupabaseService.shared.syncProfile(profile) }
    }

    /// True while the saved targets are the recommended ones, not hand-edited.
    private static func hasRecommendedTargets(_ p: UserProfile) -> Bool {
        let t = PlanEngine.targets(for: p)
        return p.targetCalories == t.calories && p.targetProtein == t.protein
            && p.targetCarbs == t.carbs && p.targetFat == t.fat
    }

    /// Rebuild the rule-based program from the current profile. Never runs
    /// over an AI-built plan; those rebuild through the plan builder.
    func regeneratePlan() {
        guard personalProgram?.isAIBuilt != true else { return }
        personalProgram = PlanEngine.generateProgram(for: profile).stabilized(namespace: "custom")
    }

    /// Premium: build the plan with AI from the plan builder's answers. The
    /// answers also update the profile (goal, level, job, equipment, days),
    /// so targets and the weekly schedule match the new plan.
    func buildAIPlan(intake: PlanIntake, goal: FitnessGoal, experience: ExperienceLevel,
                     lifestyle: Lifestyle, equipment: EquipmentAccess, weekdays: Set<Int>) async throws {
        var draft = profile
        draft.goal = goal
        draft.experience = experience
        draft.lifestyle = lifestyle
        draft.equipment = equipment
        draft.daysPerWeek = weekdays.count
        let orderedDays = Self.mondayFirst(weekdays)

        let program = try await AIPlanService.shared.buildPlan(
            profile: draft, intake: intake, weekdays: orderedDays)

        // Only commit once the plan is in hand, so a failed build changes nothing.
        let targetsChanged = draft.goal != profile.goal || draft.lifestyle != profile.lifestyle
            || (Self.hasRecommendedTargets(profile) && draft.daysPerWeek != profile.daysPerWeek)
        profile = draft
        if targetsChanged { profile.applyDefaultTargets() }
        customTrainingWeekdays = orderedDays
        planIntake = intake
        personalProgram = program.stabilized(namespace: "ai|\(program.name)")
        chosenProgramName = nil          // follow the new plan
        sessionOverride = nil
        aiPlanNeedsRefresh = false
        save()
        Task { await SupabaseService.shared.syncProfile(profile) }
    }

    /// Mason's read on the most recent check-in, if there is one.
    var weeklyAdjustment: PlanEngine.WeeklyAdjustment? {
        guard let latest = checkIns.first else { return nil }
        return PlanEngine.weeklyAdjustment(for: latest, goal: profile.goal)
    }

    /// Today's session from the personalized plan, spread across the user's
    /// preferred training weekdays. Nil on rest days.
    var todayWorkout: WorkoutDay? {
        _ = dayStamp
        if let picked = overriddenTodayDay { return picked }
        guard let program = activeProgram,
              !program.days.isEmpty else { return nil }
        let weekday = Calendar.current.component(.weekday, from: Date())
        let trainingDays = trainingWeekdays
        guard let idx = trainingDays.firstIndex(of: weekday) else { return nil }
        return program.days[idx % program.days.count]
    }

    // MARK: - Workout logging

    func log(forExercise id: UUID, on date: Date = Date()) -> ExerciseLog {
        let key = Self.dateKey(date)
        return exerciseLogs[key]?[id] ?? ExerciseLog(sets: [])
    }

    /// The most recent earlier day this exercise was logged, for the
    /// "Last time" hint. Looks back up to 120 days.
    func lastSession(forExercise id: UUID, before date: Date = Date()) -> (date: Date, sets: [LoggedSet])? {
        let todayKey = Self.dateKey(date)
        let keys = exerciseLogs.keys.filter { $0 < todayKey }.sorted(by: >)
        for key in keys.prefix(120) {
            if let sets = exerciseLogs[key]?[id]?.sets, !sets.isEmpty,
               let day = SupabaseService.date(fromKey: key) {
                return (day, sets)
            }
        }
        return nil
    }

    func addSet(toExercise id: UUID, weight: Double, reps: Int, on date: Date = Date()) {
        let key = Self.dateKey(date)
        let before = (records: winsCalculator.records, sessionDone: isTodaySessionDone)
        var dayLogs = exerciseLogs[key] ?? [:]
        var log = dayLogs[id] ?? ExerciseLog(sets: [])
        log.sets.append(LoggedSet(weight: weight, reps: reps))
        dayLogs[id] = log
        exerciseLogs[key] = dayLogs
        rememberExerciseNames()
        save()
        celebrateSet(before: before)
    }

    func removeSet(_ setId: UUID, fromExercise exerciseId: UUID, on date: Date = Date()) {
        let key = Self.dateKey(date)
        guard var dayLogs = exerciseLogs[key], var log = dayLogs[exerciseId] else { return }
        log.sets.removeAll { $0.id == setId }
        if log.sets.isEmpty {
            dayLogs.removeValue(forKey: exerciseId)
        } else {
            dayLogs[exerciseId] = log
        }
        exerciseLogs[key] = dayLogs
        save()
    }

    // MARK: - Food logging

    func foods(on date: Date = Date()) -> [LoggedFood] {
        foodLog[Self.dateKey(date)] ?? []
    }

    func addFood(_ food: FoodItem, servings: Double, meal: MealType,
                 portionLabel: String? = nil, on date: Date = Date()) {
        let key = Self.dateKey(date)
        var list = foodLog[key] ?? []
        list.append(LoggedFood(food: food, servings: servings, meal: meal, portionLabel: portionLabel))
        foodLog[key] = list
        recordRecent(food)
        save()
        checkWins()
    }

    /// Change the meal and/or amount of a logged item.
    func updateFood(_ id: UUID, on date: Date, servings: Double, meal: MealType,
                    portionLabel: String? = nil) {
        let key = Self.dateKey(date)
        guard var list = foodLog[key], let idx = list.firstIndex(where: { $0.id == id }) else { return }
        list[idx].servings = servings
        list[idx].meal = meal
        if let portionLabel { list[idx].portionLabel = portionLabel }
        foodLog[key] = list
        save()
        checkWins()
    }

    /// Puts a deleted item back (undo).
    func restoreFood(_ item: LoggedFood, on date: Date) {
        let key = Self.dateKey(date)
        var list = foodLog[key] ?? []
        guard !list.contains(where: { $0.id == item.id }) else { return }
        list.append(item)
        foodLog[key] = list
        save()
    }

    func removeFood(_ id: UUID, on date: Date = Date()) {
        let key = Self.dateKey(date)
        var list = foodLog[key] ?? []
        list.removeAll { $0.id == id }
        foodLog[key] = list
        save()
    }

    // MARK: - Food favorites & recents

    func isFavorite(_ food: FoodItem) -> Bool {
        favoriteFoods.contains { $0.stableKey == food.stableKey }
    }

    func toggleFavorite(_ food: FoodItem) {
        if let idx = favoriteFoods.firstIndex(where: { $0.stableKey == food.stableKey }) {
            favoriteFoods.remove(at: idx)
        } else {
            favoriteFoods.insert(food, at: 0)
            if favoriteFoods.count > 50 { favoriteFoods = Array(favoriteFoods.prefix(50)) }
        }
        save()
    }

    private func recordRecent(_ food: FoodItem) {
        recentFoods.removeAll { $0.stableKey == food.stableKey }
        recentFoods.insert(food, at: 0)
        if recentFoods.count > 12 { recentFoods = Array(recentFoods.prefix(12)) }
    }

    /// Developer tool: re-run onboarding immediately (Profile → Developer).
    func resetOnboarding() {
        hasCompletedOnboarding = false
        UserDefaults.standard.set(false, forKey: "tf.hasCompletedOnboarding")
        session = .needsIntake
        save()
    }

    // MARK: - Aggregates

    func nutritionTotals(on date: Date = Date()) -> (cal: Double, pro: Double, carb: Double, fat: Double) {
        foods(on: date).reduce(into: (0.0, 0.0, 0.0, 0.0)) { acc, f in
            acc.0 += f.calories; acc.1 += f.protein; acc.2 += f.carbs; acc.3 += f.fat
        }
    }

    // MARK: - Weekly check-ins

    var currentWeekStart: Date { SampleData.mondayOfWeek() }

    func hasCheckedInThisWeek() -> Bool {
        checkIns.contains { $0.weekStart.isSameDay(as: currentWeekStart) }
    }

    func currentWeekCheckIn() -> WeeklyCheckIn? {
        checkIns.first { $0.weekStart.isSameDay(as: currentWeekStart) }
    }

    func saveCheckIn(_ checkIn: WeeklyCheckIn) {
        if let idx = checkIns.firstIndex(where: { $0.weekStart.isSameDay(as: checkIn.weekStart) }) {
            if checkIns[idx].id != checkIn.id { removeCheckInPhotos(for: checkIns[idx]) }
            checkIns[idx] = checkIn
        } else {
            checkIns.append(checkIn)
        }
        checkIns.sort { $0.weekStart > $1.weekStart }
        writeCheckInPhotos(for: checkIn)
        save()
        Task { await SupabaseService.shared.syncCheckIn(checkIn) }
    }

    var sortedCheckIns: [WeeklyCheckIn] {
        checkIns.sorted { $0.weekStart > $1.weekStart }
    }

    /// Total volume (weight × reps) logged per week for the last `weeks` weeks,
    /// oldest first — feeds the check-in lifting trend chart.
    func weeklyLiftingVolume(weeks: Int = 8) -> [(week: Date, volume: Double)] {
        let cal = Calendar.current
        var result: [(week: Date, volume: Double)] = []
        for offset in stride(from: weeks - 1, through: 0, by: -1) {
            guard let start = cal.date(byAdding: .weekOfYear, value: -offset, to: currentWeekStart) else { continue }
            var volume: Double = 0
            for day in 0..<7 {
                guard let date = cal.date(byAdding: .day, value: day, to: start) else { continue }
                let key = Self.dateKey(date)
                if let logs = exerciseLogs[key] {
                    for log in logs.values {
                        for set in log.sets { volume += set.weight * Double(set.reps) }
                    }
                }
            }
            result.append((start, volume))
        }
        return result
    }

    // MARK: - Helpers

    /// Shared formatter: building one per call was slow for the 90-day
    /// history, and a fixed Gregorian/POSIX setup keeps keys stable for
    /// people whose phone uses another calendar.
    private static let dateKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func dateKey(_ date: Date) -> String {
        dateKeyFormatter.string(from: date)
    }

    // MARK: - Persistence (simple JSON file in Documents)

    private let storeURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("transfit_state.json")
    }()

    struct Persisted: Codable {
        var profile: UserProfile
        var foodLog: [String: [LoggedFood]]
        var exerciseLogs: [String: [UUID: ExerciseLog]]
        var checkIns: [WeeklyCheckIn]
        var personalProgram: WorkoutProgram?
        var hasCompletedOnboarding: Bool
        var recentFoods: [FoodItem]
        var favoriteFoods: [FoodItem]
        var planIntake: PlanIntake? = nil
        var wins: WinsState? = nil

        init(profile: UserProfile, foodLog: [String: [LoggedFood]],
             exerciseLogs: [String: [UUID: ExerciseLog]], checkIns: [WeeklyCheckIn],
             personalProgram: WorkoutProgram?, hasCompletedOnboarding: Bool,
             recentFoods: [FoodItem], favoriteFoods: [FoodItem]) {
            self.profile = profile; self.foodLog = foodLog; self.exerciseLogs = exerciseLogs
            self.checkIns = checkIns; self.personalProgram = personalProgram
            self.hasCompletedOnboarding = hasCompletedOnboarding
            self.recentFoods = recentFoods; self.favoriteFoods = favoriteFoods
        }

        /// Tolerant decoding: state files saved before the onboarding-once
        /// round lack the new keys — fall back to defaults instead of failing.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            profile = try c.decode(UserProfile.self, forKey: .profile)
            foodLog = try c.decodeIfPresent([String: [LoggedFood]].self, forKey: .foodLog) ?? [:]
            exerciseLogs = try c.decodeIfPresent([String: [UUID: ExerciseLog]].self, forKey: .exerciseLogs) ?? [:]
            checkIns = try c.decodeIfPresent([WeeklyCheckIn].self, forKey: .checkIns) ?? []
            personalProgram = try c.decodeIfPresent(WorkoutProgram?.self, forKey: .personalProgram) ?? nil
            hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
            recentFoods = try c.decodeIfPresent([FoodItem].self, forKey: .recentFoods) ?? []
            favoriteFoods = try c.decodeIfPresent([FoodItem].self, forKey: .favoriteFoods) ?? []
            planIntake = try? c.decodeIfPresent(PlanIntake.self, forKey: .planIntake)
            wins = try? c.decodeIfPresent(WinsState.self, forKey: .wins)
        }
    }

    // MARK: - Check-in photos (files next to the state file)
    //
    // Photos used to live inside the state JSON, which is rewritten on every
    // logged set and food. A few months of weekly photos made each save
    // re-encode many megabytes on the main thread. They now sit in their own
    // files and are only written when a check-in is saved.

    private var checkInPhotoDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("checkin_photos", isDirectory: true)
    }

    private func checkInPhotoURL(_ id: UUID, _ slot: String) -> URL {
        checkInPhotoDirectory.appendingPathComponent("\(id.uuidString)-\(slot).jpg")
    }

    private func writeCheckInPhotos(for checkIn: WeeklyCheckIn) {
        let fm = FileManager.default
        try? fm.createDirectory(at: checkInPhotoDirectory, withIntermediateDirectories: true)
        let photos: [(String, Data?)] = [
            ("front", checkIn.frontPhoto), ("side", checkIn.sidePhoto),
            ("back", checkIn.backPhoto), ("pose", checkIn.posePhoto),
        ]
        for (slot, data) in photos {
            let url = checkInPhotoURL(checkIn.id, slot)
            if let data {
                try? data.write(to: url, options: .atomic)
            } else {
                try? fm.removeItem(at: url)
            }
        }
    }

    private func removeCheckInPhotos(for checkIn: WeeklyCheckIn) {
        for slot in ["front", "side", "back", "pose"] {
            try? FileManager.default.removeItem(at: checkInPhotoURL(checkIn.id, slot))
        }
    }

    private func deleteAllCheckInPhotos() {
        try? FileManager.default.removeItem(at: checkInPhotoDirectory)
    }

    private func loadingCheckInPhotos(_ checkIn: WeeklyCheckIn) -> WeeklyCheckIn {
        var c = checkIn
        c.frontPhoto = try? Data(contentsOf: checkInPhotoURL(c.id, "front"))
        c.sidePhoto = try? Data(contentsOf: checkInPhotoURL(c.id, "side"))
        c.backPhoto = try? Data(contentsOf: checkInPhotoURL(c.id, "back"))
        c.posePhoto = try? Data(contentsOf: checkInPhotoURL(c.id, "pose"))
        return c
    }

    private static func strippingPhotos(_ checkIn: WeeklyCheckIn) -> WeeklyCheckIn {
        var c = checkIn
        c.frontPhoto = nil
        c.sidePhoto = nil
        c.backPhoto = nil
        c.posePhoto = nil
        return c
    }

    func save() {
        var p = Persisted(profile: profile, foodLog: foodLog, exerciseLogs: exerciseLogs,
                          checkIns: checkIns.map { Self.strippingPhotos($0) }, personalProgram: personalProgram,
                          hasCompletedOnboarding: hasCompletedOnboarding,
                          recentFoods: recentFoods, favoriteFoods: favoriteFoods)
        p.planIntake = planIntake
        p.wins = wins
        if let data = try? JSONEncoder().encode(p) {
            try? data.write(to: storeURL, options: .atomic)
        }
        UserDefaults.standard.set(hasCompletedOnboarding, forKey: "tf.hasCompletedOnboarding")
    }

    func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let p = try? JSONDecoder().decode(Persisted.self, from: data) else {
            // File missing or unreadable — UserDefaults still guards onboarding.
            hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "tf.hasCompletedOnboarding")
            return
        }
        self.profile = p.profile
        self.foodLog = p.foodLog
        self.exerciseLogs = p.exerciseLogs
        // Older builds kept photos inside the state file: move those out
        // once. Everything else reads its photos back from disk.
        var movedPhotos = false
        self.checkIns = p.checkIns.map { saved -> WeeklyCheckIn in
            let hasInlinePhotos = saved.frontPhoto != nil || saved.sidePhoto != nil
                || saved.backPhoto != nil || saved.posePhoto != nil
            if hasInlinePhotos {
                writeCheckInPhotos(for: saved)
                movedPhotos = true
                return saved
            }
            return loadingCheckInPhotos(saved)
        }
        // Rule-based plans re-stabilize under "custom"; AI plans were already
        // stabilized when built and keep their ids as saved.
        if let saved = p.personalProgram {
            self.personalProgram = saved.isAIBuilt ? saved : saved.stabilized(namespace: "custom")
        }
        self.planIntake = p.planIntake
        self.hasCompletedOnboarding = p.hasCompletedOnboarding
            || UserDefaults.standard.bool(forKey: "tf.hasCompletedOnboarding")
        self.recentFoods = p.recentFoods
        self.favoriteFoods = p.favoriteFoods
        if let saved = p.wins {
            self.wins = saved
        } else {
            seedWins()
        }
        if movedPhotos { save() }
    }
}

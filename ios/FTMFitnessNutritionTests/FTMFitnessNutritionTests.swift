//
//  FTMFitnessNutritionTests.swift
//  FTMFitnessNutritionTests
//

import Foundation
import Testing
@testable import FTMFitnessNutrition

@MainActor
struct PortionTests {
    private func food(_ name: String, _ serving: String, kcal: Int = 100, source: FoodSource = .local) -> FoodItem {
        FoodItem(name: name, serving: serving, calories: kcal, protein: 10, carbs: 10, fat: 1, source: source)
    }

    @Test func yogurtOpensInGramsAndLogs100g() {
        let yogurt = food("Greek Yogurt (plain)", "1 cup (245g)", kcal: 130)
        let g = yogurt.portionOptions[0]
        #expect(g.singular == "g")
        #expect(g.listedQuantity == 245)
        #expect(abs(yogurt.nutrition(servings: 100 * g.servings).cal - 130 * 100 / 245) < 0.001)
        #expect(g.label(quantity: 100) == "100 g")
        #expect(yogurt.portionOptions.map(\.singular) == ["g", "oz", "cup"])
    }

    @Test func itemsOpenAsWholeItems() {
        let banana = food("Banana", "1 medium").portionOptions[0]
        #expect(banana.label(quantity: 1) == "1 banana")
        #expect(banana.label(quantity: 2) == "2 bananas")
        let egg = food("Eggs (whole)", "2 large", kcal: 156)
        #expect(egg.portionOptions[0].singular == "egg")
        #expect(egg.portionOptions[0].listedQuantity == 2)
        #expect(abs(egg.nutrition(servings: 3 * egg.portionOptions[0].servings).cal - 234) < 0.001)
        #expect(food("Avocado", "1/2 medium").portionOptions[0].servings == 2)
        #expect(food("Tomato", "1 medium").portionOptions[0].plural == "tomatoes")
    }

    @Test func otherServings() {
        #expect(food("Salmon (baked)", "150g").portionOptions[0].listedQuantity == 150)
        #expect(food("Pepsi", "12 oz can").portionOptions.map(\.singular) == ["can", "ml"])
        #expect(food("Beer", "16 oz").portionOptions.map(\.singular) == ["fl oz", "ml"])
        #expect(food("Milk", "1 cup (240ml)").portionOptions.map(\.singular) == ["cup", "ml"])
        #expect(food("Almonds", "1 oz (28g)").portionOptions.map(\.singular) == ["g", "oz"])
        #expect(food("My steak", "4 oz", source: .custom).portionOptions.count == 1)
        #expect(food("Plate", "1 portion (est.)", source: .aiScan).portionOptions.map(\.singular) == ["portion"])
    }

    @Test func everyBuiltInFoodHasUsableUnits() {
        for food in AppModel().foodDatabase {
            let options = food.portionOptions
            #expect(!options.isEmpty)
            #expect(Set(options.map(\.id)).count == options.count, "\(food.name)")
            for option in options {
                #expect(option.servings.isFinite && option.servings > 0, "\(food.name)")
                #expect(abs(option.servings * option.listedQuantity - 1) < 0.001, "\(food.name) \(option.singular)")
            }
        }
    }

    @Test func packagedFoodKeepsPreciseMacros() {
        let gum = FoodItem(name: "Tiny", serving: "1 serving (5 g)", calories: 20, protein: 0, carbs: 5, fat: 0,
                           source: .openFoodFacts, kcalPer100g: 400, proteinPer100g: 8, servingGrams: 5)
        let g = gum.portionOptions[0]
        #expect(abs(gum.nutrition(servings: 100 * g.servings).pro - 8) < 0.001)
        #expect(abs(gum.nutrition(servings: 100 * g.servings).cal - 400) < 0.001)
    }

    @Test func editingReopensInTheSameUnit() {
        let yogurt = food("Greek Yogurt (plain)", "1 cup (245g)")
        let logged = LoggedFood(food: yogurt, servings: 100.0 / 245, meal: .lunch, portionLabel: "100 g")
        #expect(yogurt.portion(for: logged).option.singular == "g")
        #expect(abs(yogurt.portion(for: logged).quantity - 100) < 0.001)
        let old = LoggedFood(food: yogurt, servings: 2, meal: .lunch)
        #expect(yogurt.portion(for: old).option.singular == "cup")
        #expect(yogurt.portion(for: old).quantity == 2)
    }

    @Test func numbers() {
        #expect(PortionMath.parse("1,5") == 1.5)
        #expect(PortionMath.parse("") == nil)
        #expect(PortionMath.format(0.5) == "0.5")
        #expect(PortionMath.format(100) == "100")
        #expect(PortionMath.format(0.41) == "0.41")
    }
}

@MainActor
struct WinsTests {
    private let bench1 = UUID(), bench4 = UUID()

    private func calc(food: [String: Int] = [:], sets: [String: [UUID: [(Double, Int)]]] = [:],
                      today: String = "2026-12-29", done: Bool = false) -> WinsCalculator {
        let foodLog = food.mapValues { protein in
            [LoggedFood(food: FoodItem(name: "x", serving: "1 serving", calories: 1, protein: protein, carbs: 0, fat: 0),
                        servings: 1, meal: .lunch)]
        }
        let logs = sets.mapValues { $0.mapValues { ExerciseLog(sets: $0.map { LoggedSet(weight: $0.0, reps: $0.1) }) } }
        return WinsCalculator(foodLog: foodLog, exerciseLogs: logs,
                              exerciseNames: [bench1.uuidString: "Bench Press", bench4.uuidString: "Bench press"],
                              proteinTarget: 150, plannedWorkouts: 2, today: today, todaySessionDone: done)
    }

    @Test func streakSurvivesUntilTodayIsLogged() {
        let c = calc(food: ["2026-12-26": 1, "2026-12-27": 1, "2026-12-28": 1])
        #expect(c.currentStreak == 3)
        #expect(calc(food: ["2026-12-26": 1, "2026-12-27": 1]).currentStreak == 0)
        #expect(calc(food: ["2026-12-31": 1, "2027-01-01": 1], today: "2027-01-01").currentStreak == 2)
    }

    @Test func recordsNeedABaselineAndMatchByName() {
        let c = calc(sets: [
            "2026-12-21": [bench1: [(60, 8)]],
            "2026-12-23": [bench4: [(60, 8)]],          // same as before: no PR
            "2026-12-25": [bench4: [(60, 9), (62.5, 5)]], // heavier: one PR
            "2026-12-28": [bench1: [(62.52, 6)]],         // same weight, more reps
        ])
        #expect(c.records.map(\.day) == ["2026-12-25", "2026-12-28"])
    }

    @Test func todayCountsOnlyWhenSessionIsDone() {
        let sets = ["2026-12-29": [bench1: [(60.0, 8)]]]
        #expect(calc(sets: sets).stats.workouts == 0)
        #expect(calc(sets: sets, done: true).stats.workouts == 1)
    }

    @Test func weekSummary() {
        var food: [String: Int] = [:]
        for d in 21...27 { food["2026-12-\(d)"] = d <= 25 ? 160 : 100 }
        food["2026-12-28"] = 160
        let c = calc(food: food, sets: ["2026-12-21": [bench1: [(60, 8)]], "2026-12-27": [bench1: [(65, 8)]]])
        #expect(WinsCalculator.weekStart(of: "2026-12-27") == "2026-12-21")
        #expect(WinsCalculator.weekStart(of: "2026-12-28") == "2026-12-28")
        let w = c.summary(weekStart: "2026-12-21")
        #expect(w.trackedDays == 7 && w.proteinDays == 5 && w.workouts == 2 && w.records.count == 1)
        #expect(w.headline == "A perfect week")
        #expect(Badge.proteinWeek.isEarned(c.stats, plannedWorkouts: 2))
        #expect(Badge.streak7.isEarned(c.stats, plannedWorkouts: 2))
        #expect(Badge.fullTrainingWeek.isEarned(c.stats, plannedWorkouts: 2))
        #expect(!Badge.streak14.isEarned(c.stats, plannedWorkouts: 2))
    }

    @Test func oldSaveFilesStillOpen() throws {
        let json = #"{"profile":{},"foodLog":{},"exerciseLogs":{}}"#
        let state = try JSONDecoder().decode(AppModel.Persisted.self, from: Data(json.utf8))
        #expect(state.wins == nil)
    }
}

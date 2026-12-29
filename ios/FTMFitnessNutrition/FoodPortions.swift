//
//  FoodPortions.swift
//  FTMFitnessNutrition
//
//  Turns a food's listed serving ("1 cup (245g)", "2 large", "1 medium")
//  into the units someone can log it in: grams for anything with a known
//  weight, whole items for things nobody weighs (a banana, an egg), and the
//  household measure (cup, tbsp).
//

import SwiftUI

/// One unit in the amount picker. `servings` is how much of the food's listed
/// serving one of this unit is, so quantity × servings is what gets logged.
struct PortionOption: Hashable, Identifiable {
    enum Kind { case grams, milliliters, ounces, natural }

    let kind: Kind
    let singular: String
    let plural: String
    let servings: Double
    /// The amount that equals the listed serving (245 g, 1 cup, 2 eggs).
    let listedQuantity: Double

    var id: String { singular }

    /// How far − and + move the amount.
    var step: Double {
        switch kind {
        case .grams, .milliliters: 10
        case .ounces, .natural: 0.5
        }
    }

    /// "100 g", "1.5 cups", "1 banana". Goes on the logged item.
    func label(quantity: Double) -> String {
        "\(PortionMath.format(quantity)) \(quantity > 1 ? plural : singular)"
    }
}

enum PortionMath {
    /// Up to two decimals, no trailing zeros: 100, 1.5, 0.41.
    static func format(_ value: Double) -> String {
        let r = (value * 100).rounded() / 100
        if r == r.rounded() { return String(Int(r)) }
        let text = String(format: "%.2f", r)
        return text.hasSuffix("0") ? String(text.dropLast()) : text
    }

    /// Accepts "1,5" as well as "1.5". Nil when it isn't a usable amount.
    static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let v = Double(cleaned), v.isFinite, v >= 0, v <= 100_000 else { return nil }
        return v
    }

    /// The same amount of food in another unit, rounded to something readable.
    static func convert(_ quantity: Double, from: PortionOption, to: PortionOption) -> Double {
        let raw = quantity * from.servings / to.servings
        switch to.kind {
        case .grams, .milliliters: return raw >= 1 ? raw.rounded() : raw
        case .ounces, .natural: return (raw * 100).rounded() / 100
        }
    }
}

extension FoodItem {
    /// Every unit this food can be logged in, best default first.
    var portionOptions: [PortionOption] {
        let natural = naturalOption
        var metric: [PortionOption] = []
        if let grams = listedGrams {
            metric.append(PortionOption(kind: .grams, singular: "g", plural: "g",
                                        servings: 1 / grams, listedQuantity: grams))
            metric.append(PortionOption(kind: .ounces, singular: "oz", plural: "oz",
                                        servings: 28.35 / grams, listedQuantity: grams / 28.35))
        } else if let ml = listedMilliliters {
            metric.append(PortionOption(kind: .milliliters, singular: "ml", plural: "ml",
                                        servings: 1 / ml, listedQuantity: ml))
        }
        guard let natural else {
            return metric.isEmpty
                ? [PortionOption(kind: .natural, singular: serving, plural: "× \(serving)", servings: 1, listedQuantity: 1)]
                : metric
        }
        // Whole items and drinks open on the item or cup. Everything else
        // that has a weight opens on grams.
        let naturalFirst = natural.isItem || listedGrams == nil
        return naturalFirst ? [natural.option] + metric : metric + [natural.option]
    }

    /// The unit an already-logged item was entered in, with its quantity.
    func portion(for logged: LoggedFood) -> (option: PortionOption, quantity: Double) {
        let options = portionOptions
        let unit = logged.portionLabel?.split(separator: " ", maxSplits: 1).last.map(String.init)
        // No label means it was logged as listed servings ("1 × 1 cup").
        let match = options.first { $0.singular == unit || $0.plural == unit }
            ?? options.first { $0.kind == .natural }
            ?? options[0]
        return (match, logged.servings / match.servings)
    }

    // MARK: Reading the listed serving

    /// Weight of the listed serving, from the source, the serving text
    /// ("1 cup (245g)"), or the table below.
    var listedGrams: Double? {
        if let servingGrams, servingGrams > 0 { return servingGrams }
        if let m = serving.lowercased().firstMatch(of: #/(\d+(?:\.\d+)?)\s*g(?:rams?)?\s*\)?$/#),
           let g = Double(m.1), g > 0 { return g }
        if isPer100g { return 100 }
        guard source == .local else { return nil }
        return Self.typicalGrams[name]
    }

    private var listedMilliliters: Double? {
        let text = serving.lowercased()
        if let m = text.firstMatch(of: #/(\d+(?:\.\d+)?)\s*ml\s*\)?$/#), let ml = Double(m.1), ml > 0 { return ml }
        // The built-in list only uses bare ounces for drinks ("12 oz can").
        if source == .local, let m = text.wholeMatch(of: #/(\d+(?:\.\d+)?) oz(?: can)?/#), let oz = Double(m.1) {
            return (oz * 29.57).rounded()
        }
        return nil
    }

    private var naturalOption: (option: PortionOption, isItem: Bool)? {
        // Drop the weight in brackets, then read "count unit".
        let text = serving.replacing(#/\s*\(.*\)/#, with: "").trimmingCharacters(in: .whitespaces)
        if source == .local, listedGrams == nil, let m = text.wholeMatch(of: #/(\d+(?:\.\d+)?) oz( can)?/#), let oz = Double(m.1) {
            return m.2 != nil
                ? (make("can", "cans", count: 1), false)
                : (make("fl oz", "fl oz", count: oz), false)
        }
        guard let m = text.wholeMatch(of: #/(\d+\/\d+|\d+(?:\.\d+)?)\s+([A-Za-z].*)/#),
              let count = Self.number(String(m.1)), count > 0 else { return nil }
        let unit = String(m.2)
        let lower = unit.lowercased()

        // Weights and volumes already covered by g, oz and ml.
        if ["g", "gram", "grams", "oz", "ml"].contains(lower) { return nil }
        for (measure, plural) in [("cup", "cups"), ("tbsp", "tbsp"), ("tsp", "tsp"), ("bowl", "bowls"),
                                  ("plate", "plates"), ("serving", "servings"), ("portion", "portions"), ("entry", "entries")]
        where lower == measure || lower.hasPrefix(measure + " ") || lower == plural {
            return (make(measure, plural, count: count), false)
        }
        // "1 medium", "2 large", "1/2 fruit": name the food itself.
        if ["medium", "large", "small", "fruit"].contains(lower) {
            let food = Self.itemName(name)
            return (make(food, Self.plural(food), count: count), true)
        }
        let item = Self.singular(lower)
        return (make(item, Self.plural(item), count: count), true)
    }

    private func make(_ singular: String, _ plural: String, count: Double) -> PortionOption {
        PortionOption(kind: .natural, singular: singular, plural: plural, servings: 1 / count, listedQuantity: count)
    }

    private static func number(_ text: String) -> Double? {
        let parts = text.split(separator: "/").compactMap { Double($0) }
        if parts.count == 2 { return parts[1] > 0 ? parts[0] / parts[1] : nil }
        return parts.first
    }

    /// "Eggs (whole)" → "egg", "Sweet Potato (baked)" → "sweet potato".
    private static func itemName(_ name: String) -> String {
        let base = name.replacing(#/\s*\(.*\)/#, with: "").lowercased()
        return base.contains("egg") ? "egg" : singular(base)
    }

    private static func singular(_ word: String) -> String {
        if word.hasSuffix("ches") || word.hasSuffix("shes") { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss") { return String(word.dropLast()) }
        return word
    }

    private static func plural(_ word: String) -> String {
        if word.hasSuffix("ch") || word.hasSuffix("sh") || word.hasSuffix("s") { return word + "es" }
        if word.hasSuffix("tomato") || word.hasSuffix("potato") { return word + "es" }
        if word.hasSuffix("patty") { return String(word.dropLast()) + "ies" }
        return word + "s"
    }

    /// Typical weight in grams of the listed serving, for built-in foods whose
    /// serving is only a measure or an item. Mixed dishes (burgers, soups) are
    /// left out on purpose: their weight varies too much to be useful.
    private static let typicalGrams: [String: Double] = [
        // Fruit
        "Apple": 182, "Banana": 118, "Orange": 131, "Peach": 150, "Pear": 178, "Plum": 66,
        "Kiwi": 69, "Apricots": 105, "Grapefruit": 123, "Pomegranate": 87, "Dates": 72,
        "Applesauce (unsweetened)": 244, "Avocado": 100,
        // Vegetables
        "Spinach (raw)": 60, "Romaine Lettuce": 94, "Iceberg Lettuce": 86, "Arugula": 40,
        "Mixed Greens": 60, "Cucumber": 104, "Tomato": 123, "Carrot": 122, "Celery": 101,
        "Bell Pepper": 119, "Onion": 80, "Red Onion": 58, "Garlic": 6, "Red Cabbage (raw)": 89,
        "Radishes": 116, "Artichoke (cooked)": 120, "Kimchi": 75, "Sauerkraut": 71, "Jalapeño": 14,
        // Eggs and dairy
        "Eggs (whole)": 100, "Hard-Boiled Eggs": 100, "Fried Egg": 46, "Egg Whites": 122,
        "Cream Cheese": 29, "Parmesan (grated)": 10, "Butter": 14, "Ghee": 14.5, "Heavy Cream": 15,
        "Half and Half": 30, "Sour Cream": 30,
        // Bread and grains
        "White Bread": 28, "Whole-Wheat Bread": 32, "Whole-grain Bread": 32, "Sourdough Bread": 35,
        "Rye Bread": 32, "Bagel (plain)": 105, "English Muffin": 57, "Corn Tortilla": 48,
        "Pita Bread": 60, "Naan": 90, "Croissant": 57, "Dinner Roll": 28, "Biscuit": 51,
        "Corn Flakes": 28, "Cheerios": 28, "Bran Flakes": 30, "Rice Cakes": 18,
        "Saltine Crackers": 15, "Popcorn (air-popped)": 24, "Pancakes": 76,
        // Spreads, seeds, oils
        "Peanut Butter": 32, "Almond Butter": 32, "Cashew Butter": 32, "Nutella": 37, "Hummus": 30,
        "Tahini": 15, "Chia Seeds": 12, "Flax Seeds": 10, "Hemp Seeds": 10,
        "Olive Oil": 13.5, "Coconut Oil": 13.6, "Canola Oil": 14, "Vegetable Oil": 14, "Avocado Oil": 14,
        // Sauces and sweeteners
        "Mayonnaise": 14, "Light Mayonnaise": 15, "Ranch Dressing": 30, "Italian Dressing": 30,
        "Caesar Dressing": 30, "Ketchup": 17, "Mustard (yellow)": 15, "Honey Mustard": 15,
        "BBQ Sauce": 34, "Hot Sauce": 5, "Sriracha": 6.5, "Soy Sauce": 16, "Teriyaki Sauce": 18,
        "Salsa": 32, "Guacamole": 30, "Maple Syrup": 20, "Honey": 21, "Strawberry Jam": 20,
        "Sugar (white)": 4.2, "Brown Sugar": 4.6,
        // Other
        "Cheese Pizza (slice)": 107, "Pepperoni Pizza (slice)": 111, "Bacon": 16, "Vanilla Pudding": 113,
    ]
}

// MARK: - Amount picker

/// Unit chips plus a typed amount, shared by "Log serving" and "Edit entry".
struct PortionAmountPicker: View {
    let options: [PortionOption]
    @Binding var selection: PortionOption
    @Binding var quantity: Double

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Amount")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(TF.text)
            FlowLayout(spacing: 8) {
                ForEach(options) { option in
                    unitChip(option)
                }
            }
            HStack(spacing: 16) {
                stepButton("minus", label: "Less") { bump(-1) }
                TextField(PortionMath.format(quantity), text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(TF.blue)
                    .focused($focused)
                    .frame(width: 110)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: TF.cornerS).fill(TF.input))
                    .accessibilityLabel("Amount in \(selection.plural)")
                stepButton("plus", label: "More") { bump(1) }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { text = PortionMath.format(quantity) }
        // Tapping the number clears it, so "100" is just three taps. Leaving
        // it empty puts the old amount back.
        .onChange(of: focused) { _, isFocused in
            text = isFocused ? "" : PortionMath.format(quantity)
        }
        .onChange(of: text) { _, newValue in
            guard focused, let value = PortionMath.parse(newValue) else { return }
            quantity = value
        }
    }

    private func unitChip(_ option: PortionOption) -> some View {
        let isOn = option.id == selection.id
        return Button {
            guard !isOn else { return }
            setQuantity(PortionMath.convert(quantity, from: selection, to: option))
            selection = option
        } label: {
            Text(option.singular)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? TF.onAccent : TF.text)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 18).fill(isOn ? TF.blue : TF.input))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    private func stepButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "\(icon).circle.fill")
                .font(.title)
                .foregroundStyle(TF.blue)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func bump(_ direction: Double) {
        let next = quantity + direction * selection.step
        // Never step down to zero: 5 g stays 5 g.
        setQuantity(next > 0 ? next : quantity)
    }

    private func setQuantity(_ value: Double) {
        focused = false
        quantity = value
        text = PortionMath.format(value)
    }
}

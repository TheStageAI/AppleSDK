// The recipe app's own state for cooking mode: the open recipe, the
// current step, timers and amounts. Ordinary app code; the tools in
// main.swift call it. Every answer is a short JSON for the model.
import Foundation

struct Ingredient {
    let name: String
    let amount: Double
    let unit: String
}

struct Recipe {
    let title: String
    let serves: Int
    let ingredients: [Ingredient]
    let steps: [String]
}

let lemon_spaghetti = Recipe(
    title: "Lemon butter spaghetti",
    serves: 4,
    ingredients: [
        Ingredient(name: "spaghetti", amount: 400, unit: "g"),
        Ingredient(name: "butter", amount: 60, unit: "g"),
        Ingredient(name: "lemon", amount: 1, unit: ""),
        Ingredient(name: "parmesan", amount: 50, unit: "g"),
    ],
    steps: [
        "Bring a large pot of salted water to a boil.",
        "Cook the spaghetti for 8 minutes.",
        "Melt the butter in a pan and add the lemon zest.",
        "Toss the pasta with the butter, lemon juice and parmesan.",
    ]
)

actor Cooking {
    let recipe: Recipe
    private var step = 0

    init(recipe: Recipe) {
        self.recipe = recipe
    }

    // go_to_step: next, previous or repeat
    func go(_ which: String) -> String {
        if which == "next" {
            step = min(step + 1, recipe.steps.count - 1)
        } else if which == "previous" {
            step = max(step - 1, 0)
        }
        print("  [screen] step \(step + 1): \(recipe.steps[step])")
        return json([
            "step": step + 1,
            "of": recipe.steps.count,
            "text": recipe.steps[step],
        ])
    }

    // set_timer: in an app, schedule a local notification instead
    func start_timer(minutes: Int) -> String {
        guard minutes > 0 else {
            return json(["error": "minutes must be more than 0"])
        }
        print("  [screen] timer \(minutes) min")
        Task {
            try await Task.sleep(for: .seconds(minutes * 60))
            print("\n  [timer] \(minutes) min done")
        }
        return json(["timer": "started", "minutes": minutes])
    }

    // ingredient_amount: computed here, never by the model
    func amount(of name: String, servings: Int) -> String {
        let key = name.lowercased()
        guard let item = recipe.ingredients.first(where: {
            key.contains($0.name)
        }) else {
            return json(["error": "\(name) is not in this recipe"])
        }
        let scaled = item.amount * Double(servings) / Double(recipe.serves)
        return json([
            "ingredient": item.name,
            "amount": (scaled * 10).rounded() / 10,
            "unit": item.unit,
            "servings": servings,
        ])
    }
}

func json(_ value: [String: Any]) -> String {
    let data = try? JSONSerialization.data(
        withJSONObject: value,
        options: [.sortedKeys]
    )
    return String(decoding: data ?? Data("{}".utf8), as: UTF8.self)
}

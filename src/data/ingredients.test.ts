import { describe, expect, it, vi } from "vitest";

vi.mock("@/integrations/supabase/client", () => ({ supabase: {} }));

import type { Food } from "./food";
import {
  ingredientsCost,
  readRecipe,
  shoppingList,
  shoppingText,
  writeRecipe,
} from "./ingredients";
import { parseFoodMarkdown, type MealPlanItem } from "./mealPlan";

const recipe = "Ingredients:\n- Oats | 50 g | 8\n- Milk | 200 ml\n\n1. Warm the milk.\n- stir";

describe("a recipe's ingredients", () => {
  it("are read from the top of the text and written back the same", () => {
    const read = readRecipe(recipe);
    expect(read.ingredients).toEqual([
      { name: "Oats", amount: "50 g", cost: 8 },
      { name: "Milk", amount: "200 ml", cost: null },
    ]);
    expect(read.method).toBe("1. Warm the milk.\n- stir");
    expect(writeRecipe(read.ingredients, read.method)).toBe(recipe);
  });

  it("leaves a recipe without them alone", () => {
    const old = "- chop the onions\n- fry them";
    expect(readRecipe(old)).toEqual({ ingredients: [], method: old });
    expect(writeRecipe([], old)).toBe(old);
    expect(readRecipe(null)).toEqual({ ingredients: [], method: "" });
  });

  it("understands Arabic and keeps a cost with no amount", () => {
    expect(readRecipe("المكونات:\n- رز | ٢٠٠ جم | ١٢ جنيه\n- ملح").ingredients).toEqual([
      { name: "رز", amount: "٢٠٠ جم", cost: 12 },
      { name: "ملح", amount: "", cost: null },
    ]);
    expect(writeRecipe([{ name: "a|b", amount: "", cost: 0 }], "")).toBe(
      "Ingredients:\n- a b |  | 0",
    );
    expect(readRecipe("Ingredients:\n- a b |  | 0").ingredients[0]?.cost).toBe(0);
  });

  it("add up only when every one has a cost", () => {
    const { ingredients } = readRecipe(recipe);
    expect(ingredientsCost(ingredients)).toBeNull();
    expect(ingredientsCost([ingredients[0]!, { ...ingredients[1]!, cost: 6.5 }])).toBe(14.5);
    expect(ingredientsCost([])).toBeNull();
  });
});

describe("importing them from a file", () => {
  it("keeps them with the recipe and works the cost out", () => {
    const { foods } = parseFoodMarkdown(
      "# Foods\n## Oat bowl\nCalories: 350\nIngredients:\n- Oats | 50 g | 8\n- Milk | 200 ml | 6\nRecipe:\n1. Warm the milk.\n## Rice\nCost: 5\nالمكونات:\n- رز | 100 جم | 4\nالطريقة:\nيتسلق",
    );
    expect(foods[0]).toMatchObject({
      calories: 350,
      cost: 14,
      recipe: "Ingredients:\n- Oats | 50 g | 8\n- Milk | 200 ml | 6\n\n1. Warm the milk.",
    });
    // A cost written on the food wins over the sum.
    expect(foods[1]).toMatchObject({ cost: 5 });
    expect(readRecipe(foods[1]!.recipe).method).toBe("يتسلق");
  });
});

describe("the shopping list", () => {
  const food = (id: string, text: string | null) =>
    ({ id, name: id, calories: 0, recipe: text }) as unknown as Food;
  const planned = (food_id: string, servings = 1) =>
    ({ food_id, servings, weekday: 0, meal: "lunch" }) as unknown as MealPlanItem;

  it("adds the same ingredient together, by unit", () => {
    const list = shoppingList(
      [planned("oats", 2), planned("oats"), planned("cake"), planned("fruit"), planned("gone")],
      [
        food("oats", recipe),
        food("cake", "Ingredients:\n- milk | 1 cup | 5\n- Eggs | 2\n- Salt | a pinch"),
        food("fruit", null),
      ],
    );
    expect(list.lines).toEqual([
      { name: "Eggs", amounts: ["2"], cost: null, partial: true },
      { name: "Milk", amounts: ["600 ml", "1 cup"], cost: 5, partial: true },
      { name: "Oats", amounts: ["150 g"], cost: 24, partial: false },
      { name: "Salt", amounts: ["a pinch"], cost: null, partial: true },
    ]);
    expect(list.cost).toBe(29);
    expect(list.without).toEqual(["fruit"]);
    expect(shoppingText(list).split("\n")[1]).toBe("- Milk: 600 ml + 1 cup");
  });
});

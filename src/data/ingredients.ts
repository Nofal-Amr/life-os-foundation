/**
 * What goes into a food, and the week's shopping from it.
 *
 * Ingredients live at the top of the food's recipe text, one per line, so
 * there is no new column and older versions still show them as readable text:
 *
 *   Ingredients:
 *   - Oats | 50 g | 8
 *   - Milk | 200 ml
 *
 *   1. Warm the milk ...
 *
 * Amounts and costs are for one serving.
 */
import type { Food } from "./food";
import { foodRecipe, type MealPlanItem } from "./mealPlan";

export type Ingredient = {
  name: string;
  /** As written: "50 g", "نص كيلو", or empty. */
  amount: string;
  /** Rough cost for one serving, if known. */
  cost: number | null;
};

const HEADING = /^\s*(?:#+\s*)?(ingredients|المكونات|مكونات|المقادير)\s*[:：]?\s*$/i;
const BULLET = /^\s*[-*+•]\s*/;

/** Arabic-Indic digits and decimal mark to plain ones. */
const plain = (text: string) =>
  text.replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660)).replace(/٫/g, ".");

const numberIn = (text: string): number | null => {
  const match = /\d+(?:[.,]\d+)?/.exec(plain(text));
  return match ? Number(match[0].replace(",", ".")) : null;
};

/** "Oats | 50 g | 8", or just "Oats". */
function parseLine(line: string): Ingredient | null {
  const [name = "", amount = "", cost = ""] = line
    .replace(BULLET, "")
    .split("|")
    .map((part) => part.trim());
  return name ? { name, amount, cost: numberIn(cost) } : null;
}

/** A recipe's ingredients and the rest of its text. */
export function readRecipe(text: string | null | undefined): {
  ingredients: Ingredient[];
  method: string;
} {
  const lines = (text ?? "").split(/\r?\n/);
  const first = lines.findIndex((line) => line.trim());
  if (first < 0 || !HEADING.test(lines[first]!))
    return { ingredients: [], method: (text ?? "").trim() };
  let at = first + 1;
  const ingredients: Ingredient[] = [];
  for (; at < lines.length && BULLET.test(lines[at]!); at++) {
    const item = parseLine(lines[at]!);
    if (item) ingredients.push(item);
  }
  return { ingredients, method: lines.slice(at).join("\n").trim() };
}

/** Back to one text; the opposite of `readRecipe`. */
export function writeRecipe(ingredients: Ingredient[], method: string): string {
  const field = (text: string) => text.replace(/[|\r\n]+/g, " ").trim();
  const lines = ingredients
    .filter((item) => field(item.name))
    .map((item) => {
      const parts = [field(item.name), field(item.amount), item.cost == null ? "" : `${item.cost}`];
      while (parts.length > 1 && !parts.at(-1)) parts.pop();
      return `- ${parts.join(" | ")}`;
    });
  return [lines.length ? ["Ingredients:", ...lines].join("\n") : "", method.trim()]
    .filter(Boolean)
    .join("\n\n");
}

/** What the ingredients add up to, or null while any of them has no cost. */
export function ingredientsCost(ingredients: Ingredient[]): number | null {
  if (!ingredients.length || ingredients.some((item) => item.cost == null)) return null;
  return Math.round(ingredients.reduce((sum, item) => sum + item.cost!, 0) * 100) / 100;
}

/* -------------------------------------------------------- the shopping */

export type ShoppingLine = {
  name: string;
  /** "350 g", "3", "2 × نص كيلو"; several when units differ. */
  amounts: string[];
  /** Sum of the known costs; null when none is known. */
  cost: number | null;
  /** Some of it has no cost, so `cost` is only part. */
  partial: boolean;
};

export type ShoppingList = {
  lines: ShoppingLine[];
  cost: number;
  /** Planned foods with no ingredients written, listed by name. */
  without: string[];
};

const tidy = (value: number) => String(Math.round(value * 100) / 100);

/** "50 g" → 50 of "g"; words with no leading number stay whole. */
function split(amount: string): { count: number; unit: string } | null {
  const match = /^(\d+(?:[.,]\d+)?)\s*(\D*)$/.exec(plain(amount).trim());
  return match ? { count: Number(match[1]!.replace(",", ".")), unit: match[2]!.trim() } : null;
}

/** Everything the planned items need, the same ingredient added together. */
export function shoppingList(items: MealPlanItem[], foods: Food[]): ShoppingList {
  const byId = new Map(foods.map((food) => [food.id, food]));
  const found = new Map<
    string,
    { name: string; units: Map<string, number>; words: Map<string, number> } & Pick<
      ShoppingLine,
      "cost" | "partial"
    >
  >();
  const without = new Set<string>();
  for (const item of items) {
    const food = byId.get(item.food_id);
    if (!food) continue;
    const { ingredients } = readRecipe(foodRecipe(food));
    if (!ingredients.length) without.add(food.name);
    const times = Number(item.servings);
    for (const part of ingredients) {
      const key = part.name.toLowerCase();
      const line = found.get(key) ?? {
        name: part.name,
        units: new Map<string, number>(),
        words: new Map<string, number>(),
        cost: null,
        partial: false,
      };
      const amount = split(part.amount);
      if (amount)
        line.units.set(amount.unit, (line.units.get(amount.unit) ?? 0) + amount.count * times);
      else if (part.amount) line.words.set(part.amount, (line.words.get(part.amount) ?? 0) + times);
      if (part.cost == null) line.partial = true;
      else line.cost = (line.cost ?? 0) + part.cost * times;
      found.set(key, line);
    }
  }
  const lines = [...found.values()]
    .map(({ units, words, ...line }) => ({
      ...line,
      amounts: [
        ...[...units].map(([unit, count]) => `${tidy(count)} ${unit}`.trim()),
        ...[...words].map(([text, times]) => (times === 1 ? text : `${tidy(times)} × ${text}`)),
      ],
    }))
    .sort((a, b) => a.name.localeCompare(b.name));
  return {
    lines,
    cost: lines.reduce((sum, line) => sum + (line.cost ?? 0), 0),
    without: [...without].sort((a, b) => a.localeCompare(b)),
  };
}

/** The list as plain text, to paste into a message or a note. */
export const shoppingText = (list: ShoppingList): string =>
  list.lines
    .map((line) => `- ${[line.name, line.amounts.join(" + ")].filter(Boolean).join(": ")}`)
    .join("\n");

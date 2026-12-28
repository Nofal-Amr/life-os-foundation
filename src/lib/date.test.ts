import { describe, expect, it } from "vitest";

import { readsFrom } from "./date";

describe("readsFrom", () => {
  const morning = new Date(2026, 11, 28, 8, 0, 0, 1);
  const evening = new Date(2026, 11, 28, 21, 30, 5, 999);
  const nextDay = new Date(2026, 11, 29, 9);

  it("is the same all day, so the offline copy is found again", () => {
    expect(readsFrom(30, "day", evening)).toBe(readsFrom(30, "day", morning));
  });

  it("can stay the same on later days too, and never starts too late", () => {
    const from = readsFrom(90, "month", morning);
    expect(readsFrom(90, "month", nextDay)).toBe(from);
    expect(new Date(from).getTime()).toBeLessThanOrEqual(new Date(2026, 8, 29).getTime());
  });
});

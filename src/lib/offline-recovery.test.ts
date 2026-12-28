import { describe, expect, it } from "vitest";

import { missingColumnOf, withClientIds, withoutColumn } from "./offline";

describe("missingColumnOf", () => {
  it("reads the column out of PostgREST's message", () => {
    expect(
      missingColumnOf(
        "Could not find the 'updated_at' column of 'resource_readings' in the schema cache",
      ),
    ).toBe("updated_at");
    expect(missingColumnOf("some other error")).toBeNull();
    expect(missingColumnOf(undefined)).toBeNull();
  });
});

describe("withoutColumn", () => {
  it("drops the column from one row", () => {
    expect(withoutColumn(JSON.stringify({ reading: 5, updated_at: "x" }), "updated_at")).toBe(
      JSON.stringify({ reading: 5 }),
    );
  });

  it("drops it from every row of a list", () => {
    const body = JSON.stringify([
      { a: 1, bad: 2 },
      { a: 2, bad: 3 },
    ]);
    expect(withoutColumn(body, "bad")).toBe(JSON.stringify([{ a: 1 }, { a: 2 }]));
  });

  it("is null when the column is not there or the body is not JSON", () => {
    expect(withoutColumn(JSON.stringify({ a: 1 }), "bad")).toBeNull();
    expect(withoutColumn("not json", "bad")).toBeNull();
  });
});

describe("withClientIds", () => {
  const none = new URLSearchParams();
  it("gives every new row an id, so sending it twice can't save it twice", () => {
    const rows = JSON.parse(
      withClientIds(
        "POST",
        "tasks",
        none,
        JSON.stringify([{ title: "a" }, { title: "b", id: "x" }]),
      ),
    ) as { id: string }[];
    expect(rows[0]!.id).toMatch(/^[0-9a-f-]{36}$/);
    expect(rows[1]!.id).toBe("x");
  });

  it("leaves changes, upserts and tables without their own id alone", () => {
    const body = JSON.stringify({ title: "a" });
    expect(withClientIds("PATCH", "tasks", none, body)).toBe(body);
    expect(withClientIds("POST", "pod_members", none, body)).toBe(body);
    expect(withClientIds("POST", "tasks", new URLSearchParams("on_conflict=id"), body)).toBe(body);
  });
});

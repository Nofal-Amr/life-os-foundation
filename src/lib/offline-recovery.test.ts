import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

import { describe, expect, it } from "vitest";

import { missingColumnOf, replayHeaders, withClientIds, withoutColumn } from "./offline";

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

  it("covers every table the app adds rows to", () => {
    // Usage records are only counts for the user's own page; a repeat is harmless.
    const skipped = new Set(["ux_events"]);
    const files = (dir: string): string[] =>
      readdirSync(dir, { withFileTypes: true }).flatMap((item) =>
        item.isDirectory()
          ? files(join(dir, item.name))
          : /\.tsx?$/.test(item.name) && !/\.(test|server)\./.test(item.name)
            ? [join(dir, item.name)]
            : [],
      );
    const tables = new Set(
      files("src").flatMap((file) =>
        [...readFileSync(file, "utf8").matchAll(/\.from\("(\w+)"[^)]*\)\s*\.insert\(/g)].map(
          (match) => match[1]!,
        ),
      ),
    );
    expect(tables.size).toBeGreaterThan(30);
    const missing = [...tables].filter(
      (table) =>
        !skipped.has(table) && !("id" in JSON.parse(withClientIds("POST", table, none, "{}"))),
    );
    expect(missing).toEqual([]);
  });
});

describe("replayHeaders", () => {
  const single = { accept: "application/vnd.pgrst.object+json", prefer: "return=representation" };

  it("lets a new row that was already saved pass quietly", () => {
    const headers = replayHeaders({ method: "POST", headers: single }, "t");
    expect(headers["accept"]).toBe("application/json");
    expect(headers["prefer"]).toBe("return=representation,resolution=ignore-duplicates");
    expect(headers["authorization"]).toBe("Bearer t");
  });

  it("keeps an upsert's own way of handling copies, and leaves changes alone", () => {
    const upsert = { prefer: "resolution=merge-duplicates" };
    expect(replayHeaders({ method: "POST", headers: upsert }, null)["prefer"]).toBe(
      "resolution=merge-duplicates",
    );
    expect(replayHeaders({ method: "PATCH", headers: single }, null)).toEqual(single);
  });
});

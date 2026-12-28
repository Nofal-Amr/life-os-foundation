import { beforeEach, describe, expect, it, vi } from "vitest";

type Row = Record<string, unknown>;
const { db, server } = vi.hoisted(() => ({
  db: {} as Record<string, Record<string, unknown>[]>,
  /** The table whose next save fails, as on a bad connection. */
  server: { failOn: null as string | null },
}));

vi.mock("@/integrations/supabase/client", () => ({
  supabase: {
    auth: {
      getSession: async () => ({ data: { session: { user: { id: "user-1" } } }, error: null }),
    },
    from: (table: string) => ({
      // Like the server: a row whose id is there already is left alone.
      upsert: async (rows: Record<string, unknown>[]) => {
        if (server.failOn === table) {
          server.failOn = null;
          return { error: { message: "Failed" } };
        }
        const list = (db[table] ??= []);
        for (const row of rows)
          if (!list.some((item) => item["id"] === row["id"])) list.push({ ...row });
        return { error: null };
      },
      delete: () => ({
        in: async (_column: string, ids: string[]) => {
          db[table] = (db[table] ?? []).filter((row) => !ids.includes(row["id"] as string));
          return { error: null };
        },
      }),
    }),
  },
}));

const { allKeys, findExisting, importPlan, planItems, toggleItem, undoImport } =
  await import("@/data/planImport");
const { parsePlan } = await import("@/lib/planMarkdown");
const { SAMPLE_CAREER_PLAN } = await import("@/lib/planPrompts");

const rows = (table: string): Row[] => db[table] ?? [];
/** What the page would hand over: everything saved so far. */
const existing = () =>
  Object.fromEntries(
    ["goals", "projects", "tasks", "habits", "notes"].map((table) => [table, rows(table)]),
  ) as unknown as Parameters<typeof findExisting>[2];
const total = () => Object.values(db).reduce((sum, list) => sum + list.length, 0);

beforeEach(() => {
  for (const table of Object.keys(db)) delete db[table];
  server.failOn = null;
});

describe("plan import", () => {
  it("creates the 4-week career plan, linked, with dates from the start date", async () => {
    const plan = parsePlan(SAMPLE_CAREER_PLAN);
    const items = planItems(plan, "2026-11-16");
    const result = await importPlan(plan, new Set(allKeys(items)), "2026-11-16");
    expect(result).toMatchObject({ goal: 1, projects: 3, tasks: 13, habits: 2, notes: 1 });

    const [goal] = rows("goals");
    expect(goal).toMatchObject({ name: "Land a junior data analyst role", category: "career" });
    const tasks = rows("tasks");
    expect(tasks.every((t) => t["goal_id"] === goal!["id"])).toBe(true);
    const projects = rows("projects");
    const skills = projects.find((p) => p["name"] === "Skills refresh")!;
    expect(skills["priority"]).toBe("high");
    const course = tasks.find((t) => String(t["title"]).startsWith("Finish the SQL"))!;
    expect(course).toMatchObject({
      project_id: skills["id"],
      due_date: "2026-11-22",
      start_date: "2026-11-16",
      estimated_minutes: 240,
      estimate_unit: "hours",
    });
    const step = tasks.find((t) => t["title"] === "Watch the first lesson")!;
    expect(step["parent_task_id"]).toBe(course["id"]);
    const apply = tasks.find((t) => String(t["title"]).startsWith("Apply to 10"))!;
    expect(apply["due_date"]).toBe("2026-12-13");
    expect(rows("habits").map((h) => h["frequency"])).toEqual(["daily", "weekly"]);
    expect(rows("notes")[0]).toMatchObject({ tags: ["plan"] });
  });

  it("leaves week tasks without dates when no start date is chosen", async () => {
    const plan = parsePlan(SAMPLE_CAREER_PLAN);
    await importPlan(plan, new Set(allKeys(planItems(plan, null))), null);
    expect(rows("tasks").every((t) => t["due_date"] === null)).toBe(true);
  });

  it("skips unticked items, and unticking a project unticks its tasks", async () => {
    const plan = parsePlan(SAMPLE_CAREER_PLAN);
    const items = planItems(plan, null);
    let selected = new Set(allKeys(items));
    const portfolio = items.find((i) => i.label === "Portfolio")!;
    selected = toggleItem(selected, portfolio);
    selected.delete("h0");
    selected.delete("goal");
    const result = await importPlan(plan, selected, null);
    expect(result).toMatchObject({ goal: 0, projects: 2, tasks: 9, habits: 1, notes: 1 });
    expect(rows("tasks").every((t) => t["goal_id"] === null)).toBe(true);
    expect(rows("projects").map((p) => p["name"])).not.toContain("Portfolio");
    // Ticking it again brings the children back.
    expect(toggleItem(selected, portfolio).has(portfolio.children[0]!.key)).toBe(true);
  });

  it("never creates a step whose task was unticked", async () => {
    const plan = parsePlan("# Goal: G\n- [ ] Parent\n  - [ ] Step");
    const selected = new Set(["goal", "t0.s0"]);
    const result = await importPlan(plan, selected, null);
    expect(result.tasks).toBe(0);
  });
});

describe("importing is safe to repeat", () => {
  const plan = parsePlan(SAMPLE_CAREER_PLAN);
  const start = "2026-11-16";
  const all = new Set(allKeys(planItems(plan, start)));

  it("adds only the rest when Create is pressed again after an error", async () => {
    server.failOn = "notes"; // The last thing saved: every task is in by then.
    await expect(importPlan(plan, all, start, existing())).rejects.toBeTruthy();
    expect(rows("tasks")).toHaveLength(13);
    const again = await importPlan(plan, all, start, existing());
    expect(again).toMatchObject({ goal: 0, projects: 0, tasks: 0, notes: 1 });
    expect(rows("tasks")).toHaveLength(13);
    expect(total()).toBe(20);
  });

  it("makes no copies even when the page doesn't know yet what was saved", async () => {
    await importPlan(plan, all, start);
    await importPlan(plan, all, start);
    expect(total()).toBe(20);
  });

  it("recognises tasks that an older import gave other ids", async () => {
    await importPlan(plan, all, start);
    for (const table of ["tasks", "projects", "goals"])
      for (const row of rows(table)) {
        for (const field of ["id", "project_id", "goal_id", "parent_task_id"])
          if (row[field]) row[field] = `old-${String(row[field])}`;
      }
    expect(findExisting(plan, start, existing()).size).toBe(all.size);
    expect((await importPlan(plan, all, start, existing())).tasks).toBe(0);
  });

  it("keeps repeats the plan really has, and lets a finished undated plan be done again", async () => {
    const gym = parsePlan("## Project: Gym\n- [ ] Session\n- [ ] Session\n- [ ] Session");
    const keys = new Set(allKeys(planItems(gym, null)));
    await importPlan(gym, keys, null, existing());
    expect(rows("tasks")).toHaveLength(3);
    await importPlan(gym, keys, null, existing());
    expect(rows("tasks")).toHaveLength(3);
    for (const row of rows("tasks")) row["status"] = "completed";
    await importPlan(gym, keys, null, existing());
    expect(rows("tasks")).toHaveLength(6);
    expect(rows("projects")).toHaveLength(1);
  });

  it("undoes the whole plan and nothing else", async () => {
    db["tasks"] = [{ id: "mine", title: "Mine", status: "todo", due_date: null }];
    const result = await importPlan(plan, all, start, existing());
    await undoImport(result.made);
    expect(total()).toBe(1);
    expect(rows("tasks")[0]!["id"]).toBe("mine");
  });
});

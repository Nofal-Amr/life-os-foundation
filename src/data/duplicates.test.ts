import { describe, expect, it } from "vitest";

import { duplicateTasks, emptyTwins, withSteps } from "./duplicates";
import type { Task } from "./tasks";

let n = 0;
const task = (over: Partial<Task>): Task =>
  ({
    id: `t${++n}`,
    title: "Read",
    status: "todo",
    due_date: "2026-12-01",
    due_time: null,
    project_id: null,
    goal_id: null,
    parent_task_id: null,
    created_at: `2026-11-0${n % 9}T00:00:00Z`,
    updated_at: `2026-11-0${n % 9}T00:00:00Z`,
    ...over,
  }) as Task;

describe("duplicateTasks", () => {
  const projects = [
    { id: "p1", name: "Study" },
    { id: "p2", name: "study " },
    { id: "p3", name: "Work" },
  ];

  it("finds copies across copies of the same project, and keeps the first", () => {
    const first = task({ project_id: "p1", created_at: "2026-11-01T00:00:00Z" });
    const second = task({ project_id: "p2", created_at: "2026-11-02T00:00:00Z" });
    const other = task({ project_id: "p3" });
    const [group, ...rest] = duplicateTasks([second, other, first], projects, []);
    expect(rest).toEqual([]);
    expect(group!.keep.id).toBe(first.id);
    expect(group!.extras.map((item) => item.id)).toEqual([second.id]);
  });

  it("keeps the copy that has been worked on", () => {
    const first = task({ created_at: "2026-11-01T00:00:00Z" });
    const used = task({ created_at: "2026-11-02T00:00:00Z" });
    const step = task({ title: "Step", parent_task_id: used.id, status: "completed" });
    expect(duplicateTasks([first, used, step], [], [])[0]!.keep.id).toBe(used.id);
  });

  it("leaves finished tasks, steps and other dates out of it", () => {
    const a = task({});
    expect(
      duplicateTasks(
        [
          a,
          task({ status: "completed" }),
          task({ due_date: "2026-12-02" }),
          task({ parent_task_id: a.id }),
        ],
        [],
        [],
      ),
    ).toEqual([]);
  });
});

describe("what goes with the copies", () => {
  it("takes their steps", () => {
    const parent = task({});
    const step = task({ parent_task_id: parent.id });
    expect(withSteps([parent.id], [parent, step, task({})])).toEqual([step.id, parent.id]);
  });

  it("only takes a project that is empty and has a twin that stays", () => {
    const item = (id: string, name: string) => ({ id, name, created_at: id });
    const items = [item("1", "Study"), item("2", "Study"), item("3", "Alone")];
    expect(emptyTwins(items, (x) => x.id === "2").map((x) => x.id)).toEqual(["1"]);
    expect(emptyTwins(items, () => false).map((x) => x.id)).toEqual(["2"]);
    expect(emptyTwins(items, () => true)).toEqual([]);
  });
});

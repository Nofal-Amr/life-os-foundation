/**
 * Creates what a plan markdown describes (see src/lib/planMarkdown.ts):
 * the goal, its projects, their tasks and steps, habits and a note. Tasks
 * carry both their project and the goal, which is how a project is tied to
 * its goal.
 *
 * Importing is safe to repeat. Every item's id is worked out from what it is,
 * so pressing Create again after an error, or pasting the same plan twice,
 * finds what's already there instead of making a second copy.
 */
import type { Goal } from "@/data/goals";
import type { Habit } from "@/data/habits";
import type { Note } from "@/data/notes";
import type { Project } from "@/data/projects";
import type { Task } from "@/data/tasks";
import { supabase } from "@/integrations/supabase/client";
import { taskDueDate, taskStartDate, type ParsedPlan, type PlanTask } from "@/lib/planMarkdown";
import { currentUserId, writeWithColumnFallback } from "@/lib/supabase-helpers";

export type PlanItemKind = "goal" | "project" | "task" | "step" | "habit" | "notes";

export type PlanItem = {
  key: string;
  kind: PlanItemKind;
  label: string;
  /** Short extra detail: a date, a week, a priority. */
  detail: string | null;
  children: PlanItem[];
};

function taskDetail(task: PlanTask, start: string | null): string | null {
  const due = taskDueDate(task, start);
  const parts: string[] = [];
  if (due) parts.push(`due ${due}`);
  else if (task.week !== null) parts.push(`week ${task.week}`);
  else if (task.day !== null) parts.push(`day ${task.day}`);
  if (task.priority && task.priority !== "medium") parts.push(task.priority);
  if (task.done) parts.push("done");
  return parts.length ? parts.join(" · ") : null;
}

function taskItems(tasks: PlanTask[], prefix: string, start: string | null): PlanItem[] {
  return tasks.map((task, j) => ({
    key: `${prefix}t${j}`,
    kind: "task" as const,
    label: task.title,
    detail: taskDetail(task, start),
    children: task.steps.map((step, k) => ({
      key: `${prefix}t${j}.s${k}`,
      kind: "step" as const,
      label: step.title,
      detail: taskDetail(step, start),
      children: [],
    })),
  }));
}

/** The plan as a tree for the preview, each item with a key for ticking. */
export function planItems(plan: ParsedPlan, start: string | null): PlanItem[] {
  const items: PlanItem[] = [];
  if (plan.goal) {
    items.push({
      key: "goal",
      kind: "goal",
      label: plan.goal.name,
      detail: plan.goal.deadline ? `by ${plan.goal.deadline}` : null,
      children: [],
    });
  }
  plan.projects.forEach((project, i) => {
    items.push({
      key: `p${i}`,
      kind: "project",
      label: project.name,
      detail: project.due ? `due ${project.due}` : null,
      children: taskItems(project.tasks, `p${i}.`, start),
    });
  });
  items.push(...taskItems(plan.tasks, "", start));
  plan.habits.forEach((habit, i) =>
    items.push({
      key: `h${i}`,
      kind: "habit",
      label: habit.name,
      detail: habit.frequency,
      children: [],
    }),
  );
  if (plan.notes) {
    items.push({
      key: "notes",
      kind: "notes",
      label: "Plan notes",
      detail: plan.notes.split("\n")[0] ?? null,
      children: [],
    });
  }
  return items;
}

/** Every key in the tree: everything ticked. */
export function allKeys(items: PlanItem[]): string[] {
  return items.flatMap((item) => [item.key, ...allKeys(item.children)]);
}

/** Ticking or unticking an item does the same to everything under it. */
export function toggleItem(selected: Set<string>, item: PlanItem): Set<string> {
  const next = new Set(selected);
  const on = !selected.has(item.key);
  for (const key of allKeys([item])) {
    if (on) next.add(key);
    else next.delete(key);
  }
  return next;
}

/** What's in Life OS already, to match the plan against. */
export type ExistingItems = {
  goals: Pick<Goal, "id" | "name">[];
  projects: Pick<Project, "id" | "name">[];
  tasks: Pick<Task, "id" | "title" | "due_date" | "status" | "project_id" | "parent_task_id">[];
  habits: Pick<Habit, "id" | "name">[];
  notes: Pick<Note, "id" | "title" | "body">[];
};

const same = (a: string | null | undefined, b: string | null | undefined) =>
  (a ?? "").trim().replace(/\s+/g, " ").toLowerCase() ===
  (b ?? "").trim().replace(/\s+/g, " ").toLowerCase();

const noteTitle = (plan: ParsedPlan) =>
  plan.goal ? `${plan.goal.name}: plan notes` : "Plan notes";

/**
 * The items of the plan that are in Life OS already: item key → its id there.
 * A task matches on its title, date and project; each existing task is matched
 * once, so a plan that really has three gym sessions keeps all three. A
 * finished task with no date doesn't count: doing it again is a new task.
 */
export function findExisting(
  plan: ParsedPlan,
  start: string | null,
  existing: ExistingItems,
): Map<string, string> {
  const found = new Map<string, string>();
  const used = new Set<string>();
  const projectName = new Map(existing.projects.map((project) => [project.id, project.name]));

  const goal = plan.goal && existing.goals.find((item) => same(item.name, plan.goal!.name));
  if (goal) found.set("goal", goal.id);

  const matchTask = (task: PlanTask, project: string | null, parent: string | null) => {
    const due = taskDueDate(task, start);
    return existing.tasks.find(
      (item) =>
        !used.has(item.id) &&
        same(item.title, task.title) &&
        (item.due_date ?? null) === due &&
        (item.parent_task_id ?? null) === parent &&
        (parent !== null || same(projectName.get(item.project_id ?? ""), project)) &&
        (due !== null ||
          parent !== null ||
          task.done ||
          !["completed", "cancelled"].includes(item.status)),
    );
  };
  const matchTasks = (tasks: PlanTask[], prefix: string, project: string | null) =>
    tasks.forEach((task, j) => {
      const match = matchTask(task, project, null);
      if (!match) return;
      used.add(match.id);
      found.set(`${prefix}t${j}`, match.id);
      task.steps.forEach((step, k) => {
        const stepMatch = matchTask(step, project, match.id);
        if (!stepMatch) return;
        used.add(stepMatch.id);
        found.set(`${prefix}t${j}.s${k}`, stepMatch.id);
      });
    });

  plan.projects.forEach((project, i) => {
    const match = existing.projects.find((item) => same(item.name, project.name));
    if (match) found.set(`p${i}`, match.id);
    matchTasks(project.tasks, `p${i}.`, project.name);
  });
  matchTasks(plan.tasks, "", null);
  plan.habits.forEach((habit, i) => {
    const match = existing.habits.find((item) => same(item.name, habit.name));
    if (match) found.set(`h${i}`, match.id);
  });
  const note =
    plan.notes &&
    existing.notes.find((item) => same(item.title, noteTitle(plan)) && same(item.body, plan.notes));
  if (note) found.set("notes", note.id);
  return found;
}

/** A uuid that is always the same for the same words. */
export async function stableId(...parts: string[]): Promise<string> {
  const bytes = new TextEncoder().encode(parts.join("\u0000"));
  const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes)).slice(0, 16);
  hash[6] = (hash[6]! & 0x0f) | 0x80;
  hash[8] = (hash[8]! & 0x3f) | 0x80;
  const hex = [...hash].map((byte) => byte.toString(16).padStart(2, "0")).join("");
  return [
    hex.slice(0, 8),
    hex.slice(8, 12),
    hex.slice(12, 16),
    hex.slice(16, 20),
    hex.slice(20),
  ].join("-");
}

type PlanTable = "goals" | "projects" | "tasks" | "habits" | "notes";

export type ImportResult = {
  goal: number;
  projects: number;
  tasks: number;
  habits: number;
  notes: number;
  /** What this import made, so the whole plan can be taken out again. */
  made: { table: PlanTable; ids: string[] }[];
};

function describe(task: PlanTask): string | null {
  const parts = [
    task.description,
    task.areas.length ? task.areas.map((a) => `#${a}`).join(" ") : null,
  ];
  const text = parts.filter(Boolean).join("\n");
  return text || null;
}

/** Saves new rows; a row whose id the server already has is left as it is. */
async function addRows(table: PlanTable, rows: ({ id: string } & Record<string, unknown>)[]) {
  if (!rows.length) return;
  // Every row has the same columns, so the first one stands for them all.
  const result = await writeWithColumnFallback(rows[0]!, (columns) =>
    supabase
      .from(table)
      .upsert(
        rows.map((row) =>
          Object.fromEntries(Object.entries(row).filter(([column]) => column in columns)),
        ) as never,
        { onConflict: "id", ignoreDuplicates: true },
      ),
  );
  if (result.error) throw result.error;
}

/**
 * Creates the ticked items that aren't in Life OS yet. Steps are created only under a task that is there. Week and
 * @dN dates come from `start` only.
 */
export async function importPlan(
  plan: ParsedPlan,
  selected: Set<string>,
  start: string | null,
  existing: ExistingItems = { goals: [], projects: [], tasks: [], habits: [], notes: [] },
): Promise<ImportResult> {
  const user_id = await currentUserId();
  const found = findExisting(plan, start, existing);
  const taken = new Set(Object.values(existing).flatMap((list) => list.map((item) => item.id)));
  const isNew = (key: string) => selected.has(key) && !found.has(key);
  // The same words give the same id, so a second try can't make a second copy.
  // An id that's taken by something that didn't match (the same task, finished
  // last month) is passed over for the next one.
  const idFor = async (...parts: string[]) => {
    for (let nth = 1; ; nth++) {
      const id = await stableId(user_id, start ?? "", ...parts, String(nth));
      if (taken.has(id)) continue;
      taken.add(id);
      return id;
    }
  };

  const goals: ({ id: string } & Record<string, unknown>)[] = [];
  const projects: typeof goals = [];
  const tasks: typeof goals = [];
  const steps: typeof goals = [];
  const habits: typeof goals = [];
  const notes: typeof goals = [];

  let goalId = selected.has("goal") ? (found.get("goal") ?? null) : null;
  if (plan.goal && isNew("goal")) {
    goalId = await idFor("goal", plan.goal.name);
    goals.push({
      id: goalId,
      user_id,
      name: plan.goal.name,
      description: plan.goal.description,
      category: plan.goal.areas[0] ?? null,
      target_date: plan.goal.deadline,
      status: "active",
      progress: 0,
      icon: null,
      color: null,
    });
  }

  const row = (
    id: string,
    task: PlanTask,
    projectId: string | null,
    parentId: string | null,
    position: number,
  ) => {
    const minutes = task.estimateMinutes;
    return {
      id,
      user_id,
      title: task.title,
      description: describe(task),
      status: task.done ? "completed" : "todo",
      completed_at: task.done ? new Date().toISOString() : null,
      priority: task.priority ?? "medium",
      due_date: taskDueDate(task, start),
      start_date: taskStartDate(task, start),
      project_id: projectId,
      goal_id: goalId,
      capability_id: null,
      parent_task_id: parentId,
      position,
      estimated_minutes: minutes,
      estimate_unit:
        minutes === null || minutes < 60
          ? "minutes"
          : minutes >= 480 && minutes % 480 === 0
            ? "days"
            : "hours",
    };
  };

  const addTasks = async (
    list: PlanTask[],
    prefix: string,
    projectName: string,
    projectId: string | null,
  ) => {
    for (const [j, task] of list.entries()) {
      const key = `${prefix}t${j}`;
      let id = found.get(key) ?? null;
      if (!id) {
        if (!selected.has(key)) continue;
        id = await idFor("task", projectName, task.title, taskDueDate(task, start) ?? "");
        tasks.push(row(id, task, projectId, null, j));
      }
      for (const [k, step] of task.steps.entries()) {
        if (!isNew(`${key}.s${k}`)) continue;
        steps.push(row(await idFor("step", id, step.title), step, projectId, id, k));
      }
    }
  };

  for (const [i, project] of plan.projects.entries()) {
    const key = `p${i}`;
    let projectId = found.get(key) ?? null;
    if (!projectId && selected.has(key)) {
      projectId = await idFor("project", project.name);
      const description = [
        project.description,
        plan.goal && goalId ? `Part of the goal: ${plan.goal.name}` : null,
      ]
        .filter(Boolean)
        .join("\n");
      projects.push({
        id: projectId,
        user_id,
        name: project.name,
        description: description || null,
        status: "active",
        priority: project.priority ?? "medium",
        start_date: start,
        due_date: project.due,
        icon: null,
        color: null,
      });
    }
    // Tasks under an unticked project still come in, without a project.
    await addTasks(project.tasks, `${key}.`, project.name, projectId);
  }
  await addTasks(plan.tasks, "", "", null);

  for (const [i, habit] of plan.habits.entries()) {
    if (!isNew(`h${i}`)) continue;
    habits.push({
      id: await idFor("habit", habit.name),
      user_id,
      name: habit.name,
      description: null,
      frequency: habit.frequency,
      target: 1,
      active: true,
      icon: null,
      color: null,
      category: plan.goal?.areas[0] ?? null,
    });
  }

  if (plan.notes && isNew("notes")) {
    notes.push({
      id: await idFor("notes", noteTitle(plan), plan.notes),
      user_id,
      title: noteTitle(plan),
      body: plan.notes,
      tags: ["plan"],
    });
  }

  // One request per kind, parents first.
  await addRows("goals", goals);
  await addRows("projects", projects);
  await addRows("tasks", tasks);
  await addRows("tasks", steps);
  await addRows("habits", habits);
  await addRows("notes", notes);

  const ids = (list: { id: string }[]) => list.map((item) => item.id);
  return {
    goal: goals.length,
    projects: projects.length,
    tasks: tasks.length + steps.length,
    habits: habits.length,
    notes: notes.length,
    made: (
      [
        { table: "tasks", ids: [...ids(steps), ...ids(tasks)] },
        { table: "projects", ids: ids(projects) },
        { table: "habits", ids: ids(habits) },
        { table: "notes", ids: ids(notes) },
        { table: "goals", ids: ids(goals) },
      ] satisfies ImportResult["made"]
    ).filter((entry) => entry.ids.length),
  };
}

/** Deletes rows by id, a few at a time so the address stays short. */
export async function deleteRows(table: PlanTable, ids: string[]) {
  for (let i = 0; i < ids.length; i += 50) {
    const { error } = await supabase
      .from(table)
      .delete()
      .in("id", ids.slice(i, i + 50));
    if (error) throw error;
  }
}

/** Takes out everything one import made, and nothing else. */
export async function undoImport(made: ImportResult["made"]) {
  for (const { table, ids } of made) await deleteRows(table, ids);
}

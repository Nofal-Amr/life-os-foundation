/**
 * Open tasks that are there more than once: the same title, date, time,
 * project and goal by name. Plans imported before importing was safe to
 * repeat could leave two or three copies of everything. Nothing is deleted
 * here; the user sees the copies and chooses.
 */
import type { Goal } from "@/data/goals";
import type { Project } from "@/data/projects";
import { isOpen, type Task } from "@/data/tasks";

export type DuplicateGroup = {
  key: string;
  keep: Task;
  /** The other copies, newest first. */
  extras: Task[];
};

const plain = (text: string | null | undefined) =>
  (text ?? "").trim().replace(/\s+/g, " ").toLowerCase();

export function duplicateTasks(
  tasks: Task[],
  projects: Pick<Project, "id" | "name">[],
  goals: Pick<Goal, "id" | "name">[],
): DuplicateGroup[] {
  const projectName = new Map(projects.map((item) => [item.id, plain(item.name)]));
  const goalName = new Map(goals.map((item) => [item.id, plain(item.name)]));
  const steps = new Map<string, Task[]>();
  for (const task of tasks) {
    if (!task.parent_task_id) continue;
    steps.set(task.parent_task_id, [...(steps.get(task.parent_task_id) ?? []), task]);
  }
  const groups = new Map<string, Task[]>();
  for (const task of tasks) {
    if (task.parent_task_id || !isOpen(task)) continue;
    const key = JSON.stringify([
      plain(task.title),
      task.due_date,
      task.due_time ?? null,
      projectName.get(task.project_id ?? "") ?? "",
      goalName.get(task.goal_id ?? "") ?? "",
    ]);
    groups.set(key, [...(groups.get(key) ?? []), task]);
  }

  // Keep the copy that has been worked on; between equals, the first one made.
  const worked = (task: Task) =>
    (steps.get(task.id) ?? []).filter((step) => !isOpen(step)).length * 10 +
    (task.status === "in_progress" ? 5 : 0) +
    (task.updated_at > task.created_at ? 1 : 0);
  const full = (task: Task) => (steps.get(task.id) ?? []).length;
  return [...groups.entries()]
    .filter(([, copies]) => copies.length > 1)
    .map(([key, copies]) => {
      const sorted = [...copies].sort(
        (a, b) =>
          worked(b) - worked(a) || full(b) - full(a) || a.created_at.localeCompare(b.created_at),
      );
      return {
        key,
        keep: sorted[0]!,
        extras: sorted.slice(1).sort((a, b) => b.created_at.localeCompare(a.created_at)),
      };
    });
}

/** The tasks and every step under them: what deleting these tasks takes with it. */
export function withSteps(ids: string[], tasks: Pick<Task, "id" | "parent_task_id">[]): string[] {
  const chosen = new Set(ids);
  const steps = tasks.filter((task) => task.parent_task_id && chosen.has(task.parent_task_id));
  return [...new Set([...steps.map((step) => step.id), ...ids])];
}

/** Projects or goals left with nothing in them that share a name with one that stays. */
export function emptyTwins<T extends { id: string; name: string; created_at: string }>(
  items: T[],
  inUse: (item: T) => boolean,
): T[] {
  const byName = new Map<string, T[]>();
  for (const item of items)
    byName.set(plain(item.name), [...(byName.get(plain(item.name)) ?? []), item]);
  return [...byName.values()].flatMap((twins) => {
    if (twins.length < 2) return [];
    const empty = twins.filter((item) => !inUse(item));
    if (empty.length < twins.length) return empty;
    const oldest = [...twins].sort((a, b) => a.created_at.localeCompare(b.created_at))[0];
    return empty.filter((item) => item !== oldest);
  });
}

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Copy } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { duplicateTasks, emptyTwins, withSteps } from "@/data/duplicates";
import { goalKeys, goalsQuery } from "@/data/goals";
import { deleteRows } from "@/data/planImport";
import { projectKeys, projectsQuery } from "@/data/projects";
import { taskKeys, tasksQuery } from "@/data/tasks";
import { usePreferences } from "@/hooks/usePreferences";
import { t } from "@/lib/i18n";
import { toError } from "@/lib/supabase-helpers";

/**
 * Shown only when open tasks are there more than once: the copies in a list,
 * one of each kept, and the user decides what goes.
 */
export function DuplicateTasks() {
  const queryClient = useQueryClient();
  const tasks = useQuery(tasksQuery());
  const projects = useQuery(projectsQuery());
  const goals = useQuery(goalsQuery());
  const { fmtDate } = usePreferences();
  const [open, setOpen] = useState(false);
  const [kept, setKept] = useState<Set<string>>(new Set());

  const ready = tasks.data && projects.data && goals.data;
  const all = tasks.data ?? [];
  const groups = ready ? duplicateTasks(all, projects.data, goals.data) : [];
  const extras = groups.flatMap((group) => group.extras);
  const chosen = extras.filter((task) => !kept.has(task.id));

  // Copies of the project or goal itself, once nothing is left inside them.
  const going = new Set(
    withSteps(
      chosen.map((task) => task.id),
      all,
    ),
  );
  const staying = all.filter((task) => !going.has(task.id));
  const touched = (field: "project_id" | "goal_id") =>
    new Set(chosen.map((task) => task[field]).filter(Boolean) as string[]);
  const emptied = (
    field: "project_id" | "goal_id",
    list: typeof projects.data | typeof goals.data,
  ) => {
    const from = touched(field);
    return emptyTwins((list ?? []) as { id: string; name: string; created_at: string }[], (item) =>
      staying.some((task) => task[field] === item.id),
    ).filter((item) => from.has(item.id));
  };
  const twinProjects = ready ? emptied("project_id", projects.data) : [];
  const twinGoals = ready ? emptied("goal_id", goals.data) : [];

  const remove = useMutation({
    mutationFn: async () => {
      await deleteRows("tasks", [...going]);
      await deleteRows(
        "projects",
        twinProjects.map((item) => item.id),
      );
      await deleteRows(
        "goals",
        twinGoals.map((item) => item.id),
      );
      return chosen.length;
    },
    onSuccess: (count) => {
      setOpen(false);
      setKept(new Set());
      toast.success(`${t("Copies deleted")}: ${count}`);
    },
    onError: (error) => toast.error(toError(error).message),
    onSettled: () => {
      for (const key of [taskKeys.all, projectKeys.all, goalKeys.all])
        void queryClient.invalidateQueries({ queryKey: key });
    },
  });

  if (!extras.length) return null;

  return (
    <>
      <div className="mb-6 flex flex-wrap items-center gap-3 rounded-xl border border-border bg-card p-4">
        <Copy className="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
        <p className="min-w-0 flex-1 text-sm">
          {t("Tasks that are here more than once")}: {groups.length}
        </p>
        <Button type="button" size="sm" variant="outline" onClick={() => setOpen(true)}>
          {t("See the copies")}
        </Button>
      </div>

      <Dialog open={open} onOpenChange={setOpen}>
        <DialogContent className="flex max-h-[85vh] flex-col">
          <DialogHeader>
            <DialogTitle>{t("Delete copies")}</DialogTitle>
            <DialogDescription>
              {t(
                "Same title, date, project and goal. One of each stays. Untick any copy you want to keep too.",
              )}
            </DialogDescription>
          </DialogHeader>
          <ul className="min-h-0 flex-1 divide-y divide-border overflow-y-auto">
            {groups.map((group) => (
              <li key={group.key} className="py-2 text-sm">
                <p className="break-words font-medium" dir="auto">
                  {group.keep.title}
                </p>
                <p className="text-xs text-muted-foreground">
                  {[
                    group.keep.due_date ? fmtDate(group.keep.due_date) : null,
                    projects.data?.find((item) => item.id === group.keep.project_id)?.name,
                    t("1 stays"),
                  ]
                    .filter(Boolean)
                    .join(" · ")}
                </p>
                {group.extras.map((task, index) => (
                  <label key={task.id} className="flex min-h-10 items-center gap-3">
                    <input
                      type="checkbox"
                      className="size-4 shrink-0 accent-primary"
                      checked={!kept.has(task.id)}
                      onChange={() =>
                        setKept((now) => {
                          const next = new Set(now);
                          if (!next.delete(task.id)) next.add(task.id);
                          return next;
                        })
                      }
                    />
                    <span className="text-muted-foreground">
                      {t("Delete copy")} {index + 1} · {t("added")} {fmtDate(task.created_at)}
                    </span>
                  </label>
                ))}
              </li>
            ))}
          </ul>
          {twinProjects.length || twinGoals.length ? (
            <p className="text-xs text-muted-foreground">
              {t("These copies will be empty, so they go too")}:{" "}
              {[...twinProjects, ...twinGoals].map((item) => item.name).join(", ")}
            </p>
          ) : null}
          <DialogFooter>
            <Button type="button" variant="outline" onClick={() => setOpen(false)}>
              {t("Cancel")}
            </Button>
            <Button
              type="button"
              variant="destructive"
              disabled={!chosen.length || remove.isPending}
              onClick={() => remove.mutate()}
            >
              {t("Delete copies")}: {chosen.length}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </>
  );
}

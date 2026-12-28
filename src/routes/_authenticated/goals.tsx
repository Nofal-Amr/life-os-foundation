import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { createFileRoute } from "@tanstack/react-router";
import { useState } from "react";
import { toast } from "sonner";

import { ConfirmDialog } from "@/components/app/ConfirmDialog";
import { DatePicker } from "@/components/app/DatePicker";
import { EntityIcon, EntityIdentityPicker } from "@/components/app/EntityIdentity";
import { FormDialog } from "@/components/app/FormDialog";
import { GoalPlanDialog } from "@/components/app/GoalPlanDialog";
import { PageHeader } from "@/components/app/PageHeader";
import { EmptyState, ErrorState, LoadingState } from "@/components/app/States";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Progress } from "@/components/ui/progress";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Slider } from "@/components/ui/slider";
import { Textarea } from "@/components/ui/textarea";
import { GOAL_STATUSES } from "@/data/enums";
import {
  createGoal,
  deleteGoal,
  goalKeys,
  goalsQuery,
  updateGoal,
  type Goal,
  type GoalInput,
} from "@/data/goals";
import { withSteps } from "@/data/duplicates";
import { deleteRows } from "@/data/planImport";
import { taskKeys, tasksQuery } from "@/data/tasks";
import { workLeft } from "@/data/goalPlan";
import { formatMinutes } from "@/data/time";
import { projectsQuery } from "@/data/projects";
import { goalHabits, goalLinks, habitGoalsAvailable } from "@/data/links";
import { habitKeys, habitLogsQuery, habitsQuery, setHabitGoal } from "@/data/habits";
import { todayISO } from "@/lib/date";
import { CountBar, GoalHabitsList, GoalLinksList } from "@/components/app/LinkedProgress";
import { usePreferences } from "@/hooks/usePreferences";
import { goalStatusLabel, goalStatusTone } from "@/lib/semantics";
import { SemanticBadge } from "@/components/app/SemanticBadge";
import { t } from "@/lib/i18n";

export const Route = createFileRoute("/_authenticated/goals")({
  head: () => ({
    meta: [
      { title: "Goals · Life OS" },
      { name: "description", content: "Set goals and track progress at your own pace." },
      { property: "og:title", content: "Goals · Life OS" },
      { property: "og:description", content: "Set goals and track progress at your own pace." },
    ],
  }),
  component: GoalsPage,
});

const emptyForm: GoalInput = {
  name: "",
  description: null,
  category: null,
  target_date: null,
  status: "not_started",
  progress: 0,
  icon: null,
  color: null,
};

function GoalsPage() {
  const queryClient = useQueryClient();
  const goals = useQuery(goalsQuery());
  const tasks = useQuery(tasksQuery());
  const projects = useQuery(projectsQuery());
  const habits = useQuery(habitsQuery());
  const habitLogs = useQuery(habitLogsQuery());
  const { fmtDate } = usePreferences();
  const today = todayISO();
  const [dialogOpen, setDialogOpen] = useState(false);
  const [editing, setEditing] = useState<Goal | null>(null);
  const [form, setForm] = useState<GoalInput>(emptyForm);
  const [toDelete, setToDelete] = useState<Goal | null>(null);
  const [tasksToo, setTasksToo] = useState(false);
  const [planning, setPlanning] = useState<Goal | null>(null);
  /** Habits ticked in the form as counting toward this goal. */
  const [linkedHabits, setLinkedHabits] = useState<string[]>([]);
  // Hidden until the database can store the link (habits.goal_id).
  const canLinkHabits = habitGoalsAvailable(habits.data ?? []);
  const activeHabits = (habits.data ?? []).filter((habit) => habit.active);

  const invalidate = () => queryClient.invalidateQueries({ queryKey: goalKeys.all });
  const onError = (e: unknown) =>
    toast.error(e instanceof Error ? e.message : "Something went wrong.");

  const save = useMutation({
    mutationFn: async () => {
      const goal = editing ? await updateGoal(editing.id, form) : await createGoal(form);
      if (canLinkHabits) {
        const goalId = editing?.id ?? (goal as unknown as Goal | null)?.id;
        if (!goalId) return goal;
        // Only the habits whose link changed are written.
        for (const habit of activeHabits) {
          const should = linkedHabits.includes(habit.id);
          const is = habit.goal_id === goalId;
          if (should !== is) await setHabitGoal(habit.id, should ? goalId : null);
        }
        void queryClient.invalidateQueries({ queryKey: habitKeys.all });
      }
      return goal;
    },
    onSuccess: () => {
      invalidate();
      setDialogOpen(false);
      toast.success(editing ? "Goal updated." : "Goal created.");
    },
    onError,
  });

  const setProgress = useMutation({
    mutationFn: ({ id, progress }: { id: string; progress: number }) =>
      updateGoal(id, { progress }),
    onSuccess: invalidate,
    onError,
  });

  const remove = useMutation({
    // `inside` travels with the call: closing the dialog resets the tick.
    mutationFn: async ({ id, inside: tasksInside }: { id: string; inside: boolean }) => {
      if (tasksInside) {
        const all = tasks.data ?? [];
        const inside = all.filter((task) => task.goal_id === id).map((task) => task.id);
        await deleteRows("tasks", withSteps(inside, all));
      }
      await deleteGoal(id);
    },
    onSettled: () => void queryClient.invalidateQueries({ queryKey: taskKeys.all }),
    onSuccess: () => {
      invalidate();
      setToDelete(null);
      setTasksToo(false);
      toast.success("Goal deleted.");
    },
    onError,
  });

  function openCreate() {
    setEditing(null);
    setForm(emptyForm);
    setLinkedHabits([]);
    setDialogOpen(true);
  }

  function openEdit(goal: Goal) {
    setEditing(goal);
    setForm({
      name: goal.name,
      description: goal.description,
      category: goal.category,
      target_date: goal.target_date,
      status: goal.status,
      progress: goal.progress,
      icon: goal.icon,
      color: goal.color,
    });
    setLinkedHabits(
      (habits.data ?? []).filter((habit) => habit.goal_id === goal.id).map((habit) => habit.id),
    );
    setDialogOpen(true);
  }

  return (
    <>
      <PageHeader
        title="Goals"
        description="Longer horizons, updated by hand when things move."
        actions={<Button onClick={openCreate}>{t("New goal")}</Button>}
      />

      {goals.isLoading ? (
        <LoadingState />
      ) : goals.error ? (
        <ErrorState error={goals.error} onRetry={() => goals.refetch()} />
      ) : (goals.data ?? []).length === 0 ? (
        <EmptyState
          title="No goals yet"
          description="A goal names what you are working towards, so the tasks under it have a point."
          action={<Button onClick={openCreate}>{t("New goal")}</Button>}
        />
      ) : (
        <ul className="space-y-3">
          {(goals.data ?? []).map((goal) => (
            <li key={goal.id} className="rounded-xl border border-border bg-card p-4">
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div className="flex min-w-0 flex-1 gap-3">
                  <EntityIcon icon={goal.icon} color={goal.color} />
                  <div className="min-w-0 flex-1">
                    <p className="truncate font-medium">{goal.name}</p>
                    {goal.description ? (
                      <p className="mt-1 max-w-2xl text-sm text-muted-foreground">
                        {t(goal.description)}
                      </p>
                    ) : null}
                    <div className="mt-3 flex flex-wrap items-center gap-2 text-xs text-muted-foreground">
                      <SemanticBadge tone={goalStatusTone(goal.status)}>
                        {goalStatusLabel(goal.status)}
                      </SemanticBadge>
                      {goal.category ? (
                        <SemanticBadge tone="neutral">{goal.category}</SemanticBadge>
                      ) : null}
                      <span>
                        {t("Target")} {fmtDate(goal.target_date)}
                      </span>
                    </div>
                    {(() => {
                      const links = goalLinks(tasks.data ?? [], projects.data ?? [], goal.id);
                      return (
                        <div className="mt-4 max-w-md space-y-3">
                          <CountBar count={links.tasks} label="linked tasks done" />
                          {(() => {
                            const left = workLeft(tasks.data ?? [], goal.id);
                            if (!left.open) return null;
                            return (
                              <p className="text-xs text-muted-foreground">
                                {[
                                  `${left.open} open`,
                                  left.minutes ? `${formatMinutes(left.minutes)} estimated` : null,
                                  left.untimed && left.minutes
                                    ? `${left.untimed} without a time`
                                    : null,
                                ]
                                  .filter(Boolean)
                                  .join(" · ")}
                              </p>
                            );
                          })()}
                          <GoalLinksList links={links} />
                          <GoalHabitsList
                            items={goalHabits(
                              habits.data ?? [],
                              habitLogs.data ?? [],
                              goal.id,
                              today,
                            )}
                          />
                        </div>
                      );
                    })()}
                    <div className="mt-4 max-w-md space-y-2">
                      <div className="flex items-center justify-between text-xs text-muted-foreground">
                        <span>{t("Your own estimate")}</span>
                        <span className="tabular-nums">{goal.progress}%</span>
                      </div>
                      <Progress value={goal.progress} />
                      <Slider
                        value={[goal.progress]}
                        max={100}
                        step={5}
                        aria-label={`Progress for ${goal.name}`}
                        onValueChange={([v]) =>
                          setProgress.mutate({ id: goal.id, progress: v ?? 0 })
                        }
                      />
                    </div>
                  </div>
                </div>
                <div className="flex gap-2">
                  <Button size="sm" variant="outline" onClick={() => setPlanning(goal)}>
                    Plan steps
                  </Button>
                  <Button size="sm" variant="ghost" onClick={() => openEdit(goal)}>
                    Edit
                  </Button>
                  <Button size="sm" variant="ghost" onClick={() => setToDelete(goal)}>
                    Delete
                  </Button>
                </div>
              </div>
            </li>
          ))}
        </ul>
      )}

      <GoalPlanDialog
        goal={planning}
        today={today}
        open={!!planning}
        onOpenChange={(open) => !open && setPlanning(null)}
      />

      <FormDialog
        open={dialogOpen}
        onOpenChange={setDialogOpen}
        title={editing ? "Edit goal" : "New goal"}
        pending={save.isPending}
        onSubmit={() => save.mutate()}
      >
        <div className="space-y-2">
          <Label htmlFor="goal-name">{t("Name")}</Label>
          <Input
            id="goal-name"
            required
            value={form.name}
            onChange={(e) => setForm({ ...form, name: e.target.value })}
          />
        </div>
        <EntityIdentityPicker
          value={{ icon: form.icon, color: form.color }}
          onChange={(identity) => setForm({ ...form, ...identity })}
        />
        <div className="space-y-2">
          <Label htmlFor="goal-description">{t("Description")}</Label>
          <Textarea
            id="goal-description"
            value={form.description ?? ""}
            onChange={(e) => setForm({ ...form, description: e.target.value || null })}
          />
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label htmlFor="goal-category">{t("Category")}</Label>
            <Input
              id="goal-category"
              value={form.category ?? ""}
              onChange={(e) => setForm({ ...form, category: e.target.value || null })}
            />
          </div>
          <div className="space-y-2">
            <Label htmlFor="goal-target">{t("Target date")}</Label>
            <DatePicker
              id="goal-target"
              value={form.target_date}
              onChange={(value) => setForm({ ...form, target_date: value || null })}
            />
          </div>
          <div className="space-y-2">
            <Label>{t("Status")}</Label>
            <Select
              value={form.status}
              onValueChange={(v) => setForm({ ...form, status: v as Goal["status"] })}
            >
              <SelectTrigger>
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                {GOAL_STATUSES.map((s) => (
                  <SelectItem key={s.value} value={s.value}>
                    {t(s.label)}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
          <div className="space-y-2">
            <Label htmlFor="goal-progress">{t("Progress (%)")}</Label>
            <Input
              id="goal-progress"
              type="number"
              min={0}
              max={100}
              value={form.progress}
              onChange={(e) =>
                setForm({
                  ...form,
                  progress: Math.min(100, Math.max(0, Number(e.target.value) || 0)),
                })
              }
            />
          </div>
        </div>
        {canLinkHabits && activeHabits.length ? (
          <fieldset className="space-y-2">
            <legend className="text-sm font-medium">{t("Habits that count toward it")}</legend>
            <div className="flex flex-wrap gap-1.5">
              {activeHabits.map((habit) => {
                const checked = linkedHabits.includes(habit.id);
                return (
                  <button
                    key={habit.id}
                    type="button"
                    role="checkbox"
                    aria-checked={checked}
                    onClick={() =>
                      setLinkedHabits((current) =>
                        checked ? current.filter((id) => id !== habit.id) : [...current, habit.id],
                      )
                    }
                    className={`min-h-11 rounded-full border px-3 text-sm transition-colors duration-150 ${checked ? "border-primary bg-primary text-primary-foreground" : "border-border hover:bg-accent"}`}
                  >
                    {habit.name}
                  </button>
                );
              })}
            </div>
            <p className="text-xs text-muted-foreground">
              {t("Their entries show on this goal. A habit counts toward one goal at a time.")}
            </p>
          </fieldset>
        ) : null}
      </FormDialog>

      <ConfirmDialog
        open={!!toDelete}
        onOpenChange={(open) => {
          if (open) return;
          setToDelete(null);
          setTasksToo(false);
        }}
        title="Delete this goal?"
        description={(() => {
          const linked = (tasks.data ?? []).filter((task) => task.goal_id === toDelete?.id).length;
          const habitCount = (habits.data ?? []).filter(
            (habit) => habit.goal_id === toDelete?.id,
          ).length;
          const parts = [
            linked ? `${linked} ${linked === 1 ? "task" : "tasks"}` : null,
            habitCount ? `${habitCount} ${habitCount === 1 ? "habit" : "habits"}` : null,
          ].filter(Boolean);
          return parts.length
            ? `${parts.join(" and ")} linked to this goal will stay, but no longer be linked to a goal.`
            : "This cannot be undone.";
        })()}
        option={
          (tasks.data ?? []).some((task) => task.goal_id === toDelete?.id)
            ? {
                label: t("Delete its tasks too"),
                checked: tasksToo,
                onChange: setTasksToo,
              }
            : undefined
        }
        onConfirm={() => toDelete && remove.mutate({ id: toDelete.id, inside: tasksToo })}
      />
    </>
  );
}

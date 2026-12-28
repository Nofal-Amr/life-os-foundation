import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { createFileRoute, useLocation } from "@tanstack/react-router";
import { ListChecks } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { toast } from "sonner";

import { DuplicateTasks } from "@/components/app/DuplicateTasks";
import { ConfirmDialog } from "@/components/app/ConfirmDialog";
import { DatePicker } from "@/components/app/DatePicker";
import { EntityIcon } from "@/components/app/EntityIdentity";
import { FormDialog } from "@/components/app/FormDialog";
import { MoreOptions } from "@/components/app/MoreOptions";
import { taskExtrasSet } from "@/data/formExtras";
import { PageHeader } from "@/components/app/PageHeader";
import { EmptyState, ErrorState, LoadingState } from "@/components/app/States";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { withSteps } from "@/data/duplicates";
import { deleteRows } from "@/data/planImport";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { Textarea } from "@/components/ui/textarea";
import { SemanticBadge } from "@/components/app/SemanticBadge";
import { capabilitiesQuery, capabilityKeys, createCapability } from "@/data/capabilities";
import { PRIORITIES, TASK_STATUSES } from "@/data/enums";
import { createEvidence, evidenceKeys } from "@/data/evidence";
import { createGoal, goalKeys, goalsQuery } from "@/data/goals";
import { createProject, projectKeys, projectsQuery } from "@/data/projects";
import {
  ESTIMATE_UNITS,
  completeTask,
  createStep,
  createTask,
  dateOrderProblem,
  deleteTask,
  estimateInUnit,
  estimateLabel,
  estimateToMinutes,
  filterTasks,
  reopenTask,
  stepProgress,
  stepsOf,
  taskKeys,
  tasksQuery,
  topLevelTasks,
  updateTask,
  type EstimateUnit,
  type Task,
  type TaskFilter,
  type TaskInput,
  TASK_REPEATS,
  type TaskRepeat,
  TASK_ENERGY,
  type TaskEnergy,
} from "@/data/tasks";
import { ListRow, RowCheck, RowList } from "@/components/app/ListRow";
import { StuckHelperDialog } from "@/components/app/StuckHelper";
import { stuckTasks } from "@/data/stuck";
import { TaskTimerButton, useTimer } from "@/components/app/Timer";
import { formatMinutes, minutesByTask, timeEntriesQuery } from "@/data/time";
import {
  GlanceSection,
  NotEnoughData,
  Ring,
  StatCard,
  WeeklyBars,
} from "@/components/app/StatCards";
import { TaskStepsEditor, minutesLabel, stepsLine } from "@/components/app/TaskSteps";
import { hasEnoughPoints, tasksCompletedPerWeek } from "@/data/stats";
import { usePreferences } from "@/hooks/usePreferences";
import { todayISO } from "@/lib/date";
import { PriorityBadge } from "@/components/app/PriorityBadge";
import { taskStatusLabel, taskStatusTone } from "@/lib/semantics";
import { getLang, t } from "@/lib/i18n";

export const Route = createFileRoute("/_authenticated/tasks")({
  head: () => ({
    meta: [
      { title: "Tasks · Life OS" },
      { name: "description", content: "Capture, filter and complete your tasks." },
      { property: "og:title", content: "Tasks · Life OS" },
      { property: "og:description", content: "Capture, filter and complete your tasks." },
    ],
  }),
  // ?filter=inbox etc. opens that list (the Week page's weekly reset links here).
  validateSearch: (search: Record<string, unknown>): { filter?: TaskFilter } => {
    const filter = search["filter"];
    return typeof filter === "string" &&
      ["now", "all", "today", "upcoming", "overdue", "inbox", "completed"].includes(filter)
      ? { filter: filter as TaskFilter }
      : {};
  },
  component: TasksPage,
});

const FILTERS: { value: TaskFilter; label: string }[] = [
  { value: "now", label: "Now" },
  { value: "upcoming", label: "Upcoming" },
  { value: "overdue", label: "Overdue" },
  { value: "inbox", label: "Unsorted" },
  { value: "completed", label: "Completed" },
  { value: "all", label: "All" },
];

const emptyForm: TaskInput = {
  title: "",
  description: null,
  status: "inbox",
  priority: "medium",
  due_date: null,
  start_date: null,
  max_date: null,
  project_id: null,
  capability_id: null,
  goal_id: null,
  estimated_minutes: null,
  estimate_unit: "minutes",
};

const NO_PROJECT = "none";
const NONE = "none";
const NEW_PROJECT = "new-project";
const NEW_CAPABILITY = "new-capability";
const NEW_GOAL = "new-goal";

function TasksPage() {
  const taskHash = useLocation({ select: (location) => location.hash });
  const navigate = Route.useNavigate();
  const queryClient = useQueryClient();
  const tasks = useQuery(tasksQuery());
  const timeEntries = useQuery(timeEntriesQuery());
  const tracked = minutesByTask(timeEntries.data ?? []);
  const projects = useQuery(projectsQuery());
  const capabilities = useQuery(capabilitiesQuery());
  const goals = useQuery(goalsQuery());
  const search = Route.useSearch();
  const [filter, setFilter] = useState<TaskFilter>(search.filter ?? "now");
  useEffect(() => {
    if (search.filter) setFilter(search.filter);
  }, [search.filter]);
  const [dialogOpen, setDialogOpen] = useState(false);
  const [editing, setEditing] = useState<Task | null>(null);
  const [form, setForm] = useState<TaskInput>(emptyForm);
  const [toDelete, setToDelete] = useState<Task | null>(null);
  /** Picking several tasks: the ticked ids, or null when not picking. */
  const [picked, setPicked] = useState<Set<string> | null>(null);
  const [confirmPicked, setConfirmPicked] = useState(false);
  const [shrinkTask, setShrinkTask] = useState<Task | null>(null);
  const [expanded, setExpanded] = useState<Record<string, boolean>>({});
  const [evidenceTask, setEvidenceTask] = useState<Task | null>(null);
  const [evidenceCapability, setEvidenceCapability] = useState<string | null>(null);
  const [evidenceNote, setEvidenceNote] = useState("");
  const [showNewProject, setShowNewProject] = useState(false);
  const [newProjectName, setNewProjectName] = useState("");
  const [showNewCapability, setShowNewCapability] = useState(false);
  const [newCapabilityName, setNewCapabilityName] = useState("");
  const [showNewGoal, setShowNewGoal] = useState(false);
  const [newGoalName, setNewGoalName] = useState("");
  const { fmtDate } = usePreferences();
  const loggedRef = useRef<string | null>(null);

  const invalidate = () => queryClient.invalidateQueries({ queryKey: taskKeys.all });
  const onError = (e: unknown) =>
    toast.error(e instanceof Error ? e.message : "Something went wrong.");

  const save = useMutation({
    mutationFn: async () => {
      const problem = dateOrderProblem(form);
      if (problem) throw new Error(problem);
      return editing ? updateTask(editing.id, form, editing) : createTask(form);
    },
    onSuccess: () => {
      invalidate();
      setDialogOpen(false);
      toast.success(editing ? "Task updated." : "Task created.");
    },
    onError,
  });

  const addProject = useMutation({
    mutationFn: () =>
      createProject({
        name: newProjectName.trim(),
        description: null,
        status: "planning",
        priority: "medium",
        start_date: null,
        due_date: null,
        icon: null,
        color: null,
      }),
    onSuccess: (project) => {
      if (!project) return;
      queryClient.setQueryData(projectKeys.all, (current: typeof projects.data) => [
        project,
        ...(current ?? []).filter((item) => item.id !== project.id),
      ]);
      queryClient.invalidateQueries({ queryKey: projectKeys.all });
      setForm((current) => ({ ...current, project_id: project.id }));
      setNewProjectName("");
      setShowNewProject(false);
      toast.success("Project created and selected.");
    },
    onError,
  });

  const addCapability = useMutation({
    mutationFn: () =>
      createCapability({
        name: newCapabilityName.trim(),
        description: null,
        icon: null,
        color: null,
      }),
    onSuccess: (capability) => {
      if (!capability) return;
      queryClient.setQueryData(capabilityKeys.all, (current: typeof capabilities.data) => [
        capability,
        ...(current ?? []).filter((item) => item.id !== capability.id),
      ]);
      queryClient.invalidateQueries({ queryKey: capabilityKeys.all });
      setForm((current) => ({ ...current, capability_id: capability.id }));
      setNewCapabilityName("");
      setShowNewCapability(false);
      toast.success("Capability created and selected.");
    },
    onError,
  });

  const addGoal = useMutation({
    mutationFn: () =>
      createGoal({
        name: newGoalName.trim(),
        description: null,
        category: null,
        target_date: null,
        status: "not_started",
        progress: 0,
        icon: null,
        color: null,
      }),
    onSuccess: (goal) => {
      if (!goal) return;
      queryClient.invalidateQueries({ queryKey: goalKeys.all });
      setForm((current) => ({ ...current, goal_id: (goal as { id: string }).id }));
      setNewGoalName("");
      setShowNewGoal(false);
      toast.success("Goal created and selected.");
    },
    onError,
  });

  /** Append-only evidence row for a completed task. Never blocks completion. */
  function logEvidence(task: Task, capability_id: string | null, note: string | null) {
    if (loggedRef.current === task.id) return;
    loggedRef.current = task.id;
    createEvidence({
      task_id: task.id,
      capability_id,
      project_id: task.project_id,
      goal_id: task.goal_id,
      note,
    })
      .then(() => queryClient.invalidateQueries({ queryKey: evidenceKeys.all }))
      .catch(onError);
  }

  const toggle = useMutation({
    mutationFn: ({ task, completed }: { task: Task; completed: boolean }) =>
      completed ? reopenTask(task.id) : completeTask(task.id),
    onSuccess: (_data, variables) => {
      invalidate();
      if (!variables.completed) {
        loggedRef.current = null;
        setEvidenceCapability(variables.task.capability_id);
        setEvidenceNote("");
        setEvidenceTask(variables.task);
      }
    },
    onError,
  });

  function closeEvidence(confirmed: boolean) {
    const task = evidenceTask;
    if (task) {
      logEvidence(
        task,
        confirmed ? evidenceCapability : task.capability_id,
        confirmed ? evidenceNote.trim() || null : null,
      );
    }
    setEvidenceTask(null);
  }

  const { running, start: startTimer, stop: stopTimer } = useTimer();

  /** A copy starts clean: no dates, no completion, no move history. */
  const duplicate = useMutation({
    mutationFn: async (task: Task) => {
      const copy = (await createTask({
        title: task.title,
        description: task.description,
        status: task.status === "completed" ? "todo" : task.status,
        priority: task.priority,
        due_date: null,
        start_date: null,
        max_date: null,
        project_id: task.project_id,
        capability_id: task.capability_id,
        goal_id: task.goal_id,
        estimated_minutes: task.estimated_minutes,
        estimate_unit: (task.estimate_unit as EstimateUnit | null) ?? "minutes",
      })) as unknown as Task;
      const steps = stepsOf(tasks.data ?? [], task.id);
      for (const [index, step] of steps.entries()) {
        await createStep({
          parent_task_id: copy.id,
          title: step.title,
          estimated_minutes: step.estimated_minutes,
          position: index,
          project_id: copy.project_id,
        });
      }
      return copy;
    },
    onSuccess: (copy) => {
      invalidate();
      openEdit(copy);
      toast.success("Copied. Set its dates now if you like.");
    },
    onError,
  });

  const remove = useMutation({
    mutationFn: (id: string) => deleteTask(id),
    onSuccess: () => {
      invalidate();
      setToDelete(null);
      toast.success("Task deleted.");
    },
    onError,
  });

  const removePicked = useMutation({
    mutationFn: async (ids: string[]) => {
      await deleteRows("tasks", withSteps(ids, tasks.data ?? []));
      return ids.length;
    },
    onSuccess: (count) => {
      setPicked(null);
      toast.success(`${t("Tasks deleted")}: ${count}`);
    },
    onSettled: () => void invalidate(),
    onError,
  });

  function togglePicked(id: string) {
    setPicked((now) => {
      const next = new Set(now ?? []);
      if (!next.delete(id)) next.add(id);
      return next;
    });
  }

  function openCreate() {
    setEditing(null);
    setForm(emptyForm);
    setShowNewProject(false);
    setShowNewCapability(false);
    setDialogOpen(true);
  }

  function openEdit(task: Task) {
    setEditing(task);
    setForm({
      title: task.title,
      description: task.description,
      status: task.status,
      priority: task.priority,
      due_date: task.due_date,
      project_id: task.project_id,
      capability_id: task.capability_id,
      goal_id: task.goal_id,
      estimated_minutes: task.estimated_minutes,
      estimate_unit: (task.estimate_unit as EstimateUnit | null) ?? "minutes",
      start_date: task.start_date,
      max_date: task.max_date,
      due_time: task.due_time ? task.due_time.slice(0, 5) : null,
      repeat: (task.repeat as TaskRepeat | null) ?? null,
      energy: (task.energy as TaskEnergy | null) ?? null,
    });
    setShowNewProject(false);
    setShowNewCapability(false);
    setDialogOpen(true);
  }

  useEffect(() => {
    if (!taskHash || !tasks.data) return;
    const selectedTask = tasks.data.find((task) => task.id === taskHash);
    if (selectedTask) openEdit(selectedTask);
    navigate({ hash: "", replace: true });
  }, [navigate, taskHash, tasks.data]);

  const allTasks = tasks.data ?? [];
  const stuckDays = new Map(
    stuckTasks(allTasks, todayISO()).map((item) => [item.task.id, item.days]),
  );
  const visible = filterTasks(topLevelTasks(allTasks), filter);
  // Only what this filter shows can be picked, so nothing hidden is deleted.
  const pickedIds = picked ? visible.filter((task) => picked.has(task.id)).map((x) => x.id) : [];
  const weekly = tasksCompletedPerWeek(allTasks);
  const weeklyTotal = weekly.reduce((sum, week) => sum + week.total, 0);
  const projectName = (id: string | null) => (projects.data ?? []).find((p) => p.id === id)?.name;

  return (
    <>
      <PageHeader
        title="Tasks"
        description="One list, filtered by when it matters."
        actions={<Button onClick={openCreate}>{t("New task")}</Button>}
      />

      <DuplicateTasks />

      <Tabs value={filter} onValueChange={(v) => setFilter(v as TaskFilter)} className="mb-6">
        <TabsList className="flex-wrap">
          {FILTERS.map((f) => (
            <TabsTrigger key={f.value} value={f.value}>
              {t(f.label)}
            </TabsTrigger>
          ))}
        </TabsList>
      </Tabs>

      {picked ? (
        <div className="sticky top-16 z-10 mb-3 flex flex-wrap items-center gap-2 rounded-xl border border-border bg-card p-2">
          <span className="px-2 text-sm" aria-live="polite">
            {t("Selected")}: {pickedIds.length}
          </span>
          <Button
            type="button"
            size="sm"
            variant="ghost"
            onClick={() =>
              setPicked(
                pickedIds.length === visible.length
                  ? new Set()
                  : new Set(visible.map((task) => task.id)),
              )
            }
          >
            {pickedIds.length === visible.length && visible.length
              ? t("Select none")
              : t("Select all")}
          </Button>
          <span className="ms-auto flex gap-2">
            <Button type="button" size="sm" variant="outline" onClick={() => setPicked(null)}>
              {t("Cancel")}
            </Button>
            <Button
              type="button"
              size="sm"
              variant="destructive"
              disabled={!pickedIds.length || removePicked.isPending}
              onClick={() => setConfirmPicked(true)}
            >
              {t("Delete")}
            </Button>
          </span>
        </div>
      ) : visible.length > 1 ? (
        <div className="mb-1 flex justify-end">
          <Button type="button" size="sm" variant="ghost" onClick={() => setPicked(new Set())}>
            {t("Select tasks")}
          </Button>
        </div>
      ) : null}

      {tasks.isLoading ? (
        <LoadingState />
      ) : tasks.error ? (
        <ErrorState error={tasks.error} onRetry={() => tasks.refetch()} />
      ) : visible.length === 0 ? (
        <EmptyState
          title="Nothing here"
          description="Tasks are the single next things you owe yourself. Write one down so it is not held in your head."
          action={<Button onClick={openCreate}>{t("New task")}</Button>}
        />
      ) : (
        <RowList>
          {visible.map((task) => {
            const completed = task.status === "completed";
            const steps = stepsOf(allTasks, task.id);
            const progress = stepProgress(steps);
            const isExpanded = Boolean(expanded[task.id]);
            const timing = running?.task_id === task.id;
            const project = task.project_id
              ? (projects.data ?? []).find((item) => item.id === task.project_id)
              : undefined;
            const stuck = !completed && stuckDays.has(task.id);
            const moved = (task.postponed_count ?? 0) >= 3;
            return (
              <ListRow
                key={task.id}
                muted={completed}
                title={
                  <span className={`min-w-0 ${completed ? "line-through" : ""}`}>{task.title}</span>
                }
                openLabel={picked ? `Select ${task.title}` : `Open ${task.title}`}
                onOpen={() => (picked ? togglePicked(task.id) : openEdit(task))}
                leading={
                  picked ? (
                    <label className="grid size-11 cursor-pointer place-items-center">
                      <input
                        type="checkbox"
                        className="size-4 accent-primary"
                        aria-label={`Select ${task.title}`}
                        checked={picked.has(task.id)}
                        onChange={() => togglePicked(task.id)}
                      />
                    </label>
                  ) : (
                    <RowCheck
                      done={completed}
                      disabled={toggle.isPending}
                      label={completed ? `Reopen ${task.title}` : `Complete ${task.title}`}
                      onToggle={() => toggle.mutate({ task, completed })}
                    />
                  )
                }
                trailing={timing ? <TaskTimerButton task={task} /> : undefined}
                meta={
                  <>
                    {task.status !== "todo" && !completed ? (
                      <SemanticBadge tone={taskStatusTone(task.status)}>
                        {taskStatusLabel(task.status)}
                      </SemanticBadge>
                    ) : null}
                    <PriorityBadge priority={task.priority} />
                    {task.due_date ? (
                      <span>
                        {!completed && task.due_date < todayISO() ? "From " : ""}
                        {fmtDate(task.due_date)}
                        {task.due_time ? ` · ${task.due_time.slice(0, 5)}` : ""}
                      </span>
                    ) : null}
                    {task.repeat ? (
                      <span>
                        {TASK_REPEATS.find((option) => option.value === task.repeat)?.label}
                      </span>
                    ) : null}
                    {project ? (
                      <span className="inline-flex min-w-0 items-center gap-1.5">
                        <EntityIcon
                          icon={project.icon}
                          color={project.color}
                          containerClassName="size-4 rounded"
                          className="size-2.5"
                        />
                        <span className="truncate">{project.name}</span>
                      </span>
                    ) : null}
                    {task.estimated_minutes ? <span>{estimateLabel(task)}</span> : null}
                    {tracked.get(task.id) ? (
                      <span className="tabular-nums">
                        {formatMinutes(tracked.get(task.id)!)} tracked
                      </span>
                    ) : null}
                    {stuck ? (
                      <span>
                        {t("Waiting")} {stuckDays.get(task.id)} days
                      </span>
                    ) : null}
                    {moved ? (
                      <span>
                        {t("Moved")} {task.postponed_count} times
                        {task.original_due_date ? ` since ${fmtDate(task.original_due_date)}` : ""}
                      </span>
                    ) : null}
                  </>
                }
                actions={[
                  ...(completed
                    ? []
                    : [
                        {
                          label: timing ? "Stop timer" : "Start timer",
                          onSelect: () =>
                            timing && running
                              ? stopTimer.mutate(running)
                              : startTimer.mutate({
                                  activity_id: null,
                                  task_id: task.id,
                                  label: task.title,
                                }),
                        },
                        { label: "This feels hard", onSelect: () => setShrinkTask(task) },
                      ]),
                  {
                    label: "Duplicate",
                    disabled: duplicate.isPending,
                    onSelect: () => duplicate.mutate(task),
                  },
                  { label: "Delete", destructive: true, onSelect: () => setToDelete(task) },
                ]}
              >
                {steps.length ? (
                  <>
                    <Button
                      type="button"
                      size="sm"
                      variant="ghost"
                      className="-ml-2 h-11 px-2 text-xs text-muted-foreground"
                      aria-expanded={isExpanded}
                      onClick={() =>
                        setExpanded((current) => ({ ...current, [task.id]: !current[task.id] }))
                      }
                    >
                      <Ring
                        done={progress.done}
                        total={progress.total}
                        tone={4}
                        size={20}
                        stroke={4}
                        label={`${progress.done} of ${progress.total} steps done`}
                      />
                      <span className="ml-2">
                        {stepsLine(progress.done, progress.total)} ·{" "}
                        {isExpanded ? "Hide steps" : "Show steps"}
                      </span>
                    </Button>
                    {isExpanded ? (
                      <ul className="divide-y divide-border border-t border-border">
                        {steps.map((step) => {
                          const stepDone = step.status === "completed";
                          return (
                            <li key={step.id} className="flex min-w-0 items-center gap-1">
                              <RowCheck
                                done={stepDone}
                                label={stepDone ? `Reopen ${step.title}` : `Done: ${step.title}`}
                                onToggle={() => toggle.mutate({ task: step, completed: stepDone })}
                              />
                              <span
                                className={`min-w-0 truncate text-sm ${stepDone ? "text-muted-foreground line-through" : "text-foreground"}`}
                              >
                                {step.title}
                                {step.estimated_minutes ? (
                                  <span className="ml-1 text-xs text-muted-foreground">
                                    {minutesLabel(step.estimated_minutes)}
                                  </span>
                                ) : null}
                              </span>
                            </li>
                          );
                        })}
                      </ul>
                    ) : null}
                  </>
                ) : null}
              </ListRow>
            );
          })}
        </RowList>
      )}

      {tasks.isLoading || tasks.error ? null : (
        <GlanceSection>
          {hasEnoughPoints(weekly) ? (
            <WeeklyBars
              title={t("Tasks completed per week")}
              icon={ListChecks}
              badge={getLang() === "ar" ? "٨ أسابيع" : "8 weeks"}
              rows={weekly}
              series={[{ key: "total", label: t("Tasks completed"), total: weeklyTotal }]}
              formatValue={(value) => String(Math.round(value))}
              hero={{
                value: String(weeklyTotal),
                caption:
                  getLang() === "ar"
                    ? "مهمة مكتملة في آخر ٨ أسابيع"
                    : "completed in the last 8 weeks",
              }}
              summary={
                getLang() === "ar"
                  ? "لا يشمل عدد المهام الخطوات الفرعية."
                  : "Steps are not counted."
              }
            />
          ) : (
            <StatCard title={t("Tasks completed per week")} icon={ListChecks}>
              <NotEnoughData hint={t("Complete tasks in at least two different weeks.")} />
            </StatCard>
          )}
        </GlanceSection>
      )}

      <FormDialog
        open={dialogOpen}
        onOpenChange={setDialogOpen}
        title={editing ? "Edit task" : "New task"}
        pending={save.isPending}
        onSubmit={() => save.mutate()}
      >
        <div className="space-y-2">
          <Label htmlFor="title">{t("Title")}</Label>
          <Input
            id="title"
            required
            value={form.title}
            onChange={(e) => setForm({ ...form, title: e.target.value })}
          />
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <div className="space-y-2">
            <Label htmlFor="task-due">{t("Due date")}</Label>
            <DatePicker
              id="task-due"
              value={form.due_date}
              onChange={(value) => setForm({ ...form, due_date: value || null })}
            />
          </div>
          <div className="space-y-2">
            <Label>{t("Project")}</Label>
            <Select
              value={form.project_id ?? NO_PROJECT}
              onValueChange={(v) => {
                if (v === NEW_PROJECT) {
                  setShowNewProject(true);
                  return;
                }
                setShowNewProject(false);
                setForm({ ...form, project_id: v === NO_PROJECT ? null : v });
              }}
            >
              <SelectTrigger>
                <SelectValue placeholder="No project" />
              </SelectTrigger>
              <SelectContent>
                <SelectItem value={NEW_PROJECT}>{t("+ New project")}</SelectItem>
                <SelectItem value={NO_PROJECT}>{t("No project")}</SelectItem>
                {(projects.data ?? []).map((p) => (
                  <SelectItem key={p.id} value={p.id}>
                    <span className="flex items-center gap-2">
                      <EntityIcon
                        icon={p.icon}
                        color={p.color}
                        containerClassName="size-5 rounded"
                        className="size-3"
                      />
                      {t(p.name)}
                    </span>
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
            {showNewProject ? (
              <div className="flex gap-2">
                <Input
                  aria-label="New project name"
                  placeholder="Project name"
                  value={newProjectName}
                  onChange={(event) => setNewProjectName(event.target.value)}
                  onKeyDown={(event) => {
                    if (event.key === "Enter") {
                      event.preventDefault();
                      if (newProjectName.trim()) addProject.mutate();
                    }
                  }}
                />
                <Button
                  type="button"
                  size="sm"
                  disabled={!newProjectName.trim() || addProject.isPending}
                  onClick={() => addProject.mutate()}
                >
                  Add
                </Button>
              </div>
            ) : null}
          </div>
        </div>
        {dateOrderProblem(form) ? (
          <p className="text-sm text-destructive" role="alert">
            {dateOrderProblem(form)}
          </p>
        ) : null}
        <MoreOptions
          defaultOpen={Boolean(editing) && taskExtrasSet(form) > 0}
          setCount={taskExtrasSet(form)}
        >
          <div className="space-y-2">
            <Label htmlFor="task-description">{t("Description")}</Label>
            <Textarea
              id="task-description"
              value={form.description ?? ""}
              onChange={(e) => setForm({ ...form, description: e.target.value || null })}
            />
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            <div className="space-y-2">
              <Label>{t("Status")}</Label>
              <Select
                value={form.status}
                onValueChange={(v) => setForm({ ...form, status: v as Task["status"] })}
              >
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {TASK_STATUSES.map((s) => (
                    <SelectItem key={s.value} value={s.value}>
                      {t(s.label)}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>
            <div className="space-y-2">
              <Label>{t("Priority")}</Label>
              <Select
                value={form.priority}
                onValueChange={(v) => setForm({ ...form, priority: v as Task["priority"] })}
              >
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {PRIORITIES.map((p) => (
                    <SelectItem key={p.value} value={p.value}>
                      {t(p.label)}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>
            <div className="space-y-2">
              <Label htmlFor="task-start">{t("Start date (optional)")}</Label>
              <DatePicker
                id="task-start"
                value={form.start_date ?? null}
                onChange={(value) => setForm({ ...form, start_date: value || null })}
              />
            </div>
            <div className="space-y-2">
              <Label htmlFor="task-time">{t("Time (optional)")}</Label>
              <Input
                id="task-time"
                type="time"
                className="h-12 tabular-nums"
                value={form.due_time ?? ""}
                onChange={(event) => setForm({ ...form, due_time: event.target.value || null })}
              />
              <p className="text-xs text-muted-foreground">
                {t("The Android app reminds you at this time.")}
              </p>
            </div>
            <div className="space-y-2">
              <Label>{t("Energy it needs")}</Label>
              <div
                className="flex flex-wrap gap-1.5"
                role="radiogroup"
                aria-label="Energy it needs"
              >
                {TASK_ENERGY.map((option) => (
                  <button
                    key={option.value}
                    type="button"
                    role="radio"
                    aria-checked={form.energy === option.value}
                    title={option.hint}
                    onClick={() =>
                      setForm({
                        ...form,
                        energy: form.energy === option.value ? null : option.value,
                      })
                    }
                    className={`min-h-9 rounded-full border px-3 text-sm transition-colors ${form.energy === option.value ? "border-transparent bg-primary text-primary-foreground" : "border-border text-muted-foreground hover:bg-accent"}`}
                  >
                    {t(option.label)}
                  </button>
                ))}
              </div>
              <p className="text-xs text-muted-foreground">
                {t("Optional. On a low day, Today puts low-energy tasks first.")}
              </p>
            </div>
            <div className="space-y-2">
              <Label>{t("Repeat")}</Label>
              <Select
                value={form.repeat ?? "none"}
                onValueChange={(value) =>
                  setForm({ ...form, repeat: value === "none" ? null : (value as TaskRepeat) })
                }
              >
                <SelectTrigger className="h-12">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="none">{t("Doesn't repeat")}</SelectItem>
                  {TASK_REPEATS.map((option) => (
                    <SelectItem key={option.value} value={option.value}>
                      {t(option.label)}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
              {form.repeat ? (
                <p className="text-xs text-muted-foreground">
                  {t("When you tick it off, the next one appears on its next date.")}
                </p>
              ) : null}
            </div>
            <div className="space-y-2">
              <Label htmlFor="task-max">{t("Max date (optional)")}</Label>
              <DatePicker
                id="task-max"
                value={form.max_date ?? null}
                onChange={(value) => setForm({ ...form, max_date: value || null })}
              />
              <p className="text-xs text-muted-foreground">{t("The date this cannot pass.")}</p>
            </div>
            <div className="space-y-2">
              <Label htmlFor="task-estimate">{t("Estimate (optional)")}</Label>
              <div className="flex gap-2">
                <Input
                  id="task-estimate"
                  type="number"
                  min={1}
                  inputMode="numeric"
                  className="w-24 tabular-nums"
                  value={estimateInUnit(form.estimated_minutes, form.estimate_unit) ?? ""}
                  onChange={(event) =>
                    setForm({
                      ...form,
                      estimated_minutes: estimateToMinutes(
                        event.target.value ? Number(event.target.value) : null,
                        form.estimate_unit ?? "minutes",
                      ),
                    })
                  }
                />
                <Select
                  value={form.estimate_unit ?? "minutes"}
                  onValueChange={(value) => {
                    const unit = value as EstimateUnit;
                    const shown = estimateInUnit(form.estimated_minutes, form.estimate_unit);
                    setForm({
                      ...form,
                      estimate_unit: unit,
                      estimated_minutes: estimateToMinutes(shown, unit),
                    });
                  }}
                >
                  <SelectTrigger className="flex-1" aria-label="Estimate unit">
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent>
                    {ESTIMATE_UNITS.map((unit) => (
                      <SelectItem key={unit.value} value={unit.value}>
                        {t(unit.label)}
                      </SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
            </div>
            <div className="space-y-2">
              <Label>{t("Capability (optional)")}</Label>
              <Select
                value={form.capability_id ?? NONE}
                onValueChange={(v) => {
                  if (v === NEW_CAPABILITY) {
                    setShowNewCapability(true);
                    return;
                  }
                  setShowNewCapability(false);
                  setForm({ ...form, capability_id: v === NONE ? null : v });
                }}
              >
                <SelectTrigger>
                  <SelectValue placeholder="No capability" />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value={NEW_CAPABILITY}>{t("+ New capability")}</SelectItem>
                  <SelectItem value={NONE}>{t("No capability")}</SelectItem>
                  {(capabilities.data ?? []).map((c) => (
                    <SelectItem key={c.id} value={c.id}>
                      <span className="flex items-center gap-2">
                        <EntityIcon
                          icon={c.icon}
                          color={c.color}
                          containerClassName="size-5 rounded"
                          className="size-3"
                        />
                        {t(c.name)}
                      </span>
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
              {showNewCapability ? (
                <div className="flex gap-2">
                  <Input
                    aria-label="New capability name"
                    placeholder="Capability name"
                    value={newCapabilityName}
                    onChange={(event) => setNewCapabilityName(event.target.value)}
                    onKeyDown={(event) => {
                      if (event.key === "Enter") {
                        event.preventDefault();
                        if (newCapabilityName.trim()) addCapability.mutate();
                      }
                    }}
                  />
                  <Button
                    type="button"
                    size="sm"
                    disabled={!newCapabilityName.trim() || addCapability.isPending}
                    onClick={() => addCapability.mutate()}
                  >
                    Add
                  </Button>
                </div>
              ) : null}
            </div>
            <div className="space-y-2">
              <Label>{t("Goal (optional)")}</Label>
              <Select
                value={form.goal_id ?? NONE}
                onValueChange={(v) => {
                  if (v === NEW_GOAL) {
                    setShowNewGoal(true);
                    return;
                  }
                  setShowNewGoal(false);
                  setForm({ ...form, goal_id: v === NONE ? null : v });
                }}
              >
                <SelectTrigger>
                  <SelectValue placeholder="No goal" />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value={NEW_GOAL}>{t("+ New goal")}</SelectItem>
                  <SelectItem value={NONE}>{t("No goal")}</SelectItem>
                  {(goals.data ?? []).map((g) => (
                    <SelectItem key={g.id} value={g.id}>
                      <span className="flex items-center gap-2">
                        <EntityIcon
                          icon={g.icon}
                          color={g.color}
                          containerClassName="size-5 rounded"
                          className="size-3"
                        />
                        {t(g.name)}
                      </span>
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
              {showNewGoal ? (
                <div className="flex gap-2">
                  <Input
                    aria-label="New goal name"
                    placeholder="Goal name"
                    value={newGoalName}
                    onChange={(event) => setNewGoalName(event.target.value)}
                    onKeyDown={(event) => {
                      if (event.key === "Enter") {
                        event.preventDefault();
                        if (newGoalName.trim()) addGoal.mutate();
                      }
                    }}
                  />
                  <Button
                    type="button"
                    size="sm"
                    disabled={!newGoalName.trim() || addGoal.isPending}
                    onClick={() => addGoal.mutate()}
                  >
                    Add
                  </Button>
                </div>
              ) : null}
            </div>
          </div>
        </MoreOptions>
        {editing && editing.parent_task_id ? null : editing ? (
          <div className="border-t border-border pt-4">
            <TaskStepsEditor parent={editing} />
          </div>
        ) : (
          <p className="text-xs text-muted-foreground">
            {t("Save the task first, then add steps to it.")}
          </p>
        )}
      </FormDialog>

      <FormDialog
        open={!!evidenceTask}
        onOpenChange={(open) => !open && closeEvidence(false)}
        title="What did this build? (optional)"
        description="Link this completed task to a capability. You can skip this."
        submitLabel="Save evidence"
        onSubmit={() => closeEvidence(true)}
      >
        <div className="space-y-2">
          <Label>{t("Capability")}</Label>
          <Select
            value={evidenceCapability ?? NONE}
            onValueChange={(v) => setEvidenceCapability(v === NONE ? null : v)}
          >
            <SelectTrigger>
              <SelectValue placeholder="No capability" />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value={NONE}>{t("No capability")}</SelectItem>
              {(capabilities.data ?? []).map((c) => (
                <SelectItem key={c.id} value={c.id}>
                  {t(c.name)}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
        </div>
        <div className="space-y-2">
          <Label htmlFor="evidence-note">{t("Note")}</Label>
          <Textarea
            id="evidence-note"
            value={evidenceNote}
            onChange={(e) => setEvidenceNote(e.target.value)}
          />
        </div>
      </FormDialog>

      <ConfirmDialog
        open={!!toDelete}
        onOpenChange={(open) => !open && setToDelete(null)}
        title="Delete this task?"
        onConfirm={() => toDelete && remove.mutate(toDelete.id)}
      />

      <ConfirmDialog
        open={confirmPicked}
        onOpenChange={setConfirmPicked}
        title={`${t("Delete the selected tasks?")} (${pickedIds.length})`}
        description={t("Their steps go too. This can't be undone.")}
        onConfirm={() => removePicked.mutate(pickedIds)}
      />

      <StuckHelperDialog
        task={shrinkTask}
        existingSteps={shrinkTask ? stepsOf(allTasks, shrinkTask.id).length : 0}
        open={!!shrinkTask}
        onOpenChange={(open) => !open && setShrinkTask(null)}
      />
    </>
  );
}

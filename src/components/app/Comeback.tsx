import { useMutation, useQueryClient } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { Check } from "lucide-react";
import { useState } from "react";
import { toast } from "sonner";

import { TaskTimerButton } from "@/components/app/Timer";
import { Button } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { setAside, undoSetAside, type SmallStep } from "@/data/comeback";
import { estimateLabel, taskKeys, type Task } from "@/data/tasks";
import { usePreferences } from "@/hooks/usePreferences";
import { todayISO } from "@/lib/date";
import { t } from "@/lib/i18n";
import { toError } from "@/lib/supabase-helpers";

/**
 * Today after days away: one small thing to start with. The older tasks are
 * one line to the side, never a list to face first.
 */
export function Comeback({
  steps,
  older,
  dueToday,
  doneToday,
  finishing,
  onDone,
  onHard,
  onClose,
}: {
  steps: SmallStep[];
  older: Task[];
  dueToday: number;
  doneToday: number;
  finishing: boolean;
  onDone: (id: string) => void;
  onHard: (task: Task) => void;
  onClose: () => void;
}) {
  const [skipped, setSkipped] = useState<Set<string>>(new Set());
  const [more, setMore] = useState(false);
  const [sorting, setSorting] = useState(false);

  const step = steps.find((item) => !skipped.has(item.parent.id)) ?? steps[0];
  const resting = doneToday > 0 && !more;

  const another = () => {
    if (!step) return;
    // After the last one, start again from the first.
    const next = new Set(skipped).add(step.parent.id);
    setSkipped(steps.every((item) => next.has(item.parent.id)) ? new Set() : next);
  };

  return (
    <section className="min-w-0" aria-label={t("Welcome back")}>
      <Card className="system-card min-w-0 border-primary/30">
        <CardContent className="p-5 sm:p-6">
          <h2 className="text-lg font-semibold tracking-[-0.01em]">{t("Welcome back")}</h2>
          {resting || !step ? (
            <>
              <p className="mt-2 text-base">
                {resting
                  ? t("That's one done. Stopping here is fine.")
                  : t("Nothing needs starting right now.")}
              </p>
              {resting && step ? (
                <Button
                  type="button"
                  variant="outline"
                  className="mt-4 h-11"
                  onClick={() => setMore(true)}
                >
                  {t("One more small thing")}
                </Button>
              ) : null}
            </>
          ) : (
            <>
              <p className="mt-1 text-sm text-muted-foreground">
                {t("No need to catch up. Start with one small thing.")}
              </p>
              <div
                key={step.item.id}
                className="mt-5 animate-in fade-in slide-in-from-bottom-2 duration-300 ease-out"
              >
                {step.item.id !== step.parent.id ? (
                  <p className="truncate text-xs text-muted-foreground">{step.parent.title}</p>
                ) : null}
                <p className="mt-1 break-words text-xl font-semibold sm:text-3xl">
                  {step.item.title}
                  {step.item.estimated_minutes ? (
                    <span className="ms-2 text-base font-normal text-muted-foreground">
                      · {estimateLabel(step.item)}
                    </span>
                  ) : null}
                </p>
                <div className="mt-4 flex flex-wrap items-center gap-2">
                  <Button
                    type="button"
                    size="lg"
                    className="min-w-32"
                    disabled={finishing}
                    onClick={() => {
                      setMore(false);
                      onDone(step.item.id);
                    }}
                  >
                    <Check className="size-4" /> {t("Done")}
                  </Button>
                  <TaskTimerButton task={step.item} />
                  {steps.length > 1 ? (
                    <Button type="button" variant="ghost" className="h-10" onClick={another}>
                      {t("Something else")}
                    </Button>
                  ) : null}
                  <Button
                    type="button"
                    variant="ghost"
                    className="h-10"
                    onClick={() => onHard(step.parent)}
                  >
                    {t("This feels hard")}
                  </Button>
                </div>
              </div>
            </>
          )}
        </CardContent>
      </Card>

      <div className="mt-4 space-y-1 text-sm text-muted-foreground">
        {dueToday ? (
          <p>
            <Link
              to="/tasks"
              search={{ filter: "today" }}
              className="inline-flex min-h-11 items-center underline"
            >
              {`${t("Dated today")}: ${dueToday}`}
            </Link>
          </p>
        ) : null}
        {older.length ? (
          <p>{`${t("Older tasks")}: ${older.length}. ${t("They stay where they are until you want them.")}`}</p>
        ) : null}
        <div className="flex flex-wrap gap-2 pt-2">
          {older.length ? (
            <Button
              type="button"
              variant="outline"
              className="h-11"
              onClick={() => setSorting(true)}
            >
              {t("Clear the old dates")}
            </Button>
          ) : null}
          <Button type="button" variant="ghost" className="h-11" onClick={onClose}>
            {t("Show my whole Today")}
          </Button>
        </div>
      </div>

      <SetAsideDialog
        tasks={older.filter((task) => resting || task.id !== step?.parent.id)}
        open={sorting}
        onOpenChange={setSorting}
      />
    </section>
  );
}

/** The older tasks in a list: ticked ones lose their old date, with undo. */
function SetAsideDialog({
  tasks,
  open,
  onOpenChange,
}: {
  tasks: Task[];
  open: boolean;
  onOpenChange: (open: boolean) => void;
}) {
  const queryClient = useQueryClient();
  const { fmtShortDate } = usePreferences();
  // Urgent and high ones start unticked: their date may still matter.
  const [flipped, setFlipped] = useState<Set<string>>(new Set());
  const ticked = (task: Task) =>
    (task.priority !== "critical" && task.priority !== "high") !== flipped.has(task.id);
  const chosen = tasks.filter(ticked);

  const refresh = () => void queryClient.invalidateQueries({ queryKey: taskKeys.all });
  const onError = (error: unknown) => {
    refresh();
    toast.error(toError(error).message);
  };
  const undo = useMutation({ mutationFn: undoSetAside, onSuccess: refresh, onError });
  const clear = useMutation({
    mutationFn: () => setAside(chosen, todayISO()),
    onSuccess: (previous) => {
      refresh();
      onOpenChange(false);
      setFlipped(new Set());
      toast.success(`${t("Old dates cleared")}: ${previous.length}`, {
        action: { label: t("Undo"), onClick: () => undo.mutate(previous) },
      });
    },
    onError,
  });

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="flex max-h-[85vh] flex-col sm:max-w-md">
        <DialogHeader>
          <DialogTitle>{t("Clear the old dates")}</DialogTitle>
          <DialogDescription>
            {t(
              "The tasks stay in Tasks, under All, without a date. Repeating ones go to their next turn. Urgent and high ones start unticked.",
            )}
          </DialogDescription>
        </DialogHeader>
        <ul className="min-h-0 flex-1 overflow-y-auto">
          {tasks.map((task) => (
            <li key={task.id}>
              <label className="flex min-h-11 cursor-pointer items-center gap-3 py-1.5">
                <input
                  type="checkbox"
                  className="size-5 shrink-0 accent-primary"
                  checked={ticked(task)}
                  onChange={() =>
                    setFlipped((current) => {
                      const next = new Set(current);
                      if (!next.delete(task.id)) next.add(task.id);
                      return next;
                    })
                  }
                />
                <span className="min-w-0 flex-1">
                  <span className="block break-words text-sm">{task.title}</span>
                  <span className="text-xs text-muted-foreground">
                    {task.due_date ? `${t("Dated")} ${fmtShortDate(task.due_date)}` : ""}
                  </span>
                </span>
              </label>
            </li>
          ))}
        </ul>
        <DialogFooter>
          <Button
            type="button"
            className="h-11 w-full"
            disabled={!chosen.length || clear.isPending}
            onClick={() => clear.mutate()}
          >
            {`${t("Clear the old dates")} (${chosen.length})`}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

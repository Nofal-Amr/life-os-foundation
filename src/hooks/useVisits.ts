import { useEffect } from "react";

import { recordVisit } from "@/data/comeback";
import { todayISO } from "@/lib/date";

/** Notes each day Life OS is opened, on any page, also when it was left open. */
export function useVisits() {
  useEffect(() => {
    const note = () => {
      if (document.visibilityState === "visible") recordVisit(todayISO());
    };
    note();
    document.addEventListener("visibilitychange", note);
    return () => document.removeEventListener("visibilitychange", note);
  }, []);
}

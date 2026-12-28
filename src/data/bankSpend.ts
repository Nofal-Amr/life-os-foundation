import type { Account, TransactionInput } from "./finance";
import type { PendingSpend } from "@/lib/native";
import { format } from "@/lib/dates";

type Destination = Pick<Account, "id" | "active" | "type" | "currency">;

export function bankAccount(accounts: Destination[], chosen: string | null) {
  // A disabled or missing explicit destination must never redirect a payment.
  return accounts.find((a) => a.active && (chosen ? a.id === chosen : a.type !== "credit"));
}

export function bankExpense(
  spend: PendingSpend,
  account: Destination | undefined,
  currency: string | null,
): (TransactionInput & { id: string }) | null {
  if (!account?.active || !spend.id || !Number.isFinite(spend.amount) || spend.amount <= 0)
    return null;
  const unit = (account.currency || currency)?.trim().toUpperCase();
  if (!unit || unit !== spend.currency.trim().toUpperCase()) return null;
  return {
    id: spend.id,
    account_id: account.id,
    category_id: null,
    amount: -spend.amount,
    kind: "expense",
    description: spend.merchant || spend.source || "Card payment",
    date: format(new Date(spend.at), "yyyy-MM-dd"),
    occurred_time: format(new Date(spend.at), "HH:mm"),
  };
}

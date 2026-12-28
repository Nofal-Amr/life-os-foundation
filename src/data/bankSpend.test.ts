import { describe, expect, it, vi } from "vitest";
import { recordBankExpense } from "./finance";
import { readFileSync } from "node:fs";
import { bankAccount, bankExpense } from "./bankSpend";

const spend = {
  id: "example",
  amount: 10,
  currency: "USD",
  merchant: "Test",
  source: "Test",
  at: 1700000000000,
  status: "log" as const,
};
const account = { id: "wallet", currency: "EGP", type: "cash" as const, active: true };

describe("bank notifications", () => {
  it("does not redirect from a missing or inactive account", () => {
    expect(bankAccount([account], "gone")).toBeUndefined();
    expect(bankAccount([account, { ...account, id: "old", active: false }], "old")).toBeUndefined();
    expect(bankAccount([account], null)).toBe(account);
  });
  it("does not convert by relabelling the amount", () => {
    expect(bankExpense(spend, account, "USD")).toBeNull();
    expect(bankExpense(spend, { ...account, currency: null }, null)).toBeNull();
    expect(bankExpense(spend, { ...account, currency: null }, "EGP")).toBeNull();
  });
  it("uses the same transaction id after a lost acknowledgement", () => {
    const usd = { ...account, currency: "USD" };
    for (const status of ["new", "log"] as const)
      expect(bankExpense({ ...spend, status }, usd, "EGP")).toMatchObject({
        id: spend.id,
        amount: -10,
        account_id: "wallet",
      });
  });
  it("preserves older entries when prepending to the Android inbox", () => {
    const source = readFileSync("mobile/android/src/app/lifeos/SpendingStore.java", "utf8");
    expect(source).toContain("for (int i = 0; i < list.length(); i++) next.put(list.get(i));");
  });
});

const { upsert } = vi.hoisted(() => ({ upsert: vi.fn() }));
vi.mock("@/integrations/supabase/client", () => ({
  supabase: {
    auth: { getSession: async () => ({ data: { session: { user: { id: "owner" } } } }) },
    from: () => ({ upsert }),
  },
}));

it("retries without overwriting and reports a rejected write", async () => {
  const row = bankExpense(spend, { ...account, currency: "USD" }, "EGP")!;
  upsert
    .mockResolvedValueOnce({ error: { message: "rejected" } })
    .mockResolvedValue({ error: null, data: null });
  await expect(recordBankExpense(row)).rejects.toThrow();
  await recordBankExpense(row);
  await recordBankExpense(row);
  expect(upsert).toHaveBeenCalledTimes(3);
  for (const call of upsert.mock.calls)
    expect(call).toEqual([
      { ...row, user_id: "owner" },
      { onConflict: "id", ignoreDuplicates: true },
    ]);
});

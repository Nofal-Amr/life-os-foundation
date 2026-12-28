import { test, expect } from "@playwright/test";

for (const lang of ["en", "ar"]) {
  test(`tasks first and localised capture in demo (${lang})`, async ({ page }, info) => {
    const ar = lang === "ar";
    if (info.project.name === "phone") await page.setViewportSize({ width: 375, height: 812 });
    await page.addInitScript((language) => {
      localStorage.setItem("lifeos:demo", "1");
      localStorage.setItem("life-os-lang", language);
    }, lang);
    await page.goto("/tasks");
    const now = page.getByRole("tab", { name: ar ? "الآن" : "Now", exact: true });
    await expect(now).toBeInViewport();
    const chart = page
      .getByText(ar ? "المهام المكتملة أسبوعيًا" : "Tasks completed per week", { exact: true })
      .first();
    await expect(chart).toBeVisible();
    expect((await now.boundingBox())!.y).toBeLessThan((await chart.boundingBox())!.y);
    await page.goto("/dashboard?quick=capture");
    await expect(
      page.getByRole("textbox", { name: ar ? "تسجيل سريع" : "Quick capture" }),
    ).toBeVisible();
    for (const name of ar ? ["مصروف", "مهمة", "صلاة"] : ["Spending", "Task", "Prayer"]) {
      await expect(page.getByRole("button", { name, exact: true })).toBeVisible();
    }
  });
}

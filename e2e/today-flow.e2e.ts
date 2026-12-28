import { test, expect } from "@playwright/test";

for (const lang of ["ar", "en"]) {
  test("Today actions and capture " + lang, async ({ page }, info) => {
    const ar = lang === "ar";
    if (info.project.name === "phone") await page.setViewportSize({ width: 375, height: 812 });
    await page.addInitScript((lang) => {
      localStorage.setItem("lifeos:demo", "1");
      localStorage.setItem("life-os-lang", lang);
    }, lang);
    await page.goto("/dashboard");
    const focus = page.getByRole("button", { name: ar ? "تركيز" : "Focus", exact: true });
    await expect(focus).toBeInViewport();
    await expect(page.getByText(/open tasks are past their date|Moved 3 times/)).not.toBeVisible();
    await expect(page.locator("#today-log")).toBeInViewport();
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(
      true,
    );
    await focus.click();
    await expect(page.getByRole("dialog")).toBeVisible();
    await page.keyboard.press("Escape");
    await page
      .getByRole("button", { name: ar ? "تسجيل سريع" : "Quick capture", exact: true })
      .click();
    const box = page.getByRole("textbox", { name: ar ? "تسجيل سريع" : "Quick capture" });
    await box.fill("صرفت ٥٠ مواصلات");
    await expect(page.getByRole("dialog").getByText(/EGP.*50/)).toBeVisible();
    await page.keyboard.press("Escape");
    await page
      .locator("summary")
      .filter({ hasText: ar ? "المزيد" : "More about today" })
      .first()
      .click();
    await expect(page.getByText(ar ? /مهام فات موعدها/ : /Past due/).first()).toBeVisible();
  });
}

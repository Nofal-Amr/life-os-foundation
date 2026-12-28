import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

/** Committed files matching the given paths or patterns. */
function tracked(...paths: string[]): string[] {
  return execFileSync("git", ["ls-files", "--", ...paths], { encoding: "utf8" })
    .split("\n")
    .filter(Boolean);
}

// Audit finding S13: hook scripts that ran a third-party program on every agent edit, and a
// compiled binary, were committed by accident. These keep them from coming back.
describe("repository hygiene", () => {
  it("has no committed agent hooks", () => {
    expect(tracked(".claude/settings.local.json", ".codex")).toEqual([]);
  });

  it("has no committed third-party agent skills", () => {
    // The owner's own working rules (plain Markdown, no scripts) are the one exception.
    const own = (file: string) =>
      file.startsWith(".claude/skills/life-os/") && file.endsWith(".md");
    expect(
      tracked(".agents", ".claude/skills", "skills-lock.json").filter((file) => !own(file)),
    ).toEqual([]);
    expect(tracked(".claude/agents").filter((file) => file.includes("impeccable"))).toEqual([]);
  });

  it("has no committed executables", () => {
    expect(tracked("*.exe", "*.dll", "*.so", "*.dylib")).toEqual([]);
  });

  // On 5 Dec 2026 another project's app.js, sw.js and package.json were uploaded over this one's
  // root, and every deploy failed until they were removed.
  it("has no other project's files at the root", () => {
    expect(tracked("app.js", "sw.js")).toEqual([]);
    const { scripts } = JSON.parse(readFileSync("package.json", "utf8")) as {
      scripts: Record<string, string>;
    };
    expect(scripts["build"]).toContain("vite build");
  });
});

import { Link, useRouterState } from "@tanstack/react-router";
import { DemoBanner } from "@/components/app/DemoBanner";
import { LogOut, Moon, Plus, Search, Sun } from "lucide-react";
import { SyncIndicator } from "./SyncIndicator";
import { MigrationNotice } from "./MigrationNotice";
import { TimerBar, useTimer } from "./Timer";
import { QuickAdd } from "./QuickAdd";
import { useReminderSync } from "./PrayerReminders";
import { useSpendingInbox } from "@/components/app/SpendingInbox";
import { useTodayWidgetSync } from "@/components/app/TodayWidgetSync";
import { KeyboardShortcuts, pressAdd } from "@/components/app/Shortcuts";
import { trackScreen } from "@/lib/analytics";
import { useCallback, useEffect, useState, type ReactNode } from "react";

import { BottomNav, SidebarNav } from "@/components/app/Navigation";
import { ConnectShortcut } from "@/components/app/ConnectShortcut";
import { SectionTabs } from "@/components/app/SectionTabs";
import { UniversalSearch, useSearchShortcut } from "@/components/app/UniversalSearch";
import { UserAvatar, useDisplayName } from "@/components/app/UserAvatar";
import { Button } from "@/components/ui/button";
import { useAuth, useSignOut } from "@/hooks/useAuth";
import { useTheme } from "@/hooks/useTheme";
import { useVisits } from "@/hooks/useVisits";
import { t } from "@/lib/i18n";

function Brand() {
  return (
    <Link to="/dashboard" className="block px-3 py-1">
      <span className="text-sm font-semibold tracking-tight text-foreground">{t("Life OS")}</span>
      <span className="mt-0.5 block text-xs text-muted-foreground">
        {t("Personal operating system")}
      </span>
    </Link>
  );
}

export function AppLayout({ children }: { children: ReactNode }) {
  const signOut = useSignOut();
  const { user } = useAuth();
  const { displayName } = useDisplayName();
  const { theme, toggleTheme } = useTheme();
  useReminderSync();
  useSpendingInbox();
  useTodayWidgetSync();
  useVisits();
  const pathname = useRouterState({ select: (state) => state.location.pathname });
  useEffect(() => trackScreen(pathname), [pathname]);
  const [searchOpen, setSearchOpen] = useState(false);
  const openSearch = useCallback(() => setSearchOpen(true), []);
  useSearchShortcut(openSearch);

  return (
    <div className="min-h-screen bg-background">
      <aside className="fixed inset-y-0 left-0 hidden w-60 min-w-0 flex-col justify-between overflow-y-auto border-r border-border bg-sidebar px-3 py-6 md:flex">
        <div className="space-y-6">
          <Brand />
          <button
            type="button"
            onClick={openSearch}
            className="flex h-10 w-full items-center gap-2 rounded-lg border border-border bg-background px-3 text-sm text-muted-foreground transition-colors hover:text-foreground"
          >
            <Search className="size-4" aria-hidden="true" />
            {t("Search")}
            <kbd className="ml-auto rounded border border-border px-1.5 text-[0.6875rem]">
              Ctrl K
            </kbd>
          </button>
          <Button className="-mt-4 h-10 w-full justify-start" onClick={() => pressAdd(pathname)}>
            <Plus className="size-4" aria-hidden="true" />
            {pathname.startsWith("/notes") ? "New note" : "Add"}
            <kbd className="ml-auto rounded border border-primary-foreground/30 px-1.5 text-[0.6875rem]">
              C
            </kbd>
          </Button>
          <SidebarNav />
        </div>
        <div className="space-y-2 px-1">
          <SyncIndicator />
          <Link
            to="/settings"
            className="flex items-center gap-2 rounded-lg px-1 py-2 hover:bg-accent"
          >
            <UserAvatar size="sm" />
            <div className="min-w-0">
              <p className="truncate text-xs font-medium text-foreground">{displayName}</p>
              <p className="truncate text-xs text-muted-foreground">{user?.email}</p>
            </div>
          </Link>
          <Button variant="ghost" size="sm" className="w-full justify-start" onClick={toggleTheme}>
            {theme === "dark" ? (
              <Sun className="size-4" aria-hidden="true" />
            ) : (
              <Moon className="size-4" aria-hidden="true" />
            )}
            {theme === "dark" ? "Light theme" : "Dark theme"}
          </Button>
          <Button variant="ghost" size="sm" className="w-full justify-start" onClick={signOut}>
            <LogOut className="size-4" aria-hidden="true" />
            {t("Sign out")}
          </Button>
        </div>
      </aside>

      <DemoBanner />

      {/* Phones: one menu, under "More" in the bottom bar. The header only orients. */}
      <header className="sticky top-0 z-30 flex items-center justify-between gap-3 border-b border-border bg-background/90 px-4 pb-2 pt-[max(0.5rem,env(safe-area-inset-top))] backdrop-blur-md md:hidden">
        {/* The chip sits beside the link, not in it, so tapping it never navigates. */}
        <div className="flex min-w-0 flex-col items-start py-1">
          <Link to="/dashboard" className="truncate text-sm font-semibold tracking-tight">
            {t("Life OS")}
          </Link>
          <SyncIndicator />
        </div>
        <div className="flex items-center">
          <Button variant="ghost" size="icon" aria-label="Search" onClick={openSearch}>
            <Search className="size-5" />
          </Button>
          <Button
            variant="ghost"
            size="icon"
            aria-label={theme === "dark" ? "Switch to light theme" : "Switch to dark theme"}
            onClick={toggleTheme}
          >
            {theme === "dark" ? <Sun className="size-5" /> : <Moon className="size-5" />}
          </Button>
          {/* Life Connect, one tap away (phone app only, once it's set up). */}
          <ConnectShortcut />
          {/* Your picture opens Profile & Settings, as in most phone apps. */}
          <Link
            to="/settings"
            aria-label="Profile and settings"
            className="ml-1 flex size-10 items-center justify-center rounded-full transition-transform duration-150 ease-out active:scale-95"
          >
            <UserAvatar size="sm" />
          </Link>
        </div>
      </header>

      <main className="min-w-0 overflow-x-clip px-4 pb-[calc(max(0.75rem,env(safe-area-inset-bottom))+var(--bottom-nav-height)+1.5rem)] pt-4 md:ml-60 md:px-6 md:pb-12 md:pt-8 lg:px-10">
        <div className="mx-auto w-full min-w-0 max-w-6xl">
          <MigrationNotice />
          <TimerBar />
          <SectionTabs />
          {/* Keyed by page, so each page eases in instead of snapping. */}
          <div
            key={pathname}
            className="animate-in fade-in slide-in-from-bottom-1 duration-200 ease-out"
          >
            {children}
            <TimerSpacer />
          </div>
        </div>
      </main>

      <QuickAdd />
      <KeyboardShortcuts />
      <UniversalSearch open={searchOpen} onOpenChange={setSearchOpen} />

      <BottomNav />
    </div>
  );
}

/** Room at the bottom of a page while the timer bar is showing (phones). */
function TimerSpacer() {
  const { running } = useTimer();
  return running ? <div className="h-20 md:hidden" aria-hidden="true" /> : null;
}

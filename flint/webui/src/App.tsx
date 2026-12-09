import React, { useEffect, useState } from "react";
import { Button, Spinner } from "@heroui/react";
import { Boxes, Play, Settings2, Square, Terminal } from "lucide-react";
import {
  DEFAULT_STATE,
  type FlintState,
  sendAction,
} from "./bridge";
import { FlintLogo } from "./components/FlintLogo";
import { ModelsView } from "./components/ModelsView";
import { AgentsView } from "./components/AgentsView";
import { SettingsView } from "./components/SettingsView";

type Section = "models" | "agents" | "settings";

const NAV_ITEMS: { id: Section; label: string; icon: React.FC<{ className?: string }> }[] = [
  { id: "models", label: "Models", icon: Boxes },
  { id: "agents", label: "Agents", icon: Terminal },
  { id: "settings", label: "Settings", icon: Settings2 },
];

export function App() {
  const [state, setState] = useState<FlintState>(DEFAULT_STATE);
  const [section, setSection] = useState<Section>("models");

  // Subscribe to Swift state pushes
  useEffect(() => {
    window.__FLINT_STATE__ = (next: FlintState) => {
      setState(next);
    };
    sendAction({ type: "ready" });
    return () => {
      delete window.__FLINT_STATE__;
    };
  }, []);

  // Sync light / dark / system class on <html>
  useEffect(() => {
    const root = document.documentElement;
    const apply = (dark: boolean) => {
      root.classList.toggle("dark", dark);
      root.dataset.theme = dark ? "dark" : "light";
    };

    if (state.appearance === "dark") {
      apply(true);
      return;
    }
    if (state.appearance === "light") {
      apply(false);
      return;
    }
    const mq = window.matchMedia("(prefers-color-scheme: dark)");
    apply(mq.matches);
    const listener = (e: MediaQueryListEvent) => apply(e.matches);
    mq.addEventListener("change", listener);
    return () => mq.removeEventListener("change", listener);
  }, [state.appearance]);

  const isRunning = state.serverStatus === "running";
  const isStarting = state.serverStatus === "starting";
  const isActive = isRunning || isStarting;
  const displayTps = state.isGenerating
    ? state.liveTps
    : state.sessionTps > 0
    ? state.sessionTps
    : state.liveTps;

  const statusDotClass =
    state.serverStatus === "running"
      ? state.isGenerating
        ? "bg-accent"
        : "bg-success"
      : state.serverStatus === "starting"
      ? "bg-accent"
      : state.serverStatus === "error"
      ? "bg-danger"
      : "bg-muted/45";

  const statusText =
    state.serverStatus === "running"
      ? state.isGenerating
        ? "Generating"
        : "Running"
      : state.serverStatus === "starting"
      ? "Starting…"
      : state.serverStatus === "error"
      ? "Error"
      : "Offline";

  const handleTitlebarMouseDown = (e: React.MouseEvent) => {
    if (e.button === 0) {
      sendAction({ type: "startWindowDrag" });
    }
  };

  return (
    <div className="relative flex h-screen w-screen overflow-hidden bg-background text-foreground">
      {/* Native window drag strip across top edge */}
      <div
        onMouseDown={handleTitlebarMouseDown}
        className="fixed inset-x-0 top-0 z-20 h-9 cursor-default"
        aria-hidden="true"
      />

      {/* Left Sidebar */}
      <aside
        className="flex w-[212px] shrink-0 flex-col justify-between border-r border-separator px-3 pb-3 pt-11"
        style={{ background: "var(--sidebar-bg)" }}
      >
        <div>
          {/* Brand mark */}
          <div className="mb-5 flex items-center gap-2.5 px-2">
            <FlintLogo size={19} raysLit={isActive} className="text-foreground" />
            <span className="text-[14px] font-semibold tracking-[-0.015em] text-foreground">
              Flint
            </span>
          </div>

          {/* Primary Navigation */}
          <nav className="flex flex-col gap-0.5" aria-label="Primary">
            {NAV_ITEMS.map(({ id, label, icon: Icon }) => {
              const active = section === id;
              return (
                <button
                  key={id}
                  type="button"
                  onClick={() => setSection(id)}
                  className={`flex h-8 w-full items-center gap-2.5 rounded-lg px-2.5 text-[13px] font-medium transition-colors ${
                    active
                      ? "bg-surface-secondary text-foreground"
                      : "text-muted hover:bg-surface-secondary/50 hover:text-foreground"
                  }`}
                >
                  <Icon
                    className={`size-4 ${active ? "text-foreground" : "text-muted"}`}
                  />
                  <span>{label}</span>
                </button>
              );
            })}
          </nav>
        </div>

        {/* Bottom Engine Dock */}
        <div className="flex flex-col gap-2.5 rounded-xl border border-border bg-surface p-3">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-1.5">
              <span className={`size-1.5 rounded-full ${statusDotClass}`} />
              <span className="text-[11.5px] font-medium text-foreground">
                {statusText}
              </span>
            </div>
            {isRunning && (
              <button
                type="button"
                onClick={() =>
                  sendAction({
                    type: "copyText",
                    text: state.baseURL,
                    label: "Copied endpoint",
                  })
                }
                title={`Copy ${state.baseURL}`}
                className="font-mono-data text-[11px] text-muted transition-colors hover:text-foreground"
              >
                :{state.port}
              </button>
            )}
          </div>

          <div className="flex items-baseline justify-between gap-2">
            <span className="truncate text-xs text-muted">
              {state.selectedModelName}
            </span>
            {isRunning && displayTps > 0.1 && (
              <span className="shrink-0 font-mono-data text-[11.5px] font-medium text-accent">
                {displayTps.toFixed(1)} t/s
              </span>
            )}
          </div>

          {state.serverError && state.serverStatus === "error" && (
            <p className="line-clamp-2 text-[11px] leading-snug text-danger">
              {state.serverError}
            </p>
          )}

          <Button
            size="sm"
            variant={isActive ? "secondary" : "primary"}
            fullWidth
            className="h-8 gap-1.5 rounded-lg text-xs font-medium"
            onPress={() => sendAction({ type: "toggleServer" })}
          >
            {isStarting ? (
              <Spinner size="sm" color="current" className="size-3.5" />
            ) : isActive ? (
              <Square className="size-3 fill-current" />
            ) : (
              <Play className="size-3 fill-current" />
            )}
            {isStarting ? "Starting" : isActive ? "Stop" : "Start"}
          </Button>
        </div>
      </aside>

      {/* Main Content */}
      <main className="flex-1 overflow-y-auto px-8 pb-6 pt-11">
        {section === "models" && <ModelsView state={state} />}
        {section === "agents" && <AgentsView state={state} />}
        {section === "settings" && <SettingsView state={state} />}
      </main>

      {/* Subtle Toast */}
      {state.toastMessage && (
        <div
          role="status"
          className="pointer-events-none fixed bottom-4 right-5 z-30 rounded-lg border border-border bg-overlay px-3 py-1.5 text-xs font-medium text-foreground shadow-lg"
        >
          {state.toastMessage}
        </div>
      )}
    </div>
  );
}

export default App;

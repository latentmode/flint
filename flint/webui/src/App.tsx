import React, { useEffect, useState } from "react";
import { Button, Card, Spinner, Tooltip } from "@heroui/react";
import { Boxes, Settings2, Terminal } from "lucide-react";
import { DEFAULT_STATE, type FlintState, sendAction } from "./bridge";
import { FlintLogo } from "./components/FlintLogo";
import { ModelsView } from "./components/ModelsView";
import { AgentsView } from "./components/AgentsView";
import { SettingsView } from "./components/SettingsView";

type Section = "models" | "agents" | "settings";

const NAV_ITEMS: {
  id: Section;
  label: string;
  icon: React.FC<{ className?: string }>;
}[] = [
  { id: "models", label: "Models", icon: Boxes },
  { id: "agents", label: "Agents", icon: Terminal },
  { id: "settings", label: "Settings", icon: Settings2 },
];

const MiniSparkline: React.FC<{ values: number[] }> = ({ values }) => {
  if (values.length < 2) return null;
  const w = 52;
  const h = 20;
  const minV = Math.min(...values) * 0.88;
  const maxV = Math.max(...values, minV + 1);
  const span = maxV - minV;

  const pts = values.map((v, i) => {
    const x = (i / (values.length - 1)) * w;
    const y = h - ((v - minV) / span) * (h - 4) - 2;
    return `${x.toFixed(1)},${y.toFixed(1)}`;
  });

  const area = `0,${h} ${pts.join(" ")} ${w},${h}`;

  return (
    <svg
      width={w}
      height={h}
      viewBox={`0 0 ${w} ${h}`}
      className="shrink-0 overflow-visible"
      aria-hidden="true"
    >
      <defs>
        <linearGradient id="flint-spark-fill" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="var(--accent)" stopOpacity="0.28" />
          <stop offset="100%" stopColor="var(--accent)" stopOpacity="0" />
        </linearGradient>
      </defs>
      <polygon points={area} fill="url(#flint-spark-fill)" />
      <polyline
        points={pts.join(" ")}
        fill="none"
        stroke="var(--accent)"
        strokeWidth="1.5"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
};

export function App() {
  const [state, setState] = useState<FlintState>(DEFAULT_STATE);
  const [section, setSection] = useState<Section>("models");

  useEffect(() => {
    window.__FLINT_STATE__ = (next: FlintState) => {
      setState(next);
    };
    sendAction({ type: "ready" });
    return () => {
      delete window.__FLINT_STATE__;
    };
  }, []);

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
      ? "Starting"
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

      {/* Sidebar: matches page background with subtle dividing edge */}
      <aside className="flex w-[220px] shrink-0 flex-col justify-between border-r border-separator bg-background px-3.5 pb-4 pt-11">
        <div className="flex flex-col gap-6">
          {/* App Branding */}
          <div className="flex items-center gap-2.5 px-2">
            <FlintLogo size={20} raysLit={isActive} className="text-foreground" />
            <span className="text-[15px] font-semibold tracking-[-0.02em] text-foreground">
              Flint
            </span>
          </div>

          {/* Primary Navigation — static hover, elevated surface active state */}
          <nav className="flex flex-col gap-1" aria-label="Primary">
            {NAV_ITEMS.map(({ id, label, icon: Icon }) => {
              const active = section === id;
              return (
                <button
                  key={id}
                  type="button"
                  onClick={() => setSection(id)}
                  className={`flex h-9 w-full cursor-[var(--cursor-interactive)] items-center gap-2.5 rounded-lg px-2.5 text-[13.5px] font-medium ${
                    active
                      ? "bg-surface text-foreground shadow-[var(--surface-shadow)]"
                      : "text-muted hover:bg-default/55 hover:text-foreground"
                  }`}
                >
                  <Icon
                    className={`size-4 shrink-0 ${
                      active ? "text-foreground" : "text-muted"
                    }`}
                  />
                  <span>{label}</span>
                </button>
              );
            })}
          </nav>
        </div>

        {/* Bottom Engine Dock (separated by spacing, never a divider) */}
        <Card className="gap-3 p-3.5">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <span className={`size-2 shrink-0 rounded-full ${statusDotClass}`} />
              <span className="text-xs font-medium text-foreground">
                {statusText}
              </span>
            </div>
            {isRunning && (
              <Tooltip delay={200}>
                <button
                  type="button"
                  onClick={() =>
                    sendAction({
                      type: "copyText",
                      text: state.baseURL,
                      label: "Copied endpoint",
                    })
                  }
                  className="cursor-[var(--cursor-interactive)] rounded px-1 py-0.5 font-mono-data text-[11px] text-muted hover:bg-default/60 hover:text-foreground"
                >
                  :{state.port}
                </button>
                <Tooltip.Content>Copy {state.baseURL}</Tooltip.Content>
              </Tooltip>
            )}
          </div>

          {/* Optically aligned metric + opposite-end sparkline when running */}
          {isRunning && displayTps > 0.1 && (
            <div className="flex items-center justify-between gap-2">
              <div className="flex items-center gap-1.5">
                <span className="font-mono-data text-[22px] font-semibold leading-none tracking-[-0.02em] text-foreground">
                  {displayTps.toFixed(1)}
                </span>
                <span className="translate-y-[1px] text-[11px] font-medium text-muted">
                  tok/s
                </span>
              </div>
              <MiniSparkline values={state.tpsHistory} />
            </div>
          )}

          <div className="truncate text-xs text-muted">
            {state.selectedModelName}
          </div>

          {state.serverError && state.serverStatus === "error" && (
            <p className="line-clamp-2 text-[11px] leading-snug text-danger">
              {state.serverError}
            </p>
          )}

          <Button
            size="sm"
            variant={isActive ? "outline" : "primary"}
            fullWidth
            onPress={() => sendAction({ type: "toggleServer" })}
          >
            {isStarting && <Spinner size="sm" color="current" />}
            {isStarting ? "Starting" : isActive ? "Stop" : "Start"}
          </Button>
        </Card>
      </aside>

      {/* Main Content Area — generous pt-10 breathing room, stable scrollbar gutter */}
      <main className="flex-1 overflow-y-auto px-8 pb-8 pt-10 [scrollbar-gutter:stable]">
        {section === "models" && <ModelsView state={state} />}
        {section === "agents" && <AgentsView state={state} />}
        {section === "settings" && <SettingsView state={state} />}
      </main>

      {/* Floating Toast — centered relative to main content area */}
      {state.toastMessage && (
        <div
          role="status"
          className="pointer-events-none fixed bottom-5 left-[calc(50%+110px)] z-30 -translate-x-1/2 rounded-full bg-overlay px-3.5 py-1.5 text-xs font-medium text-foreground shadow-[var(--overlay-shadow)]"
        >
          {state.toastMessage}
        </div>
      )}
    </div>
  );
}

export default App;

import React, { useEffect, useState } from "react";
import { Cube, Gear, Play, Stop, Terminal } from "@gravity-ui/icons";
import { Button, Chip, Separator, Spinner, Tooltip } from "@heroui/react";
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
  { id: "models", label: "Models", icon: Cube },
  { id: "agents", label: "Agents", icon: Terminal },
  { id: "settings", label: "Settings", icon: Gear },
];

const MiniSparkline: React.FC<{ values: number[] }> = ({ values }) => {
  if (values.length < 2) return null;
  const w = 48;
  const h = 18;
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
        <linearGradient id="flint-spark-accent" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="var(--accent)" stopOpacity="0.28" />
          <stop offset="100%" stopColor="var(--accent)" stopOpacity="0" />
        </linearGradient>
      </defs>
      <polygon points={area} fill="url(#flint-spark-accent)" />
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
      : "bg-muted";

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
    <div className="bg-background text-foreground relative flex h-screen w-screen overflow-hidden">
      {/* Native window drag strip across top edge */}
      <div
        onMouseDown={handleTitlebarMouseDown}
        className="fixed inset-x-0 top-0 z-20 h-9 cursor-default"
        aria-hidden="true"
      />

      {/* Sidebar — faithful HeroUI Pro Sidebar geometry, radii, spacing & edge outline */}
      <aside className="flint-sidebar bg-background flex h-full w-[240px] shrink-0 flex-col">
        {/* Header (clears macOS traffic lights cleanly) */}
        <div className="flex flex-col gap-2 px-4 pt-10 pb-2">
          <div className="flex items-center gap-3 px-1 py-1">
            <div className="bg-surface shadow-surface flex size-9 shrink-0 items-center justify-center rounded-xl">
              <FlintLogo size={20} raysLit={isActive} className="text-foreground" />
            </div>
            <div className="flex min-w-0 flex-col">
              <span className="text-foreground text-sm leading-tight font-medium">
                Flint
              </span>
              <span className="text-muted truncate text-xs leading-tight font-medium">
                {isRunning ? `127.0.0.1:${state.port}` : statusText}
              </span>
            </div>
          </div>
        </div>

        {/* Navigation Content */}
        <div className="flex min-h-0 flex-1 flex-col gap-1 overflow-y-auto px-3 pt-1">
          <nav className="flex flex-col gap-0.5" aria-label="Primary">
            {NAV_ITEMS.map(({ id, label, icon: Icon }) => {
              const isCurrent = section === id;
              const badgeCount =
                id === "models" && state.installedModels.length > 0
                  ? state.installedModels.length
                  : null;
              return (
                <button
                  key={id}
                  type="button"
                  aria-current={isCurrent ? "page" : undefined}
                  onClick={() => setSection(id)}
                  className={`flex min-h-9 w-full cursor-[var(--cursor-interactive)] items-center gap-3 rounded-2xl px-2 py-1.5 text-left text-sm outline-none ${
                    isCurrent ? "bg-default" : "hover:bg-default"
                  }`}
                >
                  <span
                    className={`flex size-5 shrink-0 items-center justify-center ${
                      isCurrent ? "text-foreground" : "text-muted"
                    }`}
                  >
                    <Icon className="size-4" />
                  </span>
                  <span
                    className={`text-foreground min-w-0 flex-1 truncate ${
                      isCurrent ? "font-medium" : "font-normal"
                    }`}
                  >
                    {label}
                  </span>
                  {badgeCount !== null && (
                    <Chip size="sm" variant="soft">
                      {badgeCount}
                    </Chip>
                  )}
                </button>
              );
            })}
          </nav>

          <Separator className="my-2" />

          {/* Runtime group (mirrors HeroUI Pro Sidebar Labels group) */}
          <div className="flex flex-col gap-1">
            <span className="text-muted px-2 py-1.5 text-xs font-medium select-none">
              Runtime
            </span>
            <div className="flex flex-col gap-0.5 px-2 py-1">
              <div className="flex min-h-8 items-center justify-between gap-2 px-2 text-sm">
                <div className="flex items-center gap-2">
                  <span
                    className={`size-2 shrink-0 rounded-full ${statusDotClass}`}
                  />
                  <span className="text-foreground">{statusText}</span>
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
                      className="text-muted hover:text-foreground font-mono-data cursor-[var(--cursor-interactive)] text-xs"
                    >
                      :{state.port}
                    </button>
                    <Tooltip.Content>Copy {state.baseURL}</Tooltip.Content>
                  </Tooltip>
                )}
              </div>

              {isRunning && displayTps > 0.1 && (
                <div className="flex min-h-8 items-center justify-between gap-2 px-2">
                  <div className="flex items-baseline gap-1">
                    <span className="text-foreground font-mono-data text-sm font-semibold">
                      {displayTps.toFixed(1)}
                    </span>
                    <span className="text-muted text-xs">tok/s</span>
                  </div>
                  <MiniSparkline values={state.tpsHistory} />
                </div>
              )}

              <div className="text-muted truncate px-2 py-1 text-xs">
                {state.selectedModelName}
              </div>

              {state.serverError && state.serverStatus === "error" && (
                <p className="text-danger line-clamp-2 px-2 py-1 text-xs leading-snug">
                  {state.serverError}
                </p>
              )}
            </div>
          </div>
        </div>

        {/* Footer CTA (mirrors HeroUI Pro EmailSidebar footer button) */}
        <div className="flex flex-col gap-1 px-3 pt-2 pb-4">
          <div className="px-2 pb-1">
            <Button
              fullWidth
              size="sm"
              variant={isActive ? "tertiary" : "primary"}
              onPress={() => sendAction({ type: "toggleServer" })}
            >
              {isStarting ? (
                <Spinner size="sm" color="current" />
              ) : isActive ? (
                <Stop className="size-4" />
              ) : (
                <Play className="size-4" />
              )}
              {isStarting ? "Starting" : isActive ? "Stop server" : "Start server"}
            </Button>
          </div>
        </div>
      </aside>

      {/* Right Workspace — Signature HeroUI Pro floating rounded-2xl surface sheet */}
      <main className="flex h-full min-h-0 min-w-0 flex-1 flex-col overflow-clip p-3 pt-9">
        <div className="bg-surface shadow-surface flex max-h-full flex-1 flex-col overflow-clip rounded-2xl">
          {section === "models" && <ModelsView state={state} />}
          {section === "agents" && <AgentsView state={state} />}
          {section === "settings" && <SettingsView state={state} />}
        </div>
      </main>

      {/* Floating Toast — centered over main workspace sheet */}
      {state.toastMessage && (
        <div
          role="status"
          className="bg-overlay text-overlay-foreground shadow-overlay pointer-events-none fixed bottom-6 left-[calc(50%+120px)] z-30 -translate-x-1/2 rounded-full px-3.5 py-1.5 text-xs font-medium"
        >
          {state.toastMessage}
        </div>
      )}
    </div>
  );
}

export default App;

import React, { useEffect, useState } from "react";
import { ArrowDownToLine, Copy, Cube, Gear, Play, Stop, Terminal } from "@gravity-ui/icons";
import { Button, Chip, ProgressBar, Separator, Spinner, Tooltip } from "@heroui/react";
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
  const w = 44;
  const h = 16;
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
      // Merge over DEFAULT_STATE so any omitted Swift nil optionals stay null, never undefined.
      setState({
        ...DEFAULT_STATE,
        ...next,
        partialDownloads: next.partialDownloads ?? [],
        serverError: next.serverError ?? null,
        activeDownload: next.activeDownload ?? null,
        downloadError: next.downloadError ?? null,
        toastMessage: next.toastMessage ?? null,
        update: {
          ...DEFAULT_STATE.update,
          ...(next.update ?? {}),
          latestVersion: next.update?.latestVersion ?? null,
          releaseURL: next.update?.releaseURL ?? null,
          errorMessage: next.update?.errorMessage ?? null,
        },
      });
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
  const isDownloadingActiveDraft =
    !isActive &&
    Boolean(state.activeDownload) &&
    (state.activeDownload?.repoId === state.defaultDraftRepo ||
      Boolean(state.activeDownload?.repoId.toLowerCase().includes("dflash")));
  const displayTps = state.isGenerating
    ? state.liveTps
    : state.sessionTps > 0
    ? state.sessionTps
    : state.liveTps;

  const statusDotClass =
    state.serverStatus === "running"
      ? state.isGenerating || state.isPrefilling
        ? "bg-accent"
        : "bg-success"
      : state.serverStatus === "starting"
      ? "bg-accent"
      : state.serverStatus === "error"
      ? "bg-danger"
      : "bg-muted/60";

  const statusText =
    state.serverStatus === "running"
      ? state.isPrefilling
        ? "Prefilling"
        : state.isGenerating
        ? "Generating"
        : "Running"
      : state.serverStatus === "starting"
      ? "Starting"
      : state.serverStatus === "error"
      ? "Error"
      : "Offline";

  const handleTitlebarMouseDown = (e: React.MouseEvent) => {
    if (e.button !== 0) return;
    const el = e.target as HTMLElement | null;
    if (el?.closest("button, input, a, [role='button']")) return;
    sendAction({ type: "startWindowDrag" });
  };

  return (
    <div className="bg-background text-foreground relative flex h-screen w-screen overflow-hidden">
      {/* Slim top-edge native drag strip (never blocks sheet buttons or traffic lights) */}
      <div
        onMouseDown={handleTitlebarMouseDown}
        className="fixed left-[76px] right-0 top-0 z-20 h-3 cursor-default"
        aria-hidden="true"
      />

      {/* Sidebar — tight 216px, seamless traffic-light inset, crisp logo lockup */}
      <aside className="bg-background flex h-full w-[216px] shrink-0 flex-col">
        {/* Top brand lockup positioned cleanly below embedded macOS traffic lights */}
        <div
          onMouseDown={handleTitlebarMouseDown}
          className="flex items-center gap-2.5 px-4 pt-11 pb-3"
        >
          <FlintLogo size={18} raysLit={isActive} className="text-foreground shrink-0" />
          <span className="text-foreground text-[14px] leading-none font-semibold tracking-[-0.02em]">
            Flint
          </span>
        </div>

        {/* Navigation + Runtime */}
        <div className="flex min-h-0 flex-1 flex-col gap-1 overflow-y-auto px-3">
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
                  className={`flex min-h-8 w-full cursor-[var(--cursor-interactive)] items-center gap-2.5 rounded-xl px-2.5 py-1.5 text-left text-[13px] outline-none ${
                    isCurrent ? "bg-default" : "hover:bg-default/70"
                  }`}
                >
                  <span
                    className={`flex size-4 shrink-0 items-center justify-center ${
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

          <Separator className="my-2.5" />

          {/* Compact Runtime Status aligned to nav edges */}
          <div className="flex flex-col gap-1 px-2.5">
            <span className="text-muted py-0.5 text-[11px] font-medium select-none">
              Runtime
            </span>

            <div className="flex items-center justify-between gap-2 py-0.5">
              <div className="flex items-center gap-2">
                <span
                  className={`size-1.5 shrink-0 rounded-full ${statusDotClass}`}
                />
                <span className="text-foreground text-[13px] font-medium">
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
                    className="text-muted hover:text-foreground font-mono-data cursor-[var(--cursor-interactive)] text-xs"
                  >
                    :{state.port}
                  </button>
                  <Tooltip.Content>Copy {state.baseURL}</Tooltip.Content>
                </Tooltip>
              )}
            </div>

            {isRunning && displayTps > 0.1 && (
              <div className="flex items-center justify-between gap-2 py-0.5">
                <div className="flex items-baseline gap-1">
                  <span className="text-foreground font-mono-data text-sm font-semibold">
                    {displayTps.toFixed(1)}
                  </span>
                  <span className="text-muted text-[11px]">tok/s</span>
                </div>
                <MiniSparkline values={state.tpsHistory} />
              </div>
            )}

            {state.installedModels.length > 0 || isActive ? (
              <Tooltip delay={250}>
                <button
                  type="button"
                  onClick={() =>
                    sendAction({
                      type: "copyText",
                      text: state.selectedModelId,
                      label: "Copied model ID",
                    })
                  }
                  className="group text-muted hover:text-foreground inline-flex min-w-0 max-w-full cursor-[var(--cursor-interactive)] items-center gap-1 text-left text-xs transition-colors"
                >
                  <span className="truncate">{state.selectedModelName}</span>
                  <Copy className="size-3 shrink-0 opacity-0 transition-opacity group-hover:opacity-80" />
                </button>
                <Tooltip.Content>Copy {state.selectedModelId}</Tooltip.Content>
              </Tooltip>
            ) : (
              <div className="text-muted truncate text-xs">
                Download a model to start
              </div>
            )}

            {isStarting && state.startupDetail && (
              <div className="text-accent truncate text-[11px]">
                {state.startupDetail}
              </div>
            )}

            {isRunning && state.isPrefilling && (
              <div className="text-accent truncate text-[11px]">
                {state.prefillTps > 1
                  ? `Prefilling · ${Math.round(state.prefillTps)} tok/s`
                  : "Reading prompt…"}
              </div>
            )}

            {isDownloadingActiveDraft && state.activeDownload && (
              <div className="mt-1 flex flex-col gap-1">
                <div className="flex items-center justify-between gap-2 text-[11px]">
                  <span className="text-accent truncate">
                    {state.activeDownload.retrying ? "Retrying drafter…" : "Fetching drafter…"}
                  </span>
                  <span className="text-muted font-mono-data shrink-0">
                    {Math.round(Math.max(0, Math.min(100, state.activeDownload.pct)))}%
                  </span>
                </div>
                <ProgressBar
                  aria-label="Drafter download progress"
                  color={state.activeDownload.retrying ? "warning" : "accent"}
                  size="sm"
                  value={Math.max(0, Math.min(100, state.activeDownload.pct))}
                >
                  <ProgressBar.Track>
                    <ProgressBar.Fill />
                  </ProgressBar.Track>
                </ProgressBar>
              </div>
            )}

            {state.serverError && state.serverStatus === "error" && (
              <p className="text-danger line-clamp-2 text-xs leading-snug">
                {state.serverError}
              </p>
            )}
          </div>
        </div>

        {/* Compact OTA update card — only appears when a newer release exists */}
        {(state.update.phase === "available" ||
          state.update.phase === "downloading" ||
          state.update.phase === "installing") && (
          <div className="px-3 pb-1">
            <div className="bg-surface-secondary flex flex-col gap-1.5 rounded-xl px-2.5 py-2">
              <div className="flex items-center justify-between gap-2">
                <span className="text-foreground truncate text-xs font-medium">
                  {state.update.phase === "installing"
                    ? "Installing…"
                    : state.update.phase === "downloading"
                    ? `Updating v${state.update.latestVersion}`
                    : `v${state.update.latestVersion} available`}
                </span>
                {state.update.phase === "available" && (
                  <Button
                    size="sm"
                    variant="tertiary"
                    onPress={() => sendAction({ type: "installUpdate" })}
                  >
                    <ArrowDownToLine className="size-3" />
                    Update
                  </Button>
                )}
                {state.update.phase === "downloading" && (
                  <span className="text-muted font-mono-data text-[11px]">
                    {Math.round(state.update.downloadPct)}%
                  </span>
                )}
                {state.update.phase === "installing" && (
                  <Spinner size="sm" color="current" />
                )}
              </div>
              {state.update.phase === "downloading" && (
                <ProgressBar
                  aria-label="Update download progress"
                  color="accent"
                  size="sm"
                  value={Math.max(0, Math.min(100, state.update.downloadPct))}
                >
                  <ProgressBar.Track>
                    <ProgressBar.Fill />
                  </ProgressBar.Track>
                </ProgressBar>
              )}
            </div>
          </div>
        )}

        {/* Footer CTA aligned cleanly with 12px sidebar inset */}
        <div className="p-3">
          <Button
            fullWidth
            isDisabled={
              (!isActive && state.installedModels.length === 0) ||
              isDownloadingActiveDraft
            }
            size="sm"
            variant={isActive ? "tertiary" : "primary"}
            onPress={() => sendAction({ type: "toggleServer" })}
          >
            {isStarting || isDownloadingActiveDraft ? (
              <Spinner size="sm" color="current" />
            ) : isActive ? (
              <Stop className="size-3.5" />
            ) : (
              <Play className="size-3.5" />
            )}
            {isDownloadingActiveDraft
              ? "Fetching drafter…"
              : isStarting
              ? "Starting"
              : isActive
              ? "Stop server"
              : "Start server"}
          </Button>
        </div>
      </aside>

      {/* Floating HeroUI Pro Workspace Sheet — symmetric 12px inset on top, right, bottom */}
      <main className="flex h-full min-h-0 min-w-0 flex-1 flex-col overflow-clip py-3 pr-3 pl-0.5">
        <div className="bg-surface shadow-surface flex max-h-full flex-1 flex-col overflow-clip rounded-2xl">
          {section === "models" && <ModelsView state={state} />}
          {section === "agents" && <AgentsView state={state} />}
          {section === "settings" && <SettingsView state={state} />}
        </div>
      </main>

      {/* Floating Toast centered over workspace sheet */}
      {state.toastMessage && (
        <div
          role="status"
          className="bg-overlay text-overlay-foreground shadow-overlay pointer-events-none fixed bottom-6 left-[calc(50%+108px)] z-30 -translate-x-1/2 rounded-full px-3.5 py-1.5 text-xs font-medium"
        >
          {state.toastMessage}
        </div>
      )}
    </div>
  );
}

export default App;

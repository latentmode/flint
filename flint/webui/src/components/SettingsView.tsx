import React, { useEffect, useRef, useState } from "react";
import { ArrowDownToLine, ArrowUpRightFromSquare, Copy, TrashBin } from "@gravity-ui/icons";
import {
  Button,
  Chip,
  Input,
  ProgressBar,
  ScrollShadow,
  Separator,
  Spinner,
  Switch,
  ToggleButton,
  ToggleButtonGroup,
  Tooltip,
} from "@heroui/react";
import {
  type AppearanceMode,
  type FlintState,
  type KvFormat,
  formatBytes,
  sendAction,
} from "../bridge";

interface SettingsViewProps {
  state: FlintState;
}

export const SettingsView: React.FC<SettingsViewProps> = ({ state }) => {
  const [portText, setPortText] = useState(String(state.port));
  const [memoryText, setMemoryText] = useState(state.maxMemory);
  const [apiKeyText, setApiKeyText] = useState(state.apiKey);
  const logRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    setPortText(String(state.port));
  }, [state.port]);

  useEffect(() => {
    setMemoryText(state.maxMemory);
  }, [state.maxMemory]);

  useEffect(() => {
    setApiKeyText(state.apiKey);
  }, [state.apiKey]);

  useEffect(() => {
    if (logRef.current) {
      logRef.current.scrollTop = logRef.current.scrollHeight;
    }
  }, [state.logLines.length]);

  const commitPort = () => {
    const parsed = parseInt(portText.trim(), 10);
    if (!Number.isNaN(parsed) && parsed >= 1024 && parsed <= 65535) {
      if (parsed !== state.port) sendAction({ type: "setPort", value: parsed });
    } else {
      setPortText(String(state.port));
    }
  };

  const commitMemory = () => {
    const cleaned = memoryText.trim();
    if (cleaned && cleaned !== state.maxMemory) {
      sendAction({ type: "setMaxMemory", value: cleaned });
    } else if (!cleaned) {
      setMemoryText(state.maxMemory);
    }
  };

  const commitApiKey = () => {
    const cleaned = apiKeyText.trim();
    if (cleaned && cleaned !== state.apiKey) {
      sendAction({ type: "setApiKey", value: cleaned });
    } else if (!cleaned) {
      setApiKeyText(state.apiKey);
    }
  };

  return (
    <>
      {/* Sheet Header — consistent 56px height across all views */}
      <div className="flex min-h-[56px] items-center justify-between px-5 py-3">
        <h1 className="text-foreground text-[15px] leading-none font-semibold tracking-[-0.01em]">
          Settings
        </h1>
      </div>

      <ScrollShadow hideScrollBar className="min-h-0 flex-1 overflow-y-auto px-5 pb-5">
        <div className="flex flex-col gap-3.5">
          {/* Appearance */}
          <div className="flex items-center justify-between gap-4">
            <div className="flex flex-col gap-0.5">
              <span className="text-foreground text-sm font-medium">
                Appearance
              </span>
              <span className="text-muted text-xs">
                Window and menu bar theme
              </span>
            </div>
            <ToggleButtonGroup
              aria-label="Appearance"
              disallowEmptySelection
              isDetached
              selectedKeys={new Set([state.appearance])}
              selectionMode="single"
              size="sm"
              onSelectionChange={(keys) => {
                const first = Array.from(keys)[0];
                if (first === "dark" || first === "system" || first === "light") {
                  sendAction({
                    type: "setAppearance",
                    value: first as AppearanceMode,
                  });
                }
              }}
            >
              <ToggleButton id="dark">Dark</ToggleButton>
              <ToggleButton id="system">System</ToggleButton>
              <ToggleButton id="light">Light</ToggleButton>
            </ToggleButtonGroup>
          </div>

          <Separator />

          {/* Vision */}
          <div className="flex items-center justify-between gap-4">
            <div className="flex flex-col gap-0.5">
              <span className="text-foreground text-sm font-medium">Vision</span>
              <span className="text-muted text-xs">
                Enable multimodal image inputs
              </span>
            </div>
            <Switch
              aria-label="Enable vision"
              isSelected={state.visionEnabled}
              size="sm"
              onChange={(v) => sendAction({ type: "setVision", value: v })}
            >
              <Switch.Control>
                <Switch.Thumb />
              </Switch.Control>
            </Switch>
          </div>

          <Separator />

          {/* Speculative drafter (auto-picked per model family) */}
          <div className="flex items-center justify-between gap-4">
            <div className="flex min-w-0 flex-col gap-0.5">
              <span className="text-foreground text-sm font-medium">
                Speculative drafter
              </span>
              <span className="text-muted font-mono-data truncate text-xs">
                {state.defaultDraftRepo}
              </span>
            </div>
            <span className="text-muted shrink-0 text-xs">
              Auto · {state.activeDraftFamily}
            </span>
          </div>

          <Separator />

          {/* KV Cache precision (NVFP4 4-bit KV, auto-default on <=32 GB Macs) */}
          <div className="flex items-center justify-between gap-4">
            <div className="flex flex-col gap-0.5">
              <div className="flex items-center gap-1.5">
                <span className="text-foreground text-sm font-medium">
                  KV cache
                </span>
                {state.physicalMemoryGB > 0 && state.physicalMemoryGB <= 32 && (
                  <span className="rounded-full bg-emerald-500/12 px-1.5 py-0.5 text-[10px] font-medium text-emerald-400">
                    4-bit recommended
                  </span>
                )}
              </div>
              <span className="text-muted text-xs">
                {state.physicalMemoryGB > 0 && state.physicalMemoryGB <= 32
                  ? `4-bit NVFP4 frees ~42% KV RAM on ${state.physicalMemoryGB} GB Macs for faster experts`
                  : "4-bit NVFP4 holds 71% more context and speeds up 128K–256K sessions"}
              </span>
            </div>
            <ToggleButtonGroup
              aria-label="KV cache precision"
              disallowEmptySelection
              isDetached
              selectedKeys={new Set([state.kvFormat])}
              selectionMode="single"
              size="sm"
              onSelectionChange={(keys) => {
                const first = Array.from(keys)[0];
                if (first === "int8" || first === "nvfp4") {
                  sendAction({
                    type: "setKvFormat",
                    value: first as KvFormat,
                  });
                }
              }}
            >
              <ToggleButton id="int8">8-bit</ToggleButton>
              <ToggleButton id="nvfp4">4-bit</ToggleButton>
            </ToggleButtonGroup>
          </div>

          <Separator />

          {/* Port */}
          <div className="flex items-center justify-between gap-4">
            <div className="flex flex-col gap-0.5">
              <span className="text-foreground text-sm font-medium">Port</span>
              <span className="text-muted text-xs">Local HTTP server port</span>
            </div>
            <Input
              aria-label="Port"
              className="font-mono-data min-w-[96px] max-w-[116px] text-right text-xs"
              value={portText}
              variant="secondary"
              onBlur={commitPort}
              onChange={(e) => setPortText(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter") commitPort();
              }}
            />
          </div>

          <Separator />

          {/* Memory limit */}
          <div className="flex items-center justify-between gap-4">
            <div className="flex flex-col gap-0.5">
              <span className="text-foreground text-sm font-medium">
                Memory limit
              </span>
              <span className="text-muted text-xs">
                Unified memory cap (e.g. 32G)
              </span>
            </div>
            <Input
              aria-label="Memory limit"
              className="font-mono-data min-w-[96px] max-w-[116px] text-right text-xs"
              value={memoryText}
              variant="secondary"
              onBlur={commitMemory}
              onChange={(e) => setMemoryText(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter") commitMemory();
              }}
            />
          </div>

          <Separator />

          {/* API Key */}
          <div className="flex items-center justify-between gap-4">
            <div className="flex flex-col gap-0.5">
              <span className="text-foreground text-sm font-medium">
                API key
              </span>
              <span className="text-muted text-xs">
                Bearer token for local requests
              </span>
            </div>
            <Input
              aria-label="API key"
              className="font-mono-data min-w-[116px] max-w-[144px] text-right text-xs"
              value={apiKeyText}
              variant="secondary"
              onBlur={commitApiKey}
              onChange={(e) => setApiKeyText(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter") commitApiKey();
              }}
            />
          </div>

          <Separator />

          {/* Models folder */}
          <div className="flex items-center justify-between gap-4">
            <div className="flex min-w-0 flex-1 flex-col gap-0.5">
              <span className="text-foreground text-sm font-medium">
                Models folder
              </span>
              <span className="text-muted font-mono-data truncate text-xs">
                {state.modelsRoot}
              </span>
            </div>
            <Button
              size="sm"
              variant="tertiary"
              onPress={() => sendAction({ type: "openModelsFolder" })}
            >
              Open
            </Button>
          </div>

          {state.extraModelsDir && (
            <>
              <Separator />
              <div className="flex items-center justify-between gap-4">
                <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                  <span className="text-foreground text-sm font-medium">
                    Linked folder
                  </span>
                  <span className="text-muted font-mono-data truncate text-xs">
                    {state.extraModelsDir}
                  </span>
                </div>
                <Button
                  size="sm"
                  variant="ghost"
                  onPress={() => sendAction({ type: "clearExtraModelsDir" })}
                >
                  Unlink
                </Button>
              </div>
            </>
          )}

          <Separator />

          {/* App Updates (OTA) */}
          <div className="flex flex-col gap-2">
            <div className="flex items-center justify-between gap-4">
              <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                <div className="flex items-center gap-2">
                  <span className="text-foreground text-sm font-medium">
                    Updates
                  </span>
                  <Chip size="sm" variant="soft">
                    v{state.update.currentVersion}
                  </Chip>
                  {state.update.phase === "available" && state.update.latestVersion && (
                    <Chip color="accent" size="sm" variant="soft">
                      v{state.update.latestVersion} available
                    </Chip>
                  )}
                  {state.update.phase === "upToDate" && (
                    <Chip color="success" size="sm" variant="soft">
                      Up to date
                    </Chip>
                  )}
                </div>
                <span className="text-muted truncate text-xs">
                  {state.update.phase === "checking"
                    ? "Checking GitHub Releases…"
                    : state.update.phase === "downloading"
                    ? `Downloading v${state.update.latestVersion} (${formatBytes(state.update.downloadedBytes)} / ${formatBytes(state.update.totalBytes)})`
                    : state.update.phase === "installing"
                    ? "Verifying signature and installing update…"
                    : state.update.phase === "error"
                    ? state.update.errorMessage || "Update failed"
                    : state.update.phase === "available" && state.update.latestVersion
                    ? `Signed & notarized OTA update ready (${formatBytes(state.update.assetSizeBytes)})`
                    : "Automatic background check via GitHub Releases"}
                </span>
              </div>

              <div className="flex shrink-0 items-center gap-1.5">
                {state.update.releaseURL && state.update.phase === "available" && (
                  <Tooltip delay={200}>
                    <Button
                      isIconOnly
                      aria-label="View release notes"
                      className="text-muted hover:text-foreground"
                      size="sm"
                      variant="ghost"
                      onPress={() => sendAction({ type: "openReleaseNotes" })}
                    >
                      <ArrowUpRightFromSquare className="size-3.5" />
                    </Button>
                    <Tooltip.Content>Release notes</Tooltip.Content>
                  </Tooltip>
                )}

                {state.update.phase === "available" || (state.update.phase === "error" && state.update.latestVersion) ? (
                  <Button
                    size="sm"
                    variant="primary"
                    onPress={() => sendAction({ type: "installUpdate" })}
                  >
                    <ArrowDownToLine className="size-3.5" />
                    Update &amp; restart
                  </Button>
                ) : state.update.phase === "downloading" || state.update.phase === "installing" ? (
                  <Button isDisabled size="sm" variant="tertiary">
                    <Spinner size="sm" color="current" />
                    {state.update.phase === "installing"
                      ? "Installing…"
                      : `${Math.round(state.update.downloadPct)}%`}
                  </Button>
                ) : (
                  <Button
                    isDisabled={state.update.phase === "checking"}
                    size="sm"
                    variant="tertiary"
                    onPress={() => sendAction({ type: "checkForUpdates" })}
                  >
                    {state.update.phase === "checking" ? (
                      <>
                        <Spinner size="sm" color="current" />
                        Checking…
                      </>
                    ) : (
                      "Check now"
                    )}
                  </Button>
                )}
              </div>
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

          <Separator />

          {/* Server Logs */}
          <div className="flex flex-col gap-2">
            <div className="flex items-center justify-between gap-2">
              <span className="text-foreground text-[13px] font-medium">
                Server log
              </span>
              <div className="flex items-center gap-1">
                <Tooltip delay={200}>
                  <Button
                    isIconOnly
                    aria-label="Copy server logs"
                    className="text-muted hover:text-foreground"
                    isDisabled={state.logLines.length === 0}
                    size="sm"
                    variant="ghost"
                    onPress={() =>
                      sendAction({
                        type: "copyText",
                        text: state.logLines.join("\n"),
                        label: "Copied logs",
                      })
                    }
                  >
                    <Copy className="size-4" />
                  </Button>
                  <Tooltip.Content>Copy logs</Tooltip.Content>
                </Tooltip>

                <Tooltip delay={200}>
                  <Button
                    isIconOnly
                    aria-label="Clear server logs"
                    className="text-muted hover:text-foreground"
                    isDisabled={state.logLines.length === 0}
                    size="sm"
                    variant="ghost"
                    onPress={() => sendAction({ type: "clearLogs" })}
                  >
                    <TrashBin className="size-4" />
                  </Button>
                  <Tooltip.Content>Clear logs</Tooltip.Content>
                </Tooltip>
              </div>
            </div>

            <div className="bg-surface-secondary rounded-2xl p-3">
              <ScrollShadow
                ref={logRef}
                hideScrollBar
                className="max-h-32 min-h-20 overflow-y-auto"
              >
                <div className="text-muted selectable font-mono-data text-xs leading-relaxed">
                  {state.logLines.length === 0 ? (
                    <div className="text-muted/60 flex h-16 items-center justify-center">
                      No server output yet.
                    </div>
                  ) : (
                    state.logLines.map((line, i) => (
                      <div key={i} className="whitespace-pre-wrap break-all">
                        {line}
                      </div>
                    ))
                  )}
                </div>
              </ScrollShadow>
            </div>
          </div>
        </div>
      </ScrollShadow>
    </>
  );
};

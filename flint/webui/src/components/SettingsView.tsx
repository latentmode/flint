import React, { useEffect, useRef, useState } from "react";
import { Button, Input, Separator, Surface, Switch, Tabs } from "@heroui/react";
import { Copy, FolderOpen, Trash2, X } from "lucide-react";
import { type AppearanceMode, type FlintState, sendAction } from "../bridge";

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
    <div className="mx-auto flex w-full max-w-[660px] flex-col gap-6 pb-8">
      <h1 className="text-[19px] font-semibold tracking-[-0.02em] text-foreground">
        Settings
      </h1>

      {/* General & Runtime */}
      <Surface
        variant="default"
        className="overflow-hidden rounded-xl border border-border bg-surface"
      >
        {/* Appearance */}
        <div className="flex items-center justify-between gap-4 px-4 py-3">
          <div>
            <div className="text-[13px] font-medium text-foreground">Appearance</div>
            <div className="text-xs text-muted">Window and menu bar theme</div>
          </div>
          <Tabs
            selectedKey={state.appearance}
            onSelectionChange={(key) => {
              const mode = String(key) as AppearanceMode;
              if (mode === "dark" || mode === "system" || mode === "light") {
                sendAction({ type: "setAppearance", value: mode });
              }
            }}
          >
            <Tabs.ListContainer>
              <Tabs.List
                aria-label="Appearance"
                className="rounded-lg bg-surface-secondary p-0.5"
              >
                <Tabs.Tab id="dark" className="h-7 px-2.5 text-xs">
                  Dark
                  <Tabs.Indicator className="rounded-md bg-segment shadow-none" />
                </Tabs.Tab>
                <Tabs.Tab id="system" className="h-7 px-2.5 text-xs">
                  System
                  <Tabs.Indicator className="rounded-md bg-segment shadow-none" />
                </Tabs.Tab>
                <Tabs.Tab id="light" className="h-7 px-2.5 text-xs">
                  Light
                  <Tabs.Indicator className="rounded-md bg-segment shadow-none" />
                </Tabs.Tab>
              </Tabs.List>
            </Tabs.ListContainer>
          </Tabs>
        </div>

        <Separator className="bg-separator" />

        {/* Vision */}
        <div className="flex items-center justify-between gap-4 px-4 py-3">
          <div>
            <div className="text-[13px] font-medium text-foreground">Vision</div>
            <div className="text-xs text-muted">
              Allow image inputs (turn off to save memory)
            </div>
          </div>
          <Switch
            aria-label="Enable vision"
            size="sm"
            isSelected={state.visionEnabled}
            onChange={(v) => sendAction({ type: "setVision", value: v })}
          >
            <Switch.Control>
              <Switch.Thumb />
            </Switch.Control>
          </Switch>
        </div>

        <Separator className="bg-separator" />

        {/* Speculative decoding */}
        <div className="flex items-center justify-between gap-4 px-4 py-3">
          <div>
            <div className="text-[13px] font-medium text-foreground">
              Speculative decoding
            </div>
            <div className="text-xs text-muted">
              Use DFlash2 drafter when installed
            </div>
          </div>
          <Switch
            aria-label="Enable speculative decoding"
            size="sm"
            isSelected={state.speculativeEnabled}
            onChange={(v) => sendAction({ type: "setSpeculative", value: v })}
          >
            <Switch.Control>
              <Switch.Thumb />
            </Switch.Control>
          </Switch>
        </div>

        <Separator className="bg-separator" />

        {/* Port */}
        <div className="flex items-center justify-between gap-4 px-4 py-3">
          <div>
            <div className="text-[13px] font-medium text-foreground">Port</div>
            <div className="text-xs text-muted">Local HTTP server port</div>
          </div>
          <Input
            aria-label="Port"
            value={portText}
            onChange={(e) => setPortText(e.target.value)}
            onBlur={commitPort}
            onKeyDown={(e) => {
              if (e.key === "Enter") commitPort();
            }}
            className="h-8 w-24 rounded-lg border border-border bg-field-background px-2.5 text-right font-mono-data text-xs text-foreground"
          />
        </div>

        <Separator className="bg-separator" />

        {/* Memory limit */}
        <div className="flex items-center justify-between gap-4 px-4 py-3">
          <div>
            <div className="text-[13px] font-medium text-foreground">Memory limit</div>
            <div className="text-xs text-muted">Unified memory cap (e.g. 32G)</div>
          </div>
          <Input
            aria-label="Memory limit"
            value={memoryText}
            onChange={(e) => setMemoryText(e.target.value)}
            onBlur={commitMemory}
            onKeyDown={(e) => {
              if (e.key === "Enter") commitMemory();
            }}
            className="h-8 w-24 rounded-lg border border-border bg-field-background px-2.5 text-right font-mono-data text-xs text-foreground"
          />
        </div>

        <Separator className="bg-separator" />

        {/* API Key */}
        <div className="flex items-center justify-between gap-4 px-4 py-3">
          <div>
            <div className="text-[13px] font-medium text-foreground">API key</div>
            <div className="text-xs text-muted">Bearer token for local requests</div>
          </div>
          <Input
            aria-label="API key"
            value={apiKeyText}
            onChange={(e) => setApiKeyText(e.target.value)}
            onBlur={commitApiKey}
            onKeyDown={(e) => {
              if (e.key === "Enter") commitApiKey();
            }}
            className="h-8 w-36 rounded-lg border border-border bg-field-background px-2.5 text-right font-mono-data text-xs text-foreground"
          />
        </div>

        <Separator className="bg-separator" />

        {/* Models folder */}
        <div className="flex items-center justify-between gap-4 px-4 py-3">
          <div className="min-w-0">
            <div className="text-[13px] font-medium text-foreground">Models folder</div>
            <div className="mt-0.5 truncate font-mono-data text-xs text-muted">
              {state.modelsRoot}
            </div>
          </div>
          <Button
            size="sm"
            variant="secondary"
            className="h-7 shrink-0 gap-1.5 rounded-md border border-border bg-surface-secondary px-2.5 text-xs font-medium"
            onPress={() => sendAction({ type: "openModelsFolder" })}
          >
            <FolderOpen className="size-3.5" />
            Open
          </Button>
        </div>

        {state.extraModelsDir && (
          <>
            <Separator className="bg-separator" />
            <div className="flex items-center justify-between gap-4 px-4 py-3">
              <div className="min-w-0">
                <div className="text-[13px] font-medium text-foreground">
                  Linked folder
                </div>
                <div className="mt-0.5 truncate font-mono-data text-xs text-muted">
                  {state.extraModelsDir}
                </div>
              </div>
              <Button
                size="sm"
                variant="ghost"
                className="h-7 shrink-0 gap-1 rounded-md px-2 text-xs text-muted hover:text-foreground"
                onPress={() => sendAction({ type: "clearExtraModelsDir" })}
              >
                <X className="size-3.5" />
                Unlink
              </Button>
            </div>
          </>
        )}
      </Surface>

      {/* Server Logs */}
      <div className="flex flex-col gap-2">
        <div className="flex items-center justify-between">
          <span className="text-xs font-medium text-muted">Server Log</span>
          <div className="flex items-center gap-1">
            <Button
              size="sm"
              variant="ghost"
              isDisabled={state.logLines.length === 0}
              className="h-6 gap-1 rounded-md px-2 text-[11px] text-muted hover:text-foreground"
              onPress={() =>
                sendAction({
                  type: "copyText",
                  text: state.logLines.join("\n"),
                  label: "Copied logs",
                })
              }
            >
              <Copy className="size-3" />
              Copy
            </Button>
            <Button
              size="sm"
              variant="ghost"
              isDisabled={state.logLines.length === 0}
              className="h-6 gap-1 rounded-md px-2 text-[11px] text-muted hover:text-foreground"
              onPress={() => sendAction({ type: "clearLogs" })}
            >
              <Trash2 className="size-3" />
              Clear
            </Button>
          </div>
        </div>

        <Surface
          variant="default"
          className="rounded-xl border border-border bg-surface p-3"
        >
          <div
            ref={logRef}
            className="selectable h-36 overflow-y-auto font-mono-data text-[11px] leading-relaxed text-muted"
          >
            {state.logLines.length === 0 ? (
              <div className="flex h-full items-center justify-center text-muted/60">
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
        </Surface>
      </div>
    </div>
  );
};

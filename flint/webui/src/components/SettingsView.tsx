import React, { useEffect, useRef, useState } from "react";
import {
  Button,
  Card,
  Input,
  ScrollShadow,
  Separator,
  Switch,
  ToggleButton,
  ToggleButtonGroup,
  Tooltip,
} from "@heroui/react";
import { Copy, Trash2 } from "lucide-react";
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
    <div className="mx-auto flex w-full max-w-[640px] flex-col gap-7">
      <h1 className="text-[20px] font-semibold tracking-[-0.025em] text-foreground">
        Settings
      </h1>

      {/* General & Runtime Preferences */}
      <Card className="gap-0 p-0">
        {/* Appearance — detached ToggleButtonGroup for clean ternary switch */}
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div>
            <div className="text-[13.5px] font-medium text-foreground">
              Appearance
            </div>
            <div className="text-xs text-muted">Window and menu bar theme</div>
          </div>
          <ToggleButtonGroup
            aria-label="Appearance"
            isDetached
            disallowEmptySelection
            selectionMode="single"
            size="sm"
            selectedKeys={new Set([state.appearance])}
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
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div>
            <div className="text-[13.5px] font-medium text-foreground">Vision</div>
            <div className="text-xs text-muted">
              Enable multimodal image inputs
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

        <Separator />

        {/* Speculative decoding */}
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div>
            <div className="text-[13.5px] font-medium text-foreground">
              Speculative Decoding
            </div>
            <div className="text-xs text-muted">
              Accelerate generation with DFlash2 when installed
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

        <Separator />

        {/* Port — subdued secondary input inside elevated surface */}
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div>
            <div className="text-[13.5px] font-medium text-foreground">Port</div>
            <div className="text-xs text-muted">Local HTTP server port</div>
          </div>
          <Input
            aria-label="Port"
            variant="secondary"
            value={portText}
            onChange={(e) => setPortText(e.target.value)}
            onBlur={commitPort}
            onKeyDown={(e) => {
              if (e.key === "Enter") commitPort();
            }}
            className="min-w-[88px] max-w-[104px] text-right font-mono-data text-xs"
          />
        </div>

        <Separator />

        {/* Memory limit */}
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div>
            <div className="text-[13.5px] font-medium text-foreground">
              Memory Limit
            </div>
            <div className="text-xs text-muted">Unified memory cap (e.g. 32G)</div>
          </div>
          <Input
            aria-label="Memory limit"
            variant="secondary"
            value={memoryText}
            onChange={(e) => setMemoryText(e.target.value)}
            onBlur={commitMemory}
            onKeyDown={(e) => {
              if (e.key === "Enter") commitMemory();
            }}
            className="min-w-[88px] max-w-[104px] text-right font-mono-data text-xs"
          />
        </div>

        <Separator />

        {/* API Key */}
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div>
            <div className="text-[13.5px] font-medium text-foreground">API Key</div>
            <div className="text-xs text-muted">Bearer token for local requests</div>
          </div>
          <Input
            aria-label="API key"
            variant="secondary"
            value={apiKeyText}
            onChange={(e) => setApiKeyText(e.target.value)}
            onBlur={commitApiKey}
            onKeyDown={(e) => {
              if (e.key === "Enter") commitApiKey();
            }}
            className="min-w-[116px] max-w-[152px] text-right font-mono-data text-xs"
          />
        </div>

        <Separator />

        {/* Models folder */}
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div className="min-w-0 flex-1">
            <div className="text-[13.5px] font-medium text-foreground">
              Models Folder
            </div>
            <div className="mt-0.5 truncate font-mono-data text-xs text-muted">
              {state.modelsRoot}
            </div>
          </div>
          <Button
            size="sm"
            variant="outline"
            onPress={() => sendAction({ type: "openModelsFolder" })}
          >
            Open
          </Button>
        </div>

        {state.extraModelsDir && (
          <>
            <Separator />
            <div className="flex items-center justify-between gap-4 px-5 py-3.5">
              <div className="min-w-0 flex-1">
                <div className="text-[13.5px] font-medium text-foreground">
                  Linked Folder
                </div>
                <div className="mt-0.5 truncate font-mono-data text-xs text-muted">
                  {state.extraModelsDir}
                </div>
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
      </Card>

      {/* Server Logs with ScrollShadow */}
      <section className="flex flex-col gap-3">
        <div className="flex items-center justify-between gap-2">
          <h2 className="text-[13px] font-medium text-muted">Server Log</h2>
          <div className="flex items-center gap-1">
            <Tooltip delay={200}>
              <Button
                isIconOnly
                size="sm"
                variant="ghost"
                isDisabled={state.logLines.length === 0}
                aria-label="Copy server logs"
                onPress={() =>
                  sendAction({
                    type: "copyText",
                    text: state.logLines.join("\n"),
                    label: "Copied logs",
                  })
                }
              >
                <Copy className="size-3.5 text-muted" />
              </Button>
              <Tooltip.Content>Copy logs</Tooltip.Content>
            </Tooltip>

            <Tooltip delay={200}>
              <Button
                isIconOnly
                size="sm"
                variant="ghost"
                isDisabled={state.logLines.length === 0}
                aria-label="Clear server logs"
                onPress={() => sendAction({ type: "clearLogs" })}
              >
                <Trash2 className="size-3.5 text-muted" />
              </Button>
              <Tooltip.Content>Clear logs</Tooltip.Content>
            </Tooltip>
          </div>
        </div>

        <Card className="p-0">
          <ScrollShadow ref={logRef} className="max-h-40 min-h-28 px-4 py-3">
            <div className="selectable font-mono-data text-[11.5px] leading-relaxed text-muted">
              {state.logLines.length === 0 ? (
                <div className="flex h-20 items-center justify-center text-muted/60">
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
        </Card>
      </section>
    </div>
  );
};

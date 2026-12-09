import React from "react";
import { Button, Separator, Surface } from "@heroui/react";
import { Check, Copy, ExternalLink, RefreshCw, Terminal } from "lucide-react";
import { type FlintState, sendAction } from "../bridge";

interface AgentsViewProps {
  state: FlintState;
}

export const AgentsView: React.FC<AgentsViewProps> = ({ state }) => {
  const curlSnippet = `curl ${state.baseURL}/chat/completions \\\n  -H "Authorization: Bearer ${state.apiKey}" \\\n  -H "Content-Type: application/json" \\\n  -d '{"model":"${state.selectedModelId}","messages":[{"role":"user","content":"Hello"}]}'`;

  return (
    <div className="mx-auto flex w-full max-w-[660px] flex-col gap-6 pb-8">
      {/* Header */}
      <div className="flex items-center justify-between">
        <h1 className="text-[19px] font-semibold tracking-[-0.02em] text-foreground">
          Agents
        </h1>
        <Button
          size="sm"
          variant="ghost"
          className="h-8 gap-1.5 rounded-lg px-2.5 text-xs text-muted hover:text-foreground"
          onPress={() => sendAction({ type: "refresh" })}
        >
          <RefreshCw className="size-3.5" />
          Refresh
        </Button>
      </div>

      {/* Coding Agents & CLI */}
      <Surface
        variant="default"
        className="overflow-hidden rounded-xl border border-border bg-surface"
      >
        {/* OpenCode */}
        <div className="flex items-center justify-between gap-4 px-4 py-3.5">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2">
              <span
                className={`size-2 rounded-full ${
                  state.opencode.configured
                    ? "bg-success"
                    : state.opencode.installed
                    ? "bg-warning"
                    : "bg-muted/40"
                }`}
              />
              <span className="text-[13.5px] font-medium text-foreground">
                OpenCode
              </span>
            </div>
            <p className="mt-0.5 pl-4 text-xs text-muted">
              {state.opencode.configured
                ? "Connected via ~/.config/opencode/opencode.json"
                : state.opencode.installed
                ? "Detected on this Mac — ready to connect"
                : "Writes provider block for OpenCode"}
            </p>
          </div>
          <div className="flex shrink-0 items-center gap-2">
            <Button
              size="sm"
              variant={state.opencode.configured ? "secondary" : "primary"}
              className="h-8 rounded-lg px-3 text-xs font-medium"
              onPress={() =>
                sendAction({ type: "configureIntegration", target: "opencode" })
              }
            >
              {state.opencode.configured ? "Sync" : "Connect"}
            </Button>
            {state.opencode.installed && (
              <Button
                size="sm"
                variant="secondary"
                className="h-8 gap-1.5 rounded-lg border border-border bg-surface-secondary px-2.5 text-xs font-medium"
                onPress={() => sendAction({ type: "launchClient", client: "opencode" })}
              >
                <ExternalLink className="size-3" />
                Open
              </Button>
            )}
          </div>
        </div>

        <Separator className="bg-separator" />

        {/* Pi */}
        <div className="flex items-center justify-between gap-4 px-4 py-3.5">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2">
              <span
                className={`size-2 rounded-full ${
                  state.pi.configured
                    ? "bg-success"
                    : state.pi.installed
                    ? "bg-warning"
                    : "bg-muted/40"
                }`}
              />
              <span className="text-[13.5px] font-medium text-foreground">Pi</span>
            </div>
            <p className="mt-0.5 pl-4 text-xs text-muted">
              {state.pi.configured
                ? "Connected via ~/.pi/agent/models.json"
                : state.pi.installed
                ? "Detected on this Mac — ready to connect"
                : "Writes provider block for Pi"}
            </p>
          </div>
          <div className="flex shrink-0 items-center gap-2">
            <Button
              size="sm"
              variant={state.pi.configured ? "secondary" : "primary"}
              className="h-8 rounded-lg px-3 text-xs font-medium"
              onPress={() => sendAction({ type: "configureIntegration", target: "pi" })}
            >
              {state.pi.configured ? "Sync" : "Connect"}
            </Button>
            {state.pi.installed && (
              <Button
                size="sm"
                variant="secondary"
                className="h-8 gap-1.5 rounded-lg border border-border bg-surface-secondary px-2.5 text-xs font-medium"
                onPress={() => sendAction({ type: "launchClient", client: "pi" })}
              >
                <ExternalLink className="size-3" />
                Open
              </Button>
            )}
          </div>
        </div>

        <Separator className="bg-separator" />

        {/* Flint CLI */}
        <div className="flex items-center justify-between gap-4 px-4 py-3.5">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2">
              <span
                className={`size-2 rounded-full ${
                  state.cliInstalled ? "bg-success" : "bg-muted/40"
                }`}
              />
              <span className="text-[13.5px] font-medium text-foreground">
                Command Line
              </span>
            </div>
            <p className="mt-0.5 pl-4 font-mono-data text-xs text-muted">
              {state.cliInstalled ? "flint available in PATH" : "Link ~/.local/bin/flint"}
            </p>
          </div>
          <div className="shrink-0">
            {state.cliInstalled ? (
              <span className="inline-flex h-8 items-center gap-1.5 rounded-lg bg-success/12 px-3 text-xs font-medium text-success">
                <Check className="size-3.5" />
                Installed
              </span>
            ) : (
              <Button
                size="sm"
                variant="secondary"
                className="h-8 gap-1.5 rounded-lg border border-border bg-surface-secondary px-3 text-xs font-medium"
                onPress={() => sendAction({ type: "installCLI" })}
              >
                <Terminal className="size-3.5" />
                Install CLI
              </Button>
            )}
          </div>
        </div>
      </Surface>

      {/* Local API Endpoint */}
      <div className="flex flex-col gap-2">
        <span className="text-xs font-medium text-muted">Local API</span>
        <Surface
          variant="default"
          className="overflow-hidden rounded-xl border border-border bg-surface"
        >
          <div className="flex items-center justify-between gap-3 px-4 py-3">
            <div className="min-w-0">
              <div className="text-xs text-muted">Base URL</div>
              <div className="selectable mt-0.5 truncate font-mono-data text-[13px] text-foreground">
                {state.baseURL}
              </div>
            </div>
            <Button
              size="sm"
              variant="secondary"
              className="h-7 shrink-0 gap-1.5 rounded-md border border-border bg-surface-secondary px-2.5 text-xs font-medium"
              onPress={() =>
                sendAction({
                  type: "copyText",
                  text: state.baseURL,
                  label: "Copied endpoint",
                })
              }
            >
              <Copy className="size-3" />
              Copy
            </Button>
          </div>

          <Separator className="bg-separator" />

          <div className="flex items-center justify-between gap-3 px-4 py-3">
            <div className="min-w-0">
              <div className="text-xs text-muted">Model ID</div>
              <div className="selectable mt-0.5 truncate font-mono-data text-[13px] text-foreground">
                {state.selectedModelId}
              </div>
            </div>
            <Button
              size="sm"
              variant="secondary"
              className="h-7 shrink-0 gap-1.5 rounded-md border border-border bg-surface-secondary px-2.5 text-xs font-medium"
              onPress={() =>
                sendAction({
                  type: "copyText",
                  text: state.selectedModelId,
                  label: "Copied model ID",
                })
              }
            >
              <Copy className="size-3" />
              Copy
            </Button>
          </div>

          <Separator className="bg-separator" />

          <div className="flex items-center justify-between gap-3 px-4 py-3">
            <div className="min-w-0">
              <div className="text-xs text-muted">Quick test</div>
              <div className="mt-0.5 truncate font-mono-data text-xs text-muted">
                POST {state.baseURL}/chat/completions
              </div>
            </div>
            <Button
              size="sm"
              variant="ghost"
              className="h-7 shrink-0 gap-1.5 rounded-md px-2.5 text-xs text-muted hover:text-foreground"
              onPress={() =>
                sendAction({
                  type: "copyText",
                  text: curlSnippet,
                  label: "Copied curl command",
                })
              }
            >
              <Copy className="size-3" />
              Copy curl
            </Button>
          </div>
        </Surface>
      </div>
    </div>
  );
};

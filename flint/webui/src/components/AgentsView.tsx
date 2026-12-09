import React from "react";
import { Button, Card, Chip, Separator, Tooltip } from "@heroui/react";
import { Copy, RefreshCw } from "lucide-react";
import { type FlintState, sendAction } from "../bridge";

interface AgentsViewProps {
  state: FlintState;
}

export const AgentsView: React.FC<AgentsViewProps> = ({ state }) => {
  const curlSnippet = `curl ${state.baseURL}/chat/completions \\\n  -H "Authorization: Bearer ${state.apiKey}" \\\n  -H "Content-Type: application/json" \\\n  -d '{"model":"${state.selectedModelId}","messages":[{"role":"user","content":"Hello"}]}'`;

  return (
    <div className="mx-auto flex w-full max-w-[640px] flex-col gap-6">
      {/* Header */}
      <div className="flex items-center justify-between gap-4">
        <h1 className="text-[20px] font-semibold tracking-[-0.025em] text-foreground">
          Agents
        </h1>
        <Tooltip delay={200}>
          <Button
            isIconOnly
            size="sm"
            variant="ghost"
            aria-label="Refresh status"
            onPress={() => sendAction({ type: "refresh" })}
          >
            <RefreshCw className="size-4 text-muted" />
          </Button>
          <Tooltip.Content>Refresh status</Tooltip.Content>
        </Tooltip>
      </div>

      {/* Coding Agents & CLI */}
      <Card className="gap-0 p-0">
        {/* OpenCode */}
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2.5">
              <span className="text-[14px] font-medium text-foreground">
                OpenCode
              </span>
              {state.opencode.configured ? (
                <Chip color="success" size="sm" variant="soft">
                  Connected
                </Chip>
              ) : state.opencode.installed ? (
                <Chip color="warning" size="sm" variant="soft">
                  Detected
                </Chip>
              ) : null}
            </div>
            <p className="mt-0.5 truncate text-xs text-muted">
              {state.opencode.configured
                ? "~/.config/opencode/opencode.json"
                : "Configure Flint as a local provider for OpenCode"}
            </p>
          </div>
          <div className="flex shrink-0 items-center gap-2">
            {state.opencode.installed && (
              <Button
                size="sm"
                variant="ghost"
                onPress={() =>
                  sendAction({ type: "launchClient", client: "opencode" })
                }
              >
                Open
              </Button>
            )}
            <Button
              size="sm"
              variant={state.opencode.configured ? "outline" : "primary"}
              onPress={() =>
                sendAction({ type: "configureIntegration", target: "opencode" })
              }
            >
              {state.opencode.configured ? "Sync" : "Connect"}
            </Button>
          </div>
        </div>

        <Separator />

        {/* Pi */}
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2.5">
              <span className="text-[14px] font-medium text-foreground">Pi</span>
              {state.pi.configured ? (
                <Chip color="success" size="sm" variant="soft">
                  Connected
                </Chip>
              ) : state.pi.installed ? (
                <Chip color="warning" size="sm" variant="soft">
                  Detected
                </Chip>
              ) : null}
            </div>
            <p className="mt-0.5 truncate text-xs text-muted">
              {state.pi.configured
                ? "~/.pi/agent/models.json"
                : "Configure Flint as a local provider for Pi"}
            </p>
          </div>
          <div className="flex shrink-0 items-center gap-2">
            {state.pi.installed && (
              <Button
                size="sm"
                variant="ghost"
                onPress={() => sendAction({ type: "launchClient", client: "pi" })}
              >
                Open
              </Button>
            )}
            <Button
              size="sm"
              variant={state.pi.configured ? "outline" : "primary"}
              onPress={() =>
                sendAction({ type: "configureIntegration", target: "pi" })
              }
            >
              {state.pi.configured ? "Sync" : "Connect"}
            </Button>
          </div>
        </div>

        <Separator />

        {/* Flint CLI */}
        <div className="flex items-center justify-between gap-4 px-5 py-3.5">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2.5">
              <span className="text-[14px] font-medium text-foreground">
                Command Line
              </span>
              {state.cliInstalled && (
                <Chip color="success" size="sm" variant="soft">
                  Installed
                </Chip>
              )}
            </div>
            <p className="mt-0.5 truncate font-mono-data text-xs text-muted">
              {state.cliInstalled
                ? "flint available in PATH"
                : "Symlinks ~/.local/bin/flint"}
            </p>
          </div>
          {!state.cliInstalled && (
            <Button
              size="sm"
              variant="outline"
              onPress={() => sendAction({ type: "installCLI" })}
            >
              Install
            </Button>
          )}
        </div>
      </Card>

      {/* Local OpenAI-Compatible Endpoint */}
      <section className="flex flex-col gap-3">
        <h2 className="text-[13px] font-medium text-muted">Local API</h2>
        <Card className="gap-0 p-0">
          <div className="flex items-center justify-between gap-4 px-5 py-3.5">
            <div className="min-w-0 flex-1">
              <div className="text-xs text-muted">Base URL</div>
              <div className="selectable mt-0.5 truncate font-mono-data text-[13px] text-foreground">
                {state.baseURL}
              </div>
            </div>
            <Tooltip delay={200}>
              <Button
                isIconOnly
                size="sm"
                variant="ghost"
                aria-label="Copy base URL"
                onPress={() =>
                  sendAction({
                    type: "copyText",
                    text: state.baseURL,
                    label: "Copied endpoint",
                  })
                }
              >
                <Copy className="size-3.5 text-muted" />
              </Button>
              <Tooltip.Content>Copy endpoint</Tooltip.Content>
            </Tooltip>
          </div>

          <Separator />

          <div className="flex items-center justify-between gap-4 px-5 py-3.5">
            <div className="min-w-0 flex-1">
              <div className="text-xs text-muted">Model ID</div>
              <div className="selectable mt-0.5 truncate font-mono-data text-[13px] text-foreground">
                {state.selectedModelId}
              </div>
            </div>
            <Tooltip delay={200}>
              <Button
                isIconOnly
                size="sm"
                variant="ghost"
                aria-label="Copy model ID"
                onPress={() =>
                  sendAction({
                    type: "copyText",
                    text: state.selectedModelId,
                    label: "Copied model ID",
                  })
                }
              >
                <Copy className="size-3.5 text-muted" />
              </Button>
              <Tooltip.Content>Copy model ID</Tooltip.Content>
            </Tooltip>
          </div>

          <Separator />

          <div className="flex items-center justify-between gap-4 px-5 py-3.5">
            <div className="min-w-0 flex-1">
              <div className="text-xs text-muted">Quick Test</div>
              <div className="mt-0.5 truncate font-mono-data text-[13px] text-foreground">
                POST {state.baseURL}/chat/completions
              </div>
            </div>
            <Button
              size="sm"
              variant="outline"
              onPress={() =>
                sendAction({
                  type: "copyText",
                  text: curlSnippet,
                  label: "Copied curl command",
                })
              }
            >
              Copy curl
            </Button>
          </div>
        </Card>
      </section>
    </div>
  );
};

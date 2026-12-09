import React from "react";
import { ArrowRotateRight, Copy } from "@gravity-ui/icons";
import {
  Button,
  Chip,
  ScrollShadow,
  Separator,
  Tooltip,
} from "@heroui/react";
import { type FlintState, sendAction } from "../bridge";

interface AgentsViewProps {
  state: FlintState;
}

export const AgentsView: React.FC<AgentsViewProps> = ({ state }) => {
  const curlSnippet = `curl ${state.baseURL}/chat/completions \\\n  -H "Authorization: Bearer ${state.apiKey}" \\\n  -H "Content-Type: application/json" \\\n  -d '{"model":"${state.selectedModelId}","messages":[{"role":"user","content":"Hello"}]}'`;

  return (
    <>
      {/* Sheet Toolbar */}
      <div className="flex min-h-[68px] items-center justify-between px-6 pt-5 pb-4">
        <h1 className="text-foreground text-base leading-normal font-semibold">
          Agents
        </h1>
        <Tooltip delay={200}>
          <Button
            isIconOnly
            aria-label="Refresh status"
            className="text-muted hover:text-foreground"
            size="sm"
            variant="ghost"
            onPress={() => sendAction({ type: "refresh" })}
          >
            <ArrowRotateRight className="size-4" />
          </Button>
          <Tooltip.Content>Refresh status</Tooltip.Content>
        </Tooltip>
      </div>

      <ScrollShadow hideScrollBar className="min-h-0 flex-1 overflow-y-auto px-6 pb-6">
        <div className="flex flex-col gap-6">
          {/* Coding Agents & CLI */}
          <div className="flex flex-col gap-4">
            {/* OpenCode */}
            <div className="flex items-center justify-between gap-4">
              <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                <div className="flex items-center gap-2">
                  <span className="text-foreground text-sm font-medium">
                    OpenCode
                  </span>
                  {state.opencode.configured ? (
                    <Chip color="success" size="sm" variant="soft">
                      Connected
                    </Chip>
                  ) : state.opencode.installed ? (
                    <Chip color="accent" size="sm" variant="soft">
                      Detected
                    </Chip>
                  ) : null}
                </div>
                <p className="text-muted truncate text-xs">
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
                  variant={state.opencode.configured ? "tertiary" : "primary"}
                  onPress={() =>
                    sendAction({
                      type: "configureIntegration",
                      target: "opencode",
                    })
                  }
                >
                  {state.opencode.configured ? "Sync" : "Connect"}
                </Button>
              </div>
            </div>

            <Separator />

            {/* Pi */}
            <div className="flex items-center justify-between gap-4">
              <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                <div className="flex items-center gap-2">
                  <span className="text-foreground text-sm font-medium">Pi</span>
                  {state.pi.configured ? (
                    <Chip color="success" size="sm" variant="soft">
                      Connected
                    </Chip>
                  ) : state.pi.installed ? (
                    <Chip color="accent" size="sm" variant="soft">
                      Detected
                    </Chip>
                  ) : null}
                </div>
                <p className="text-muted truncate text-xs">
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
                    onPress={() =>
                      sendAction({ type: "launchClient", client: "pi" })
                    }
                  >
                    Open
                  </Button>
                )}
                <Button
                  size="sm"
                  variant={state.pi.configured ? "tertiary" : "primary"}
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
            <div className="flex items-center justify-between gap-4">
              <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                <div className="flex items-center gap-2">
                  <span className="text-foreground text-sm font-medium">
                    Command line
                  </span>
                  {state.cliInstalled && (
                    <Chip color="success" size="sm" variant="soft">
                      Installed
                    </Chip>
                  )}
                </div>
                <p className="text-muted font-mono-data truncate text-xs">
                  {state.cliInstalled
                    ? "flint available in PATH"
                    : "Symlinks ~/.local/bin/flint"}
                </p>
              </div>
              {!state.cliInstalled && (
                <Button
                  size="sm"
                  variant="tertiary"
                  onPress={() => sendAction({ type: "installCLI" })}
                >
                  Install
                </Button>
              )}
            </div>
          </div>

          <Separator />

          {/* Local API Endpoint */}
          <div className="flex flex-col gap-3">
            <span className="text-foreground text-sm font-medium">Local API</span>
            <div className="bg-surface-secondary flex flex-col gap-3 rounded-2xl p-4">
              <div className="flex items-center justify-between gap-3">
                <div className="min-w-0 flex-1">
                  <div className="text-muted text-xs">Base URL</div>
                  <div className="text-foreground selectable font-mono-data mt-0.5 truncate text-sm">
                    {state.baseURL}
                  </div>
                </div>
                <Tooltip delay={200}>
                  <Button
                    isIconOnly
                    aria-label="Copy base URL"
                    className="text-muted hover:text-foreground"
                    size="sm"
                    variant="ghost"
                    onPress={() =>
                      sendAction({
                        type: "copyText",
                        text: state.baseURL,
                        label: "Copied endpoint",
                      })
                    }
                  >
                    <Copy className="size-4" />
                  </Button>
                  <Tooltip.Content>Copy endpoint</Tooltip.Content>
                </Tooltip>
              </div>

              <Separator />

              <div className="flex items-center justify-between gap-3">
                <div className="min-w-0 flex-1">
                  <div className="text-muted text-xs">Model ID</div>
                  <div className="text-foreground selectable font-mono-data mt-0.5 truncate text-sm">
                    {state.selectedModelId}
                  </div>
                </div>
                <Tooltip delay={200}>
                  <Button
                    isIconOnly
                    aria-label="Copy model ID"
                    className="text-muted hover:text-foreground"
                    size="sm"
                    variant="ghost"
                    onPress={() =>
                      sendAction({
                        type: "copyText",
                        text: state.selectedModelId,
                        label: "Copied model ID",
                      })
                    }
                  >
                    <Copy className="size-4" />
                  </Button>
                  <Tooltip.Content>Copy model ID</Tooltip.Content>
                </Tooltip>
              </div>

              <Separator />

              <div className="flex items-center justify-between gap-3">
                <div className="min-w-0 flex-1">
                  <div className="text-muted text-xs">Quick test</div>
                  <div className="text-foreground font-mono-data mt-0.5 truncate text-xs">
                    POST {state.baseURL}/chat/completions
                  </div>
                </div>
                <Button
                  size="sm"
                  variant="tertiary"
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
            </div>
          </div>
        </div>
      </ScrollShadow>
    </>
  );
};

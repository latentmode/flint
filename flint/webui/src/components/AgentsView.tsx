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
      {/* Sheet Header — consistent 56px height across all views */}
      <div className="flex min-h-[56px] items-center justify-between px-5 py-3">
        <h1 className="text-foreground text-[15px] leading-none font-semibold tracking-[-0.01em]">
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

      <ScrollShadow hideScrollBar className="min-h-0 flex-1 overflow-y-auto px-5 pb-5">
        <div className="flex flex-col gap-5">
          {/* Coding Agents & CLI */}
          <div className="flex flex-col gap-3.5">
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
              <div className="flex shrink-0 items-center gap-1.5">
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
              <div className="flex shrink-0 items-center gap-1.5">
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

            {/* T3 Code */}
            <div className="flex items-center justify-between gap-4">
              <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                <div className="flex items-center gap-2">
                  <span className="text-foreground text-sm font-medium">
                    T3 Code
                  </span>
                  {state.t3code.configured ? (
                    <Chip color="success" size="sm" variant="soft">
                      Connected
                    </Chip>
                  ) : state.t3code.installed ? (
                    <Chip color="accent" size="sm" variant="soft">
                      Detected
                    </Chip>
                  ) : null}
                </div>
                <p className="text-muted truncate text-xs">
                  {state.t3code.configured
                    ? "Connected via OpenCode & Pi in ~/.t3/userdata/settings.json"
                    : "Syncs Flint into T3 Code via OpenCode & Pi"}
                </p>
              </div>
              <div className="flex shrink-0 items-center gap-1.5">
                {state.t3code.installed && (
                  <Button
                    size="sm"
                    variant="ghost"
                    onPress={() =>
                      sendAction({ type: "launchClient", client: "t3code" })
                    }
                  >
                    Open
                  </Button>
                )}
                <Button
                  size="sm"
                  variant={state.t3code.configured ? "tertiary" : "primary"}
                  onPress={() =>
                    sendAction({
                      type: "configureIntegration",
                      target: "t3code",
                    })
                  }
                >
                  {state.t3code.configured ? "Sync" : "Connect"}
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
          <div className="flex flex-col gap-2.5">
            <span className="text-foreground text-[13px] font-medium">
              Local API
            </span>
            <div className="bg-surface-secondary flex flex-col gap-2.5 rounded-2xl px-4 py-3">
              <div className="flex items-center justify-between gap-3">
                <div className="min-w-0 flex-1">
                  <div className="text-muted text-[11px]">Base URL</div>
                  <div className="text-foreground selectable font-mono-data mt-0.5 truncate text-[13px]">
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
                  <div className="text-muted text-[11px]">Model ID</div>
                  <div className="text-foreground selectable font-mono-data mt-0.5 truncate text-[13px]">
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
                  <div className="text-muted text-[11px]">Quick test</div>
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

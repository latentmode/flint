import React, { useState } from "react";
import {
  ArrowDownToLine,
  FolderOpen,
  FolderPlus,
  TrashBin,
  Xmark,
} from "@gravity-ui/icons";
import {
  Button,
  Chip,
  Description,
  Input,
  ProgressBar,
  ScrollShadow,
  Separator,
  Switch,
  Tooltip,
} from "@heroui/react";
import {
  type DownloadState,
  type FlintState,
  type LocalModelEntry,
  formatBytes,
  formatSpeed,
  sendAction,
} from "../bridge";

interface ModelsViewProps {
  state: FlintState;
}

const DownloadProgressBlock: React.FC<{ dl: DownloadState }> = ({ dl }) => {
  const pct = Math.max(0, Math.min(100, dl.pct));
  const speed = formatSpeed(dl.speedBps);
  const progressText =
    dl.totalBytes > 0
      ? `${formatBytes(dl.downloadedBytes)} / ${formatBytes(dl.totalBytes)}`
      : dl.phase;

  return (
    <div className="flex flex-col gap-2 pt-1.5">
      <div className="flex items-center justify-between gap-3">
        <span className="text-muted font-mono-data text-xs">
          {progressText}
          {speed ? ` · ${speed}` : ""}
        </span>
        <div className="flex items-center gap-2">
          <span className="text-foreground font-mono-data text-xs font-medium">
            {Math.round(pct)}%
          </span>
          <Button
            size="sm"
            variant="ghost"
            onPress={() => sendAction({ type: "cancelDownload" })}
          >
            Cancel
          </Button>
        </div>
      </div>
      <ProgressBar aria-label="Download progress" color="accent" size="sm" value={pct}>
        <ProgressBar.Track>
          <ProgressBar.Fill />
        </ProgressBar.Track>
      </ProgressBar>
    </div>
  );
};

export const ModelsView: React.FC<ModelsViewProps> = ({ state }) => {
  const [hfInput, setHfInput] = useState("");
  const [confirmRemoveId, setConfirmRemoveId] = useState<string | null>(null);

  const featuredInstalled = state.installedModels.find(
    (m) => m.id === state.featuredModelId
  );
  const featuredActive =
    Boolean(featuredInstalled) && state.selectedModelId === state.featuredModelId;
  const featuredDownloading =
    state.activeDownload?.repoId === state.featuredModelId
      ? state.activeDownload
      : null;

  const otherModels = state.installedModels.filter(
    (m) => m.id !== state.featuredModelId
  );

  const draftDownloading =
    state.activeDownload?.repoId === state.defaultDraftRepo
      ? state.activeDownload
      : null;

  const customDownloading =
    state.activeDownload &&
    state.activeDownload.repoId !== state.featuredModelId &&
    state.activeDownload.repoId !== state.defaultDraftRepo
      ? state.activeDownload
      : null;

  const anyDownloading = state.activeDownload !== null;

  const triggerDownload = () => {
    const trimmed = hfInput.trim();
    if (!trimmed || anyDownloading) return;
    sendAction({ type: "downloadModel", input: trimmed });
    setHfInput("");
  };

  const handleDownloadSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    triggerDownload();
  };

  const handleRemove = (model: LocalModelEntry) => {
    if (confirmRemoveId === model.id) {
      sendAction({
        type: "removeModel",
        id: model.id,
        deleteFiles: model.canDeleteFiles,
      });
      setConfirmRemoveId(null);
    } else {
      setConfirmRemoveId(model.id);
    }
  };

  return (
    <>
      {/* Sheet Header — consistent 56px height across all views */}
      <div className="flex min-h-[56px] items-center justify-between px-5 py-3">
        <h1 className="text-foreground text-[15px] leading-none font-semibold tracking-[-0.01em]">
          Models
        </h1>
        <Button
          size="sm"
          variant="tertiary"
          onPress={() => sendAction({ type: "importLocal" })}
        >
          <FolderPlus className="size-3.5" />
          Import local
        </Button>
      </div>

      <ScrollShadow hideScrollBar className="min-h-0 flex-1 overflow-y-auto px-5 pb-5">
        <div className="flex flex-col gap-5">
          {/* Curated Default Model */}
          <div className="bg-surface-secondary flex flex-col gap-2 rounded-2xl px-4 py-3.5">
            <div className="flex items-center justify-between gap-4">
              <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                <div className="flex items-center gap-2">
                  <span className="text-foreground truncate text-sm font-medium">
                    {state.featuredModelName}
                  </span>
                  {featuredActive && (
                    <Chip color="success" size="sm" variant="soft">
                      Active
                    </Chip>
                  )}
                </div>
                <Description className="text-muted flex items-center gap-2 text-xs">
                  <span className="font-mono-data truncate">
                    {state.featuredModelId}
                  </span>
                  <span aria-hidden="true">·</span>
                  <span className="font-mono-data shrink-0">
                    {featuredInstalled?.size || state.featuredModelSizeHint}
                  </span>
                </Description>
              </div>

              <div className="flex shrink-0 items-center gap-1.5">
                {featuredDownloading ? null : featuredInstalled ? (
                  <>
                    {!featuredActive && (
                      <Button
                        size="sm"
                        variant="tertiary"
                        onPress={() =>
                          sendAction({
                            type: "selectModel",
                            id: state.featuredModelId,
                          })
                        }
                      >
                        Use
                      </Button>
                    )}
                    <Tooltip delay={200}>
                      <Button
                        isIconOnly
                        aria-label="Reveal in Finder"
                        className="text-muted hover:text-foreground"
                        size="sm"
                        variant="ghost"
                        onPress={() =>
                          sendAction({
                            type: "revealInFinder",
                            path: featuredInstalled.path,
                          })
                        }
                      >
                        <FolderOpen className="size-4" />
                      </Button>
                      <Tooltip.Content>Reveal in Finder</Tooltip.Content>
                    </Tooltip>
                    {confirmRemoveId === featuredInstalled.id ? (
                      <div className="flex items-center gap-1.5">
                        <Button
                          size="sm"
                          variant="danger-soft"
                          onPress={() => handleRemove(featuredInstalled)}
                        >
                          {featuredInstalled.canDeleteFiles ? "Delete" : "Remove"}
                        </Button>
                        <Button
                          size="sm"
                          variant="ghost"
                          onPress={() => setConfirmRemoveId(null)}
                        >
                          Cancel
                        </Button>
                      </div>
                    ) : (
                      <Tooltip delay={200}>
                        <Button
                          isIconOnly
                          aria-label={
                            featuredInstalled.canDeleteFiles
                              ? "Delete model"
                              : "Remove from list"
                          }
                          className="text-muted hover:text-foreground"
                          size="sm"
                          variant="ghost"
                          onPress={() => handleRemove(featuredInstalled)}
                        >
                          <TrashBin className="size-4" />
                        </Button>
                        <Tooltip.Content>
                          {featuredInstalled.canDeleteFiles
                            ? "Delete model"
                            : "Remove from list"}
                        </Tooltip.Content>
                      </Tooltip>
                    )}
                  </>
                ) : (
                  <Button
                    isDisabled={anyDownloading}
                    size="sm"
                    onPress={() =>
                      sendAction({
                        type: "downloadModel",
                        input: state.featuredModelId,
                      })
                    }
                  >
                    <ArrowDownToLine className="size-3.5" />
                    Download
                  </Button>
                )}
              </div>
            </div>

            {featuredDownloading && (
              <DownloadProgressBlock dl={featuredDownloading} />
            )}
          </div>

          <Separator />

          {/* Add from Hugging Face */}
          <div className="flex flex-col gap-2.5">
            <span className="text-foreground text-[13px] font-medium">
              Add from Hugging Face
            </span>
            <form
              onSubmit={handleDownloadSubmit}
              className="flex items-center gap-2"
            >
              <Input
                aria-label="Hugging Face URL or owner/repo"
                className="flex-1"
                disabled={anyDownloading}
                placeholder="Paste Hugging Face URL or owner/repo"
                value={hfInput}
                variant="secondary"
                onChange={(e) => {
                  setHfInput(e.target.value);
                  if (state.downloadError) {
                    sendAction({ type: "clearDownloadError" });
                  }
                }}
              />
              <Button
                className="shrink-0"
                isDisabled={!hfInput.trim() || anyDownloading}
                variant="tertiary"
                onPress={triggerDownload}
              >
                Download
              </Button>
            </form>

            {state.downloadError && (
              <div
                className="bg-danger-soft text-danger-soft-foreground flex items-center justify-between gap-2 rounded-xl px-3 py-2 text-xs"
                role="alert"
              >
                <span>{state.downloadError}</span>
                <Button
                  isIconOnly
                  aria-label="Dismiss error"
                  size="sm"
                  variant="ghost"
                  onPress={() => sendAction({ type: "clearDownloadError" })}
                >
                  <Xmark className="size-3.5" />
                </Button>
              </div>
            )}

            {customDownloading && (
              <div className="bg-surface-secondary flex flex-col gap-1 rounded-2xl px-4 py-3">
                <span className="text-foreground font-mono-data truncate text-xs font-medium">
                  {customDownloading.repoId}
                </span>
                <DownloadProgressBlock dl={customDownloading} />
              </div>
            )}
          </div>

          {/* Additional Installed / Imported Models */}
          {otherModels.length > 0 && (
            <>
              <Separator />
              <div className="flex flex-col gap-2">
                <div className="flex items-center justify-between">
                  <span className="text-foreground text-[13px] font-medium">
                    Library
                  </span>
                  <span className="text-muted font-mono-data text-xs">
                    {otherModels.length}
                  </span>
                </div>

                <div className="flex flex-col gap-1.5">
                  {otherModels.map((model) => {
                    const isSelected = model.id === state.selectedModelId;
                    const isConfirming = confirmRemoveId === model.id;

                    return (
                      <div
                        key={model.id}
                        className="bg-surface-secondary/60 flex items-center justify-between gap-3 rounded-2xl px-3.5 py-2.5"
                      >
                        <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                          <div className="flex items-center gap-2">
                            <span className="text-foreground truncate text-[13px] font-medium">
                              {model.name}
                            </span>
                            {model.imported && (
                              <Chip size="sm" variant="soft">
                                Local
                              </Chip>
                            )}
                          </div>
                          <span className="text-muted font-mono-data truncate text-xs">
                            {model.id}
                          </span>
                        </div>

                        <div className="flex shrink-0 items-center gap-1.5">
                          {model.size && (
                            <span className="text-muted font-mono-data mr-1 text-xs">
                              {model.size}
                            </span>
                          )}

                          {isSelected ? (
                            <Chip color="success" size="sm" variant="soft">
                              Active
                            </Chip>
                          ) : (
                            <Button
                              size="sm"
                              variant="tertiary"
                              onPress={() =>
                                sendAction({ type: "selectModel", id: model.id })
                              }
                            >
                              Use
                            </Button>
                          )}

                          <Tooltip delay={200}>
                            <Button
                              isIconOnly
                              aria-label="Reveal in Finder"
                              className="text-muted hover:text-foreground"
                              size="sm"
                              variant="ghost"
                              onPress={() =>
                                sendAction({
                                  type: "revealInFinder",
                                  path: model.path,
                                })
                              }
                            >
                              <FolderOpen className="size-4" />
                            </Button>
                            <Tooltip.Content>Reveal in Finder</Tooltip.Content>
                          </Tooltip>

                          {isConfirming ? (
                            <div className="flex items-center gap-1.5">
                              <Button
                                size="sm"
                                variant="danger-soft"
                                onPress={() => handleRemove(model)}
                              >
                                {model.canDeleteFiles ? "Delete" : "Remove"}
                              </Button>
                              <Button
                                size="sm"
                                variant="ghost"
                                onPress={() => setConfirmRemoveId(null)}
                              >
                                Cancel
                              </Button>
                            </div>
                          ) : (
                            <Tooltip delay={200}>
                              <Button
                                isIconOnly
                                aria-label="Remove model"
                                className="text-muted hover:text-foreground"
                                size="sm"
                                variant="ghost"
                                onPress={() => handleRemove(model)}
                              >
                                <TrashBin className="size-4" />
                              </Button>
                              <Tooltip.Content>
                                {model.canDeleteFiles
                                  ? "Delete model"
                                  : "Remove from list"}
                              </Tooltip.Content>
                            </Tooltip>
                          )}
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            </>
          )}

          <Separator />

          {/* Speculative Drafter */}
          <div className="flex flex-col gap-2">
            <div className="flex items-center justify-between gap-4">
              <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                <div className="flex items-center gap-2">
                  <span className="text-foreground text-[13px] font-medium">
                    Speculative drafter
                  </span>
                  {state.draftInstalled && (
                    <Chip color="success" size="sm" variant="soft">
                      Ready
                    </Chip>
                  )}
                </div>
                <span className="text-muted font-mono-data truncate text-xs">
                  {state.defaultDraftRepo}
                </span>
              </div>

              <div className="flex shrink-0 items-center gap-3">
                {!state.draftInstalled && !draftDownloading && (
                  <Button
                    isDisabled={anyDownloading}
                    size="sm"
                    variant="tertiary"
                    onPress={() =>
                      sendAction({
                        type: "downloadModel",
                        input: state.defaultDraftRepo,
                      })
                    }
                  >
                    Download
                  </Button>
                )}

                <Switch
                  aria-label="Enable speculative decoding"
                  isSelected={state.speculativeEnabled}
                  size="sm"
                  onChange={(v) =>
                    sendAction({ type: "setSpeculative", value: v })
                  }
                >
                  <Switch.Control>
                    <Switch.Thumb />
                  </Switch.Control>
                </Switch>
              </div>
            </div>

            {draftDownloading && <DownloadProgressBlock dl={draftDownloading} />}
          </div>
        </div>
      </ScrollShadow>
    </>
  );
};

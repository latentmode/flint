import React, { useState } from "react";
import {
  ArrowDownToLine,
  ArrowRotateRight,
  FolderOpen,
  FolderPlus,
  Pause,
  Play,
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
  type PartialDownloadEntry,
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
        <div className="flex min-w-0 flex-col gap-0.5">
          {dl.retrying && dl.statusDetail ? (
            <span className="text-warning truncate text-xs font-medium">
              {dl.statusDetail}
            </span>
          ) : (
            <span className="text-muted font-mono-data truncate text-xs">
              {progressText}
              {speed ? ` · ${speed}` : ""}
            </span>
          )}
          {dl.retrying && dl.totalBytes > 0 && (
            <span className="text-muted font-mono-data text-[11px]">
              {progressText} saved
            </span>
          )}
        </div>

        <div className="flex shrink-0 items-center gap-1.5">
          <span className="text-foreground font-mono-data mr-1 text-xs font-medium">
            {Math.round(pct)}%
          </span>
          <Button
            size="sm"
            variant="tertiary"
            onPress={() => sendAction({ type: "pauseDownload" })}
          >
            <Pause className="size-3" />
            Pause
          </Button>
          <Tooltip delay={200}>
            <Button
              isIconOnly
              aria-label="Cancel and delete partial download"
              className="text-muted hover:text-foreground"
              size="sm"
              variant="ghost"
              onPress={() => sendAction({ type: "cancelDownload" })}
            >
              <Xmark className="size-3.5" />
            </Button>
            <Tooltip.Content>Cancel and delete partial download</Tooltip.Content>
          </Tooltip>
        </div>
      </div>

      <ProgressBar
        aria-label="Download progress"
        color={dl.retrying ? "warning" : "accent"}
        size="sm"
        value={pct}
      >
        <ProgressBar.Track>
          <ProgressBar.Fill />
        </ProgressBar.Track>
      </ProgressBar>
    </div>
  );
};

const PartialProgressBlock: React.FC<{ partial: PartialDownloadEntry }> = ({
  partial,
}) => {
  const hasTotal = partial.totalBytes > 0;
  const pct = hasTotal
    ? Math.max(0, Math.min(99.9, (100 * partial.downloadedBytes) / partial.totalBytes))
    : 0;

  return (
    <div className="flex flex-col gap-1.5 pt-1">
      <div className="flex items-center justify-between gap-2">
        <span className="text-muted font-mono-data text-xs">
          {hasTotal
            ? `${formatBytes(partial.downloadedBytes)} / ${formatBytes(partial.totalBytes)} downloaded`
            : `${formatBytes(partial.downloadedBytes)} on disk · incomplete download`}
        </span>
        {hasTotal && (
          <span className="text-muted font-mono-data text-xs">
            {Math.round(pct)}%
          </span>
        )}
      </div>
      {hasTotal && (
        <ProgressBar
          aria-label="Paused download progress"
          color="warning"
          size="sm"
          value={pct}
        >
          <ProgressBar.Track>
            <ProgressBar.Fill />
          </ProgressBar.Track>
        </ProgressBar>
      )}
    </div>
  );
};

export const ModelsView: React.FC<ModelsViewProps> = ({ state }) => {
  const [hfInput, setHfInput] = useState("");
  const [confirmRemoveId, setConfirmRemoveId] = useState<string | null>(null);

  const installedById = new Map(state.installedModels.map((m) => [m.id, m]));
  const partialById = new Map(state.partialDownloads.map((p) => [p.id, p]));
  const catalogIds = new Set(state.catalogModels.map((c) => c.id));
  catalogIds.add(state.featuredModelId);

  const featuredInstalled = installedById.get(state.featuredModelId);
  const featuredPartial = partialById.get(state.featuredModelId);
  const featuredDownloading =
    state.activeDownload?.repoId === state.featuredModelId
      ? state.activeDownload
      : null;

  // All remaining LatentMode Hugging Face checkpoints (fetched live from HF)
  const latentCatalogRest = state.catalogModels.filter(
    (c) => c.id !== state.featuredModelId
  );

  // Additional non-LatentMode local/HF models (never duplicate featured or catalog)
  const otherModels = state.installedModels.filter((m) => !catalogIds.has(m.id));

  // Partial downloads for custom HF repos (not in LatentMode catalog and not drafter)
  const customPartials = state.partialDownloads.filter(
    (p) =>
      !catalogIds.has(p.id) &&
      p.id !== state.defaultDraftRepo &&
      state.activeDownload?.repoId !== p.id
  );

  const draftPartial = partialById.get(state.defaultDraftRepo);
  const draftDownloading =
    state.activeDownload?.repoId === state.defaultDraftRepo
      ? state.activeDownload
      : null;

  const customDownloading =
    state.activeDownload &&
    !catalogIds.has(state.activeDownload.repoId) &&
    state.activeDownload.repoId !== state.defaultDraftRepo
      ? state.activeDownload
      : null;

  const anyDownloading = Boolean(state.activeDownload);
  const isFirstRun = state.installedModels.length === 0;
  const preferCompact = state.physicalMemoryGB > 0 && state.physicalMemoryGB <= 24;
  const recommendedId = preferCompact
    ? "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent"
    : state.featuredModelId;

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

  const renderPartialActions = (
    partial: PartialDownloadEntry,
    emphasize: boolean
  ) => (
    <>
      <Button
        isDisabled={anyDownloading}
        size="sm"
        variant={emphasize ? "primary" : "tertiary"}
        onPress={() => sendAction({ type: "resumeDownload", id: partial.id })}
      >
        <Play className="size-3" />
        Resume
      </Button>
      <Tooltip delay={200}>
        <Button
          isIconOnly
          aria-label="Delete partial download"
          className="text-muted hover:text-foreground"
          size="sm"
          variant="ghost"
          onPress={() => sendAction({ type: "discardDownload", id: partial.id })}
        >
          <TrashBin className="size-4" />
        </Button>
        <Tooltip.Content>Delete partial download</Tooltip.Content>
      </Tooltip>
    </>
  );

  const renderInstalledActions = (model: LocalModelEntry) => {
    const isSelected = model.id === state.selectedModelId;
    const isConfirming = confirmRemoveId === model.id;

    return (
      <>
        {isSelected ? (
          <Chip color="success" size="sm" variant="soft">
            Active
          </Chip>
        ) : (
          <Button
            size="sm"
            variant="tertiary"
            onPress={() => sendAction({ type: "selectModel", id: model.id })}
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
            onPress={() => sendAction({ type: "revealInFinder", path: model.path })}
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
              aria-label={model.canDeleteFiles ? "Delete model" : "Remove from list"}
              className="text-muted hover:text-foreground"
              size="sm"
              variant="ghost"
              onPress={() => handleRemove(model)}
            >
              <TrashBin className="size-4" />
            </Button>
            <Tooltip.Content>
              {model.canDeleteFiles ? "Delete model" : "Remove from list"}
            </Tooltip.Content>
          </Tooltip>
        )}
      </>
    );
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
          {/* Concise first-run guidance — disappears automatically once a model is installed */}
          {isFirstRun && !anyDownloading && state.partialDownloads.length === 0 && (
            <div className="bg-surface-secondary/70 text-muted flex items-center justify-between gap-3 rounded-2xl px-4 py-3 text-xs leading-relaxed">
              <span>
                <strong className="text-foreground font-medium">Get started:</strong>{" "}
                Download a model below (or click <strong className="text-foreground font-medium">Import local</strong> for an existing folder or .gguf file), then click <strong className="text-foreground font-medium">Start server</strong>.
              </span>
            </div>
          )}

          {/* Curated Default Model */}
          <div className="bg-surface-secondary flex flex-col gap-2 rounded-2xl px-4 py-3.5">
            <div className="flex items-center justify-between gap-4">
              <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                <div className="flex items-center gap-2">
                  <span className="text-foreground truncate text-sm font-medium">
                    {state.featuredModelName}
                  </span>
                  {!featuredDownloading && featuredPartial && !featuredInstalled && (
                    <Chip color="warning" size="sm" variant="soft">
                      {featuredPartial.totalBytes > 0 ? "Paused" : "Incomplete"}
                    </Chip>
                  )}
                  {isFirstRun &&
                    !featuredPartial &&
                    recommendedId === state.featuredModelId && (
                      <Chip color="accent" size="sm" variant="soft">
                        Recommended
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
                  renderInstalledActions(featuredInstalled)
                ) : featuredPartial ? (
                  renderPartialActions(featuredPartial, true)
                ) : (
                  <Button
                    isDisabled={anyDownloading}
                    size="sm"
                    variant={recommendedId === state.featuredModelId ? "primary" : "tertiary"}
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
            {!featuredDownloading && !featuredInstalled && featuredPartial && (
              <PartialProgressBlock partial={featuredPartial} />
            )}
          </div>

          {/* Live LatentMode Hugging Face Catalog */}
          {latentCatalogRest.length > 0 && (
            <>
              <Separator />
              <div className="flex flex-col gap-2">
                <div className="flex items-center justify-between">
                  <span className="text-foreground text-[13px] font-medium">
                    LatentMode
                  </span>
                  <Tooltip delay={200}>
                    <Button
                      isIconOnly
                      aria-label="Refresh LatentMode catalog"
                      className="text-muted hover:text-foreground"
                      isDisabled={state.isLoadingCatalog}
                      size="sm"
                      variant="ghost"
                      onPress={() => sendAction({ type: "refreshCatalog" })}
                    >
                      <ArrowRotateRight className="size-3.5" />
                    </Button>
                    <Tooltip.Content>Refresh from Hugging Face</Tooltip.Content>
                  </Tooltip>
                </div>

                <div className="flex flex-col gap-1.5">
                  {latentCatalogRest.map((item) => {
                    const installed = installedById.get(item.id);
                    const partial = partialById.get(item.id);
                    const downloading =
                      state.activeDownload?.repoId === item.id
                        ? state.activeDownload
                        : null;
                    const sizeLabel = installed?.size || item.sizeHint;

                    return (
                      <div
                        key={item.id}
                        className="bg-surface-secondary/60 flex flex-col gap-1 rounded-2xl px-3.5 py-2.5"
                      >
                        <div className="flex items-center justify-between gap-3">
                          <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                            <div className="flex items-center gap-2">
                              <span className="text-foreground truncate text-[13px] font-medium">
                                {item.name}
                              </span>
                              {!downloading && partial && !installed && (
                                <Chip color="warning" size="sm" variant="soft">
                                  {partial.totalBytes > 0 ? "Paused" : "Incomplete"}
                                </Chip>
                              )}
                              {isFirstRun &&
                                !partial &&
                                recommendedId === item.id && (
                                  <Chip color="accent" size="sm" variant="soft">
                                    Best for {state.physicalMemoryGB} GB
                                  </Chip>
                                )}
                            </div>
                            <div className="text-muted flex items-center gap-2 text-xs">
                              <span className="font-mono-data truncate">
                                {item.id}
                              </span>
                              {sizeLabel && (
                                <>
                                  <span aria-hidden="true">·</span>
                                  <span className="font-mono-data shrink-0">
                                    {sizeLabel}
                                  </span>
                                </>
                              )}
                            </div>
                          </div>

                          <div className="flex shrink-0 items-center gap-1.5">
                            {downloading ? null : installed ? (
                              renderInstalledActions(installed)
                            ) : partial ? (
                              renderPartialActions(partial, true)
                            ) : (
                              <Button
                                isDisabled={anyDownloading}
                                size="sm"
                                variant={
                                  isFirstRun && recommendedId === item.id
                                    ? "primary"
                                    : "tertiary"
                                }
                                onPress={() =>
                                  sendAction({
                                    type: "downloadModel",
                                    input: item.id,
                                  })
                                }
                              >
                                <ArrowDownToLine className="size-3.5" />
                                Download
                              </Button>
                            )}
                          </div>
                        </div>

                        {downloading && <DownloadProgressBlock dl={downloading} />}
                        {!downloading && !installed && partial && (
                          <PartialProgressBlock partial={partial} />
                        )}
                      </div>
                    );
                  })}
                </div>
              </div>
            </>
          )}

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

            {customPartials.map((partial) => (
              <div
                key={partial.id}
                className="bg-surface-secondary/70 flex flex-col gap-1 rounded-2xl px-4 py-3"
              >
                <div className="flex items-center justify-between gap-3">
                  <div className="flex min-w-0 flex-1 items-center gap-2">
                    <span className="text-foreground font-mono-data truncate text-xs font-medium">
                      {partial.id}
                    </span>
                    <Chip color="warning" size="sm" variant="soft">
                      {partial.totalBytes > 0 ? "Paused" : "Incomplete"}
                    </Chip>
                  </div>
                  <div className="flex shrink-0 items-center gap-1.5">
                    {renderPartialActions(partial, false)}
                  </div>
                </div>
                <PartialProgressBlock partial={partial} />
              </div>
            ))}
          </div>

          {/* Additional Installed / Imported Non-LatentMode Models */}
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
                  {otherModels.map((model) => (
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
                        {renderInstalledActions(model)}
                      </div>
                    </div>
                  ))}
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
                  {!state.draftInstalled && !draftDownloading && draftPartial && (
                    <Chip color="warning" size="sm" variant="soft">
                      {draftPartial.totalBytes > 0 ? "Paused" : "Incomplete"}
                    </Chip>
                  )}
                  {!state.draftInstalled && !draftDownloading && !draftPartial && (
                    <Chip color="warning" size="sm" variant="soft">
                      Required
                    </Chip>
                  )}
                </div>
                <span className="text-muted font-mono-data truncate text-xs">
                  {state.defaultDraftRepo}
                </span>
                {!state.draftInstalled && (
                  <span className="text-muted text-xs">
                    Qwen4-35B-A3B models need this 790 MB drafter to start. It
                    downloads automatically after a model, or when you start
                    the server.
                  </span>
                )}
              </div>

              <div className="flex shrink-0 items-center gap-2">
                {!state.draftInstalled && !draftDownloading && (
                  draftPartial ? (
                    renderPartialActions(draftPartial, false)
                  ) : (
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
                  )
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
            {!state.draftInstalled && !draftDownloading && draftPartial && (
              <PartialProgressBlock partial={draftPartial} />
            )}
          </div>
        </div>
      </ScrollShadow>
    </>
  );
};

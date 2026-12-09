import React, { useState } from "react";
import {
  Button,
  Chip,
  Input,
  ProgressBar,
  Separator,
  Surface,
  Switch,
  Tooltip,
} from "@heroui/react";
import {
  Check,
  Download,
  FolderOpen,
  FolderPlus,
  Trash2,
  X,
} from "lucide-react";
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

const DownloadProgressRow: React.FC<{ dl: DownloadState }> = ({ dl }) => {
  const pct = Math.max(0, Math.min(100, dl.pct));
  const speed = formatSpeed(dl.speedBps);
  const progressText =
    dl.totalBytes > 0
      ? `${formatBytes(dl.downloadedBytes)} / ${formatBytes(dl.totalBytes)}`
      : dl.phase;

  return (
    <div className="mt-3 flex flex-col gap-2">
      <div className="flex items-center justify-between gap-2 text-xs">
        <span className="font-mono-data text-muted">
          {progressText}
          {speed ? ` · ${speed}` : ""}
        </span>
        <div className="flex items-center gap-2">
          <span className="font-mono-data font-medium text-foreground">
            {Math.round(pct)}%
          </span>
          <Button
            size="sm"
            variant="ghost"
            className="h-6 min-w-0 px-2 text-xs text-muted hover:text-foreground"
            onPress={() => sendAction({ type: "cancelDownload" })}
          >
            <X className="size-3.5" />
            Cancel
          </Button>
        </div>
      </div>
      <ProgressBar aria-label="Download progress" color="accent" size="sm" value={pct}>
        <ProgressBar.Track className="h-1.5 bg-surface-tertiary">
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

  const handleDownloadSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = hfInput.trim();
    if (!trimmed || anyDownloading) return;
    sendAction({ type: "downloadModel", input: trimmed });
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
    <div className="mx-auto flex w-full max-w-[660px] flex-col gap-6 pb-8">
      {/* Header */}
      <div className="flex items-center justify-between">
        <h1 className="text-[19px] font-semibold tracking-[-0.02em] text-foreground">
          Models
        </h1>
        <Button
          size="sm"
          variant="secondary"
          className="h-8 gap-1.5 rounded-lg border border-border bg-surface px-3 text-xs font-medium text-foreground hover:bg-surface-secondary"
          onPress={() => sendAction({ type: "importLocal" })}
        >
          <FolderPlus className="size-3.5 text-muted" />
          Import Local…
        </Button>
      </div>

      {/* Featured LatentMode Model (only one curated built-in model) */}
      <Surface
        variant="default"
        className="rounded-xl border border-border bg-surface p-4"
      >
        <div className="flex items-center justify-between gap-4">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2">
              <span className="truncate text-[14px] font-medium text-foreground">
                {state.featuredModelName}
              </span>
              {featuredActive && (
                <Chip color="success" size="sm" variant="soft" className="h-5 px-2 text-[11px]">
                  Active
                </Chip>
              )}
            </div>
            <div className="mt-1 flex items-center gap-2 text-xs text-muted">
              <span className="truncate font-mono-data">{state.featuredModelId}</span>
              <span>·</span>
              <span className="shrink-0 font-mono-data">
                {featuredInstalled?.size || state.featuredModelSizeHint}
              </span>
            </div>
          </div>

          <div className="shrink-0">
            {featuredDownloading ? null : featuredInstalled ? (
              featuredActive ? (
                <Tooltip delay={250}>
                  <Button
                    isIconOnly
                    size="sm"
                    variant="ghost"
                    aria-label="Reveal in Finder"
                    className="size-8 rounded-lg text-muted hover:text-foreground"
                    onPress={() =>
                      sendAction({ type: "revealInFinder", path: featuredInstalled.path })
                    }
                  >
                    <FolderOpen className="size-4" />
                  </Button>
                  <Tooltip.Content>Reveal in Finder</Tooltip.Content>
                </Tooltip>
              ) : (
                <Button
                  size="sm"
                  variant="secondary"
                  className="h-8 rounded-lg border border-border bg-surface-secondary px-3 text-xs font-medium"
                  onPress={() =>
                    sendAction({ type: "selectModel", id: state.featuredModelId })
                  }
                >
                  Use
                </Button>
              )
            ) : (
              <Button
                size="sm"
                variant="primary"
                isDisabled={anyDownloading}
                className="h-8 gap-1.5 rounded-lg px-3.5 text-xs font-medium"
                onPress={() =>
                  sendAction({ type: "downloadModel", input: state.featuredModelId })
                }
              >
                <Download className="size-3.5" />
                Download
              </Button>
            )}
          </div>
        </div>

        {featuredDownloading && <DownloadProgressRow dl={featuredDownloading} />}
      </Surface>

      {/* Add from Hugging Face */}
      <div className="flex flex-col gap-2">
        <label
          htmlFor="hf-repo-input"
          className="text-xs font-medium text-muted"
        >
          Add from Hugging Face
        </label>
        <form onSubmit={handleDownloadSubmit} className="flex items-center gap-2">
          <Input
            id="hf-repo-input"
            fullWidth
            value={hfInput}
            onChange={(e) => {
              setHfInput(e.target.value);
              if (state.downloadError) {
                sendAction({ type: "clearDownloadError" });
              }
            }}
            placeholder="Paste Hugging Face URL or owner/repo"
            className="h-9 flex-1 rounded-lg border border-border bg-surface px-3 text-[13px] text-foreground placeholder:text-field-placeholder"
            disabled={anyDownloading}
          />
          <Button
            type="submit"
            size="sm"
            variant="secondary"
            isDisabled={!hfInput.trim() || anyDownloading}
            className="h-9 shrink-0 gap-1.5 rounded-lg border border-border bg-surface px-3.5 text-xs font-medium text-foreground hover:bg-surface-secondary"
          >
            <Download className="size-3.5" />
            Download
          </Button>
        </form>

        {state.downloadError && (
          <div className="flex items-center justify-between rounded-lg border border-danger/30 bg-danger/10 px-3 py-2 text-xs text-danger">
            <span>{state.downloadError}</span>
            <button
              type="button"
              className="ml-2 text-danger/80 hover:text-danger"
              onClick={() => sendAction({ type: "clearDownloadError" })}
              aria-label="Dismiss error"
            >
              <X className="size-3.5" />
            </button>
          </div>
        )}

        {customDownloading && (
          <Surface
            variant="default"
            className="mt-1 rounded-xl border border-border bg-surface px-4 py-3"
          >
            <div className="truncate font-mono-data text-xs font-medium text-foreground">
              {customDownloading.repoId}
            </div>
            <DownloadProgressRow dl={customDownloading} />
          </Surface>
        )}
      </div>

      {/* Installed Models */}
      <div className="flex flex-col gap-2">
        <div className="flex items-center justify-between">
          <span className="text-xs font-medium text-muted">
            Installed
            {state.installedModels.length > 0 && (
              <span className="ml-1.5 font-mono-data text-muted/75">
                {state.installedModels.length}
              </span>
            )}
          </span>
        </div>

        {state.installedModels.length === 0 ? (
          <Surface
            variant="default"
            className="rounded-xl border border-border bg-surface px-4 py-6 text-center text-xs text-muted"
          >
            No models installed yet. Download above or import a local folder or .gguf file.
          </Surface>
        ) : (
          <Surface
            variant="default"
            className="overflow-hidden rounded-xl border border-border bg-surface"
          >
            {state.installedModels.map((model, idx) => {
              const isSelected = model.id === state.selectedModelId;
              const isConfirming = confirmRemoveId === model.id;
              return (
                <React.Fragment key={model.id}>
                  {idx > 0 && <Separator className="bg-separator" />}
                  <div className="flex items-center justify-between gap-3 px-4 py-3 transition-colors hover:bg-surface-secondary/50">
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center gap-2">
                        <span className="truncate text-[13px] font-medium text-foreground">
                          {model.name}
                        </span>
                        {model.imported && (
                          <Chip
                            size="sm"
                            variant="soft"
                            className="h-4 px-1.5 text-[10px] text-muted"
                          >
                            Local
                          </Chip>
                        )}
                      </div>
                      <div className="mt-0.5 truncate font-mono-data text-[11px] text-muted">
                        {model.id}
                      </div>
                    </div>

                    <div className="flex shrink-0 items-center gap-2">
                      {model.size && (
                        <span className="mr-1 font-mono-data text-xs text-muted">
                          {model.size}
                        </span>
                      )}

                      {isSelected ? (
                        <span className="inline-flex h-7 items-center gap-1 rounded-md bg-success/12 px-2.5 text-[11.5px] font-medium text-success">
                          <Check className="size-3" />
                          Active
                        </span>
                      ) : (
                        <Button
                          size="sm"
                          variant="secondary"
                          className="h-7 rounded-md border border-border bg-surface-secondary px-2.5 text-[11.5px] font-medium"
                          onPress={() =>
                            sendAction({ type: "selectModel", id: model.id })
                          }
                        >
                          Use
                        </Button>
                      )}

                      <Tooltip delay={250}>
                        <Button
                          isIconOnly
                          size="sm"
                          variant="ghost"
                          aria-label="Reveal in Finder"
                          className="size-7 rounded-md text-muted hover:text-foreground"
                          onPress={() =>
                            sendAction({ type: "revealInFinder", path: model.path })
                          }
                        >
                          <FolderOpen className="size-3.5" />
                        </Button>
                        <Tooltip.Content>Reveal in Finder</Tooltip.Content>
                      </Tooltip>

                      {isConfirming ? (
                        <div className="flex items-center gap-1">
                          <Button
                            size="sm"
                            variant="danger-soft"
                            className="h-7 rounded-md px-2 text-[11px] font-medium"
                            onPress={() => handleRemove(model)}
                          >
                            {model.canDeleteFiles ? "Delete" : "Remove"}
                          </Button>
                          <Button
                            isIconOnly
                            size="sm"
                            variant="ghost"
                            aria-label="Cancel removal"
                            className="size-7 rounded-md text-muted"
                            onPress={() => setConfirmRemoveId(null)}
                          >
                            <X className="size-3.5" />
                          </Button>
                        </div>
                      ) : (
                        <Tooltip delay={250}>
                          <Button
                            isIconOnly
                            size="sm"
                            variant="ghost"
                            aria-label="Remove model"
                            className="size-7 rounded-md text-muted hover:text-danger"
                            onPress={() => handleRemove(model)}
                          >
                            <Trash2 className="size-3.5" />
                          </Button>
                          <Tooltip.Content>
                            {model.canDeleteFiles ? "Delete model" : "Remove from list"}
                          </Tooltip.Content>
                        </Tooltip>
                      )}
                    </div>
                  </div>
                </React.Fragment>
              );
            })}
          </Surface>
        )}
      </div>

      {/* Speculative Drafter */}
      <div className="flex flex-col gap-2">
        <span className="text-xs font-medium text-muted">Acceleration</span>
        <Surface
          variant="default"
          className="rounded-xl border border-border bg-surface px-4 py-3.5"
        >
          <div className="flex items-center justify-between gap-4">
            <div className="min-w-0 flex-1">
              <div className="flex items-center gap-2">
                <span className="text-[13px] font-medium text-foreground">
                  Speculative drafter
                </span>
                {state.draftInstalled && (
                  <Chip color="success" size="sm" variant="soft" className="h-5 px-2 text-[11px]">
                    Ready
                  </Chip>
                )}
              </div>
              <div className="mt-0.5 truncate font-mono-data text-[11px] text-muted">
                {state.defaultDraftRepo}
              </div>
            </div>

            <div className="flex shrink-0 items-center gap-3">
              {!state.draftInstalled && !draftDownloading && (
                <Button
                  size="sm"
                  variant="secondary"
                  isDisabled={anyDownloading}
                  className="h-7 gap-1.5 rounded-md border border-border bg-surface-secondary px-2.5 text-xs font-medium"
                  onPress={() =>
                    sendAction({ type: "downloadModel", input: state.defaultDraftRepo })
                  }
                >
                  <Download className="size-3" />
                  Download
                </Button>
              )}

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
          </div>

          {draftDownloading && <DownloadProgressRow dl={draftDownloading} />}
        </Surface>
      </div>
    </div>
  );
};

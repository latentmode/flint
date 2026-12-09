import React, { useState } from "react";
import {
  Button,
  Card,
  Chip,
  Input,
  ProgressBar,
  Separator,
  Switch,
  Tooltip,
} from "@heroui/react";
import { FolderOpen, Trash2, X } from "lucide-react";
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
    <div className="flex flex-col gap-2.5 pt-1">
      <div className="flex items-center justify-between gap-3">
        <span className="font-mono-data text-xs text-muted">
          {progressText}
          {speed ? ` · ${speed}` : ""}
        </span>
        <div className="flex items-center gap-2">
          <span className="font-mono-data text-xs font-medium text-foreground">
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

  // Avoid duplicating the featured model in the library list below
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
    <div className="mx-auto flex w-full max-w-[640px] flex-col gap-7">
      {/* Page Header — contextual action only */}
      <div className="flex items-center justify-between gap-4">
        <h1 className="text-[20px] font-semibold tracking-[-0.025em] text-foreground">
          Models
        </h1>
        <Button
          size="sm"
          variant="outline"
          onPress={() => sendAction({ type: "importLocal" })}
        >
          Import Local…
        </Button>
      </div>

      {/* Single Curated LatentMode Model */}
      <Card className="gap-3 p-5">
        <div className="flex items-center justify-between gap-4">
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2.5">
              <span className="truncate text-[14.5px] font-semibold tracking-[-0.01em] text-foreground">
                {state.featuredModelName}
              </span>
              {featuredActive && (
                <Chip color="success" size="sm" variant="soft">
                  Active
                </Chip>
              )}
            </div>
            <div className="mt-1 flex items-center gap-2 text-xs text-muted">
              <span className="truncate font-mono-data">{state.featuredModelId}</span>
              <span aria-hidden="true">·</span>
              <span className="shrink-0 font-mono-data">
                {featuredInstalled?.size || state.featuredModelSizeHint}
              </span>
            </div>
          </div>

          <div className="flex shrink-0 items-center gap-2">
            {featuredDownloading ? null : featuredInstalled ? (
              <>
                {!featuredActive && (
                  <Button
                    size="sm"
                    variant="outline"
                    onPress={() =>
                      sendAction({ type: "selectModel", id: state.featuredModelId })
                    }
                  >
                    Use
                  </Button>
                )}
                <Tooltip delay={200}>
                  <Button
                    isIconOnly
                    size="sm"
                    variant="ghost"
                    aria-label="Reveal in Finder"
                    onPress={() =>
                      sendAction({
                        type: "revealInFinder",
                        path: featuredInstalled.path,
                      })
                    }
                  >
                    <FolderOpen className="size-4 text-muted" />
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
                      size="sm"
                      variant="ghost"
                      aria-label={
                        featuredInstalled.canDeleteFiles
                          ? "Delete model"
                          : "Remove from list"
                      }
                      onPress={() => handleRemove(featuredInstalled)}
                    >
                      <Trash2 className="size-4 text-muted" />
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
                size="sm"
                variant="primary"
                isDisabled={anyDownloading}
                onPress={() =>
                  sendAction({ type: "downloadModel", input: state.featuredModelId })
                }
              >
                Download
              </Button>
            )}
          </div>
        </div>

        {featuredDownloading && <DownloadProgressBlock dl={featuredDownloading} />}
      </Card>

      {/* Add from Hugging Face */}
      <section className="flex flex-col gap-3">
        <h2 className="text-[13px] font-medium text-muted">
          Add from Hugging Face
        </h2>
        <form onSubmit={handleDownloadSubmit} className="flex items-center gap-2.5">
          <Input
            aria-label="Hugging Face URL or owner/repo"
            fullWidth
            value={hfInput}
            onChange={(e) => {
              setHfInput(e.target.value);
              if (state.downloadError) {
                sendAction({ type: "clearDownloadError" });
              }
            }}
            placeholder="Paste Hugging Face URL or owner/repo"
            disabled={anyDownloading}
            className="h-9"
          />
          <Button
            type="submit"
            variant="outline"
            isDisabled={!hfInput.trim() || anyDownloading}
            className="h-9 shrink-0"
          >
            Download
          </Button>
        </form>

        {state.downloadError && (
          <div className="flex items-center justify-between gap-3 rounded-xl bg-danger/10 px-4 py-2.5 text-xs text-danger">
            <span>{state.downloadError}</span>
            <Tooltip delay={200}>
              <Button
                isIconOnly
                size="sm"
                variant="ghost"
                aria-label="Dismiss error"
                onPress={() => sendAction({ type: "clearDownloadError" })}
              >
                <X className="size-3.5 text-danger" />
              </Button>
              <Tooltip.Content>Dismiss</Tooltip.Content>
            </Tooltip>
          </div>
        )}

        {customDownloading && (
          <Card className="gap-2 p-4">
            <div className="truncate font-mono-data text-xs font-medium text-foreground">
              {customDownloading.repoId}
            </div>
            <DownloadProgressBlock dl={customDownloading} />
          </Card>
        )}
      </section>

      {/* Additional Installed / Imported Models (never duplicates featured) */}
      {otherModels.length > 0 && (
        <section className="flex flex-col gap-3">
          <div className="flex items-center gap-2">
            <h2 className="text-[13px] font-medium text-muted">Library</h2>
            <span className="font-mono-data text-xs text-muted/75">
              {otherModels.length}
            </span>
          </div>

          <Card className="gap-0 p-0">
            {otherModels.map((model, idx) => {
              const isSelected = model.id === state.selectedModelId;
              const isConfirming = confirmRemoveId === model.id;

              return (
                <React.Fragment key={model.id}>
                  {idx > 0 && <Separator />}
                  <div className="flex items-center justify-between gap-4 px-5 py-3.5">
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center gap-2">
                        <span className="truncate text-[13.5px] font-medium text-foreground">
                          {model.name}
                        </span>
                        {model.imported && (
                          <Chip size="sm" variant="soft">
                            Local
                          </Chip>
                        )}
                      </div>
                      <div className="mt-0.5 truncate font-mono-data text-xs text-muted">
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
                        <Chip color="success" size="sm" variant="soft">
                          Active
                        </Chip>
                      ) : (
                        <Button
                          size="sm"
                          variant="outline"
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
                          size="sm"
                          variant="ghost"
                          aria-label="Reveal in Finder"
                          onPress={() =>
                            sendAction({ type: "revealInFinder", path: model.path })
                          }
                        >
                          <FolderOpen className="size-4 text-muted" />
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
                            size="sm"
                            variant="ghost"
                            aria-label="Remove model"
                            onPress={() => handleRemove(model)}
                          >
                            <Trash2 className="size-4 text-muted" />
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
                </React.Fragment>
              );
            })}
          </Card>
        </section>
      )}

      {/* Speculative Acceleration */}
      <section className="flex flex-col gap-3">
        <h2 className="text-[13px] font-medium text-muted">Acceleration</h2>
        <Card className="gap-3 p-4">
          <div className="flex items-center justify-between gap-4">
            <div className="min-w-0 flex-1">
              <div className="flex items-center gap-2">
                <span className="text-[13.5px] font-medium text-foreground">
                  Speculative Drafter
                </span>
                {state.draftInstalled && (
                  <Chip color="success" size="sm" variant="soft">
                    Ready
                  </Chip>
                )}
              </div>
              <div className="mt-0.5 truncate font-mono-data text-xs text-muted">
                {state.defaultDraftRepo}
              </div>
            </div>

            <div className="flex shrink-0 items-center gap-3">
              {!state.draftInstalled && !draftDownloading && (
                <Button
                  size="sm"
                  variant="outline"
                  isDisabled={anyDownloading}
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

          {draftDownloading && <DownloadProgressBlock dl={draftDownloading} />}
        </Card>
      </section>
    </div>
  );
};

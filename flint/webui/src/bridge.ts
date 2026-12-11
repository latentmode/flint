export type ServerStatus = "stopped" | "starting" | "running" | "error";
export type AppearanceMode = "dark" | "system" | "light";
export type KvFormat = "int8" | "nvfp4";

export interface LocalModelEntry {
  id: string;
  name: string;
  path: string;
  size: string;
  imported: boolean;
  canDeleteFiles: boolean;
}

export interface CatalogModelEntry {
  id: string;
  name: string;
  description: string;
  sizeHint: string;
  downloadSpec: string;
  downloads: number;
}

export interface DownloadState {
  repoId: string;
  downloadedBytes: number;
  totalBytes: number;
  speedBps: number;
  pct: number;
  phase: string;
  retrying: boolean;
  statusDetail: string;
}

export interface PartialDownloadEntry {
  id: string;
  name: string;
  path: string;
  downloadedBytes: number;
  totalBytes: number;
}

export interface IntegrationState {
  installed: boolean;
  configured: boolean;
}

export type UpdatePhase =
  | "idle"
  | "checking"
  | "upToDate"
  | "available"
  | "downloading"
  | "installing"
  | "error";

export interface UpdateState {
  currentVersion: string;
  latestVersion: string | null;
  releaseURL: string | null;
  assetSizeBytes: number;
  phase: UpdatePhase;
  downloadPct: number;
  downloadedBytes: number;
  totalBytes: number;
  errorMessage: string | null;
}

export interface FlintState {
  featuredModelId: string;
  featuredModelName: string;
  featuredModelDescription: string;
  featuredModelSizeHint: string;
  defaultDraftRepo: string;
  activeDraftSizeHint: string;
  activeDraftFamily: string;
  physicalMemoryGB: number;

  serverStatus: ServerStatus;
  serverError: string | null;
  startupDetail: string;
  selectedModelId: string;
  selectedModelName: string;

  appearance: AppearanceMode;
  visionEnabled: boolean;
  speculativeEnabled: boolean;
  kvFormat: KvFormat;
  port: number;
  maxMemory: string;
  apiKey: string;
  baseURL: string;
  modelsRoot: string;
  extraModelsDir: string;

  liveTps: number;
  sessionTps: number;
  prefillTps: number;
  isGenerating: boolean;
  isPrefilling: boolean;
  tpsHistory: number[];
  totalOutputTokens: number;

  installedModels: LocalModelEntry[];
  catalogModels: CatalogModelEntry[];
  partialDownloads: PartialDownloadEntry[];
  isLoadingCatalog: boolean;
  draftInstalled: boolean;
  activeDownload: DownloadState | null;
  downloadError: string | null;

  opencode: IntegrationState;
  pi: IntegrationState;
  t3code: IntegrationState;
  cliInstalled: boolean;
  update: UpdateState;
  toastMessage: string | null;
  logLines: string[];
}

export type FlintAction =
  | { type: "ready" }
  | { type: "startWindowDrag" }
  | { type: "toggleServer" }
  | { type: "selectModel"; id: string }
  | { type: "downloadModel"; input: string }
  | { type: "pauseDownload" }
  | { type: "resumeDownload"; id: string }
  | { type: "discardDownload"; id: string }
  | { type: "cancelDownload" }
  | { type: "clearDownloadError" }
  | { type: "importLocal" }
  | { type: "removeModel"; id: string; deleteFiles: boolean }
  | { type: "revealInFinder"; path: string }
  | { type: "openModelsFolder" }
  | { type: "clearExtraModelsDir" }
  | { type: "refresh" }
  | { type: "refreshCatalog" }
  | { type: "configureIntegration"; target: "opencode" | "pi" | "t3code" | "all" }
  | { type: "launchClient"; client: "opencode" | "pi" | "t3code" }
  | { type: "installCLI" }
  | { type: "copyText"; text: string; label?: string }
  | { type: "clearLogs" }
  | { type: "setAppearance"; value: AppearanceMode }
  | { type: "setVision"; value: boolean }
  | { type: "setSpeculative"; value: boolean }
  | { type: "setKvFormat"; value: KvFormat }
  | { type: "setPort"; value: number }
  | { type: "setMaxMemory"; value: string }
  | { type: "setApiKey"; value: string }
  | { type: "checkForUpdates" }
  | { type: "installUpdate" }
  | { type: "openReleaseNotes" };

declare global {
  interface Window {
    webkit?: {
      messageHandlers?: {
        flint?: {
          postMessage: (msg: FlintAction) => void;
        };
      };
    };
    __FLINT_STATE__?: (next: FlintState) => void;
  }
}

export const DEFAULT_STATE: FlintState = {
  featuredModelId: "latentmode/Qwen4-35B-A3B-Q4X-min",
  featuredModelName: "Qwen4-35B-A3B-Q4X-min",
  featuredModelDescription:
    "Fast 4-bit coding & general workhorse with vision — best on 36 GB+ Macs.",
  featuredModelSizeHint: "34.4 GB",
  defaultDraftRepo: "incoai/Qwen4-35B-A3B-DFlash2",
  activeDraftSizeHint: "790 MB",
  activeDraftFamily: "Qwen4-35B-A3B",
  physicalMemoryGB: 48,

  serverStatus: "stopped",
  serverError: null,
  startupDetail: "",
  selectedModelId: "latentmode/Qwen4-35B-A3B-Q4X-min",
  selectedModelName: "Qwen4-35B-A3B-Q4X-min",

  appearance: "dark",
  visionEnabled: true,
  speculativeEnabled: true,
  kvFormat: "int8",
  port: 8000,
  maxMemory: "32G",
  apiKey: "1234",
  baseURL: "http://127.0.0.1:8000/v1",
  modelsRoot: "~/.flint/models",
  extraModelsDir: "",

  liveTps: 0,
  sessionTps: 0,
  prefillTps: 0,
  isGenerating: false,
  isPrefilling: false,
  tpsHistory: [],
  totalOutputTokens: 0,

  installedModels: [],
  catalogModels: [
    {
      id: "latentmode/Qwen4-35B-A3B-Q4X-min",
      name: "Qwen4-35B-A3B-Q4X-min",
      description:
        "Fast 4-bit coding & general workhorse with vision — best on 36 GB+ Macs.",
      sizeHint: "34.4 GB",
      downloadSpec: "latentmode/Qwen4-35B-A3B-Q4X-min",
      downloads: 0,
    },
    {
      id: "latentmode/Qwen4-35B-A3B-Q4X-min-heretic",
      name: "Qwen4-35B-A3B-Q4X-min-heretic",
      description:
        "Uncensored 4-bit Qwen 4 — full coding & vision smarts with refusals removed.",
      sizeHint: "34.4 GB",
      downloadSpec: "latentmode/Qwen4-35B-A3B-Q4X-min-heretic",
      downloads: 0,
    },
    {
      id: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent",
      name: "Qwen4-35B-A3B-oQ3e-mtp-coherent",
      description:
        "Compact 3-bit Qwen 4 tuned for 24–32 GB Macs with coherent long context.",
      sizeHint: "31.3 GB",
      downloadSpec: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent",
      downloads: 0,
    },
    {
      id: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic",
      name: "Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic",
      description: "Uncensored compact 3-bit Qwen 4 for 24–32 GB Macs.",
      sizeHint: "31.3 GB",
      downloadSpec: "latentmode/Qwen4-35B-A3B-oQ3e-mtp-coherent-heretic",
      downloads: 0,
    },
    {
      id: "brainnxdomain/Hemmingway-1.5-Unlocked-Core",
      name: "Hemmingway-1.5-Unlocked",
      description:
        "Uncensored 27B literary writer — #1 local prose on EQ-Bench, near-zero AI slop.",
      sizeHint: "16.8 GB",
      downloadSpec:
        "brainnxdomain/Hemmingway-1.5-Unlocked-Core:Hemmingway-1.5-Unlocked-Core-MTP-Q4_K_M.gguf",
      downloads: 0,
    },
  ],
  partialDownloads: [],
  isLoadingCatalog: false,
  draftInstalled: false,
  activeDownload: null,
  downloadError: null,

  opencode: { installed: false, configured: false },
  pi: { installed: false, configured: false },
  t3code: { installed: false, configured: false },
  cliInstalled: false,
  update: {
    currentVersion: "0.0.0",
    latestVersion: null,
    releaseURL: null,
    assetSizeBytes: 0,
    phase: "idle",
    downloadPct: 0,
    downloadedBytes: 0,
    totalBytes: 0,
    errorMessage: null,
  },
  toastMessage: null,
  logLines: [],
};

export function isNativeBridge(): boolean {
  return Boolean(window.webkit?.messageHandlers?.flint);
}

export function sendAction(action: FlintAction): void {
  const handler = window.webkit?.messageHandlers?.flint;
  if (handler) {
    handler.postMessage(action);
  } else if (action.type === "copyText" && navigator.clipboard) {
    void navigator.clipboard.writeText(action.text);
  }
}

export function formatBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return "0 MB";
  const gb = bytes / 1_000_000_000;
  if (gb >= 1) return `${gb.toFixed(1)} GB`;
  const mb = bytes / 1_000_000;
  return `${Math.round(mb)} MB`;
}

export function formatSpeed(bps: number): string {
  if (!Number.isFinite(bps) || bps <= 0) return "";
  const mbs = bps / 1_000_000;
  if (mbs >= 1) return `${mbs.toFixed(1)} MB/s`;
  const kbs = bps / 1_000;
  return `${Math.round(kbs)} KB/s`;
}

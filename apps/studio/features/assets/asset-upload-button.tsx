"use client";

import { useRouter } from "next/navigation";
import { useId, useRef, type ReactNode } from "react";

import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Progress } from "@/components/ui/progress";
import type { Asset, AssetKind } from "@/lib/api/types";
import { ACCEPT_ATTRIBUTE } from "@/lib/assets/policy";

import { useAssetUpload, type UploadState } from "./use-asset-upload";

const PHASE_TEXT: Partial<Record<UploadState["phase"], string>> = {
  checking: "Checking file and computing SHA-256…",
  requesting: "Requesting an upload URL…",
  verifying: "Server is verifying size, checksum and file type…",
};

/**
 * A button that opens the file picker and runs the whole upload pipeline, with progress and
 * errors announced in a live region. `replacesAssetId` uploads a new version (never in place).
 */
export function AssetUploadButton({
  kind,
  label,
  replacesAssetId,
  onUploaded,
  variant = "secondary",
  before,
  after,
}: {
  kind: AssetKind;
  label: string;
  replacesAssetId?: string | null;
  onUploaded: (asset: Asset) => void;
  variant?: "primary" | "secondary";
  /** Controls shown on the same row, before and after the upload button. */
  before?: ReactNode;
  after?: ReactNode;
}) {
  const router = useRouter();
  const inputRef = useRef<HTMLInputElement>(null);
  const statusId = useId();
  const { state, upload, cancel } = useAssetUpload(kind);
  const busy = ["checking", "requesting", "uploading", "verifying"].includes(state.phase);

  async function onFile(file: File | undefined) {
    if (!file) return;
    const asset = await upload(file, replacesAssetId);
    if (inputRef.current) inputRef.current.value = "";
    if (asset) onUploaded(asset);
  }

  return (
    <div className="flex flex-col gap-2">
      <div className="flex flex-wrap items-center gap-2">
        {before}
        <Button
          size="sm"
          variant={variant}
          loading={busy}
          onClick={() => inputRef.current?.click()}
          aria-describedby={statusId}
        >
          {label}
        </Button>
        {state.phase === "uploading" && (
          <Button size="sm" variant="ghost" onClick={cancel}>
            Cancel upload
          </Button>
        )}
        {after}
        <input
          ref={inputRef}
          type="file"
          className="sr-only"
          tabIndex={-1}
          aria-label={`${label} file`}
          accept={ACCEPT_ATTRIBUTE[kind]}
          onChange={(event) => void onFile(event.target.files?.[0])}
        />
      </div>
      <div id={statusId} aria-live="polite" className="flex flex-col gap-2 text-xs text-ink-600">
        {PHASE_TEXT[state.phase] && <p>{PHASE_TEXT[state.phase]}</p>}
        {state.phase === "uploading" && (
          <>
            <Progress value={state.progress} label={`Uploading ${state.fileName}`} />
            <p>
              Uploading {state.fileName}: {Math.round(state.progress * 100)}%
            </p>
          </>
        )}
        {state.phase === "done" && <p>Uploaded and verified: {state.fileName}</p>}
        {state.phase === "failed" && (
          <Alert tone="danger" title={state.message}>
            {state.reasons.length > 0 && (
              <ul className="list-disc pl-4">
                {state.reasons.map((reason) => (
                  <li key={reason}>{reason}</li>
                ))}
              </ul>
            )}
            {state.expired && (
              <Button
                size="sm"
                variant="secondary"
                onClick={() => router.push("/login?reason=expired")}
              >
                Sign in again
              </Button>
            )}
          </Alert>
        )}
      </div>
    </div>
  );
}

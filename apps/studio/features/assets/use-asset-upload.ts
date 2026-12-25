"use client";

import { useCallback, useRef, useState } from "react";

import type { Asset, AssetKind } from "@/lib/api/types";
import { inspectFile } from "@/lib/assets/inspect-file";
import { failureReasonText } from "@/lib/assets/policy";
import { putWithProgress } from "@/lib/assets/put-with-progress";

import { completeUploadAction, requestUploadAction } from "./actions";

export type UploadState =
  | { phase: "idle" }
  | { phase: "checking"; fileName: string }
  | { phase: "requesting"; fileName: string }
  | { phase: "uploading"; fileName: string; progress: number }
  | { phase: "verifying"; fileName: string }
  | { phase: "done"; fileName: string; asset: Asset }
  | { phase: "failed"; fileName?: string; message: string; reasons: string[]; expired?: boolean };

/**
 * check (type, size, SHA-256 in the browser) → upload intent (API) → PUT to presigned URL with
 * progress → complete (API verifies). Returns the ready asset, or null on failure/cancel.
 */
export function useAssetUpload(kind: AssetKind) {
  const [state, setState] = useState<UploadState>({ phase: "idle" });
  const controller = useRef<AbortController | null>(null);

  const upload = useCallback(
    async (file: File, replacesAssetId?: string | null): Promise<Asset | null> => {
      controller.current?.abort();
      const abort = new AbortController();
      controller.current = abort;
      const fileName = file.name;
      const fail = (message: string, reasons: string[] = [], expired = false) => {
        setState({ phase: "failed", fileName, message, reasons, expired });
        return null;
      };

      setState({ phase: "checking", fileName });
      const inspected = await inspectFile(file, kind);
      if (!inspected.ok) return fail("This file cannot be uploaded.", inspected.problems);
      if (abort.signal.aborted) return null;

      setState({ phase: "requesting", fileName });
      const intent = await requestUploadAction({
        kind,
        mimeType: inspected.file.mimeType,
        byteSize: inspected.file.byteSize,
        sha256: inspected.file.sha256,
        replacesAssetId: replacesAssetId ?? null,
        originalFilename: fileName.slice(0, 255) || null,
      });
      if (!intent.ok) return fail(intent.message, [], intent.kind === "expired");
      if (abort.signal.aborted) return null;

      setState({ phase: "uploading", fileName, progress: 0 });
      try {
        await putWithProgress({
          url: intent.data.uploadUrl,
          method: intent.data.uploadMethod,
          headers: intent.data.uploadHeaders,
          body: file,
          signal: abort.signal,
          onProgress: (progress) => setState({ phase: "uploading", fileName, progress }),
        });
      } catch (error) {
        if (error instanceof DOMException && error.name === "AbortError") {
          setState({ phase: "idle" });
          return null;
        }
        return fail(error instanceof Error ? error.message : "The upload failed.");
      }

      setState({ phase: "verifying", fileName });
      const completed = await completeUploadAction(intent.data.assetId);
      if (!completed.ok) return fail(completed.message, [], completed.kind === "expired");
      if (completed.data.status !== "ready") {
        return fail(
          "The server rejected the uploaded file.",
          (completed.data.failureReasons ?? []).map(failureReasonText),
        );
      }
      setState({ phase: "done", fileName, asset: completed.data });
      return completed.data;
    },
    [kind],
  );

  const cancel = useCallback(() => controller.current?.abort(), []);
  const reset = useCallback(() => setState({ phase: "idle" }), []);

  return { state, upload, cancel, reset };
}

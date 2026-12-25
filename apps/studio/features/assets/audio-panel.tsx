"use client";

import { Button } from "@/components/ui/button";
import type { Asset } from "@/lib/api/types";

import { AssetDetails } from "./asset-details";
import { AssetUploadButton } from "./asset-upload-button";

/** Pronunciation audio of a word: preview, details, upload or replace (as a new version). */
export function AudioPanel({
  value,
  savedValue,
  assets,
  onChange,
  onUploaded,
}: {
  value: string | null;
  savedValue: string | null;
  assets: Record<string, Asset>;
  onChange: (assetId: string | null) => void;
  onUploaded: (asset: Asset) => void;
}) {
  const asset = value ? assets[value] : undefined;
  return (
    <div className="flex flex-col gap-3 rounded-lg border border-ink-200 bg-white p-4">
      <h3 className="text-sm font-semibold text-ink-900">Pronunciation audio</h3>
      {!value && <p className="text-sm text-ink-600">No pronunciation audio.</p>}
      {value && !asset && (
        <p className="text-sm text-ink-600">
          Audio asset <code className="font-mono">{value}</code> is attached, but its details could
          not be loaded.
        </p>
      )}
      {asset && (
        <>
          {asset.deliveryUrl ? (
            <audio
              controls
              preload="none"
              src={asset.deliveryUrl}
              aria-label="Pronunciation preview"
              className="w-full"
            />
          ) : (
            <p className="text-sm text-ink-600">The API gave no playback URL for this recording.</p>
          )}
          <AssetDetails asset={asset} />
        </>
      )}
      {value !== savedValue && (
        <p className="text-xs font-medium text-warning-800">
          Not saved yet: save the word to {value ? "attach this recording" : "remove the recording"}
          .
        </p>
      )}
      <AssetUploadButton
        kind="audio"
        label={value ? "Replace audio" : "Upload MP3"}
        replacesAssetId={value && assets[value]?.status === "ready" ? value : null}
        onUploaded={(uploaded) => {
          onUploaded(uploaded);
          onChange(uploaded.id);
        }}
        after={
          value && (
            <Button size="sm" variant="ghost" onClick={() => onChange(null)}>
              Remove audio
            </Button>
          )
        }
      />
      <p className="text-xs text-ink-600">
        MP3 only, up to 5 MB. Replacing creates a new version; the previous recording is kept.
      </p>
    </div>
  );
}

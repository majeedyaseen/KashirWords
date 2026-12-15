"use client";

import { Button } from "@/components/ui/button";
import type { Asset } from "@/lib/api/types";

import { AssetDetails } from "./asset-details";
import { AssetUploadButton } from "./asset-upload-button";

/**
 * Images of a word: preview, details, primary selection, upload and replace (new version).
 * Alt text is shown but cannot be edited yet: contract v0.1 has no way to set it
 * (requested in contract/asset-metadata).
 */
export function ImagesPanel({
  ids,
  primaryId,
  assets,
  onChange,
  onUploaded,
  dirty,
}: {
  ids: string[];
  primaryId: string | null;
  assets: Record<string, Asset>;
  onChange: (ids: string[], primaryId: string | null) => void;
  onUploaded: (asset: Asset) => void;
  dirty: boolean;
}) {
  return (
    <div className="flex flex-col gap-3 rounded-lg border border-ink-200 bg-white p-4">
      <h3 className="text-sm font-semibold text-ink-900">Images</h3>
      {ids.length === 0 && <p className="text-sm text-ink-600">No images.</p>}
      {ids.length > 0 && (
        <ul className="flex flex-col gap-4" aria-label="Word images">
          {ids.map((id, index) => {
            const asset = assets[id];
            const name = `Image ${index + 1}`;
            return (
              <li
                key={id}
                className="flex flex-wrap gap-4 border-t border-ink-100 pt-4 first:border-0 first:pt-0"
              >
                <div className="flex size-24 shrink-0 items-center justify-center overflow-hidden rounded-md border border-ink-200 bg-ink-50">
                  {asset?.deliveryUrl ? (
                    // eslint-disable-next-line @next/next/no-img-element -- API delivery URLs (CDN/presigned) are not known to next/image
                    <img
                      src={asset.deliveryUrl}
                      alt={asset.altText ?? `${name} (no alt text yet)`}
                      className="max-h-full max-w-full object-contain"
                    />
                  ) : (
                    <span className="p-1 text-center text-xs text-ink-500">No preview</span>
                  )}
                </div>
                <div className="flex min-w-0 flex-1 flex-col gap-2">
                  <p className="text-sm font-medium text-ink-900">{name}</p>
                  {asset ? (
                    <AssetDetails asset={asset} />
                  ) : (
                    <p className="text-xs text-ink-600">Details could not be loaded.</p>
                  )}
                  <p className="text-xs text-ink-700">
                    Alt text: {asset?.altText ?? <span className="text-warning-800">none yet</span>}{" "}
                    <span className="rounded border border-current px-1 text-[10px] text-ink-500 uppercase">
                      Editing not yet implemented
                    </span>
                  </p>
                  <AssetUploadButton
                    kind="image"
                    label={`Replace ${name.toLowerCase()}`}
                    replacesAssetId={asset?.status === "ready" ? id : null}
                    onUploaded={(uploaded) => {
                      onUploaded(uploaded);
                      onChange(
                        ids.map((existing) => (existing === id ? uploaded.id : existing)),
                        primaryId === id ? uploaded.id : primaryId,
                      );
                    }}
                    before={
                      <label className="mr-2 flex h-8 items-center gap-2 text-sm">
                        <input
                          type="radio"
                          name="primaryImage"
                          className="size-4 accent-ink-900"
                          checked={primaryId === id}
                          onChange={() => onChange(ids, id)}
                        />
                        Primary image
                      </label>
                    }
                    after={
                      <Button
                        size="sm"
                        variant="ghost"
                        onClick={() => {
                          const rest = ids.filter((existing) => existing !== id);
                          onChange(rest, primaryId === id ? (rest[0] ?? null) : primaryId);
                        }}
                      >
                        Remove {name.toLowerCase()}
                      </Button>
                    }
                  />
                </div>
              </li>
            );
          })}
        </ul>
      )}
      {dirty && (
        <p className="text-xs font-medium text-warning-800">
          Image changes are not saved yet: save the word to apply them.
        </p>
      )}
      <AssetUploadButton
        kind="image"
        label="Upload image"
        onUploaded={(uploaded) => {
          onUploaded(uploaded);
          onChange([...ids, uploaded.id], primaryId ?? uploaded.id);
        }}
      />
      <p className="text-xs text-ink-600">
        PNG, JPEG or WebP, up to 5 MB and 4096 px per side. Replacing creates a new version.
      </p>
    </div>
  );
}

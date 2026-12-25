import type { Asset } from "@/lib/api/types";
import { formatBytes, formatDuration } from "@/lib/assets/format";
import { failureReasonText } from "@/lib/assets/policy";

import { AssetStatusBadge } from "./asset-status-badge";

/** Metadata exactly as the API reports it; unknown values are said to be unknown. */
export function AssetDetails({ asset }: { asset: Asset }) {
  return (
    <div className="flex flex-col gap-1 text-xs text-ink-600">
      <p className="flex flex-wrap items-center gap-x-2 gap-y-1">
        <AssetStatusBadge status={asset.status} />
        <span>{asset.mimeType}</span>
        <span>· {formatBytes(asset.byteSize)}</span>
        {asset.kind === "audio" && (
          <span>
            · {asset.durationMs != null ? formatDuration(asset.durationMs) : "duration unknown"}
          </span>
        )}
        {asset.kind === "image" && (
          <span>
            ·{" "}
            {asset.width != null && asset.height != null
              ? `${asset.width}×${asset.height} px`
              : "dimensions unknown"}
          </span>
        )}
        <span>· Version {asset.version}</span>
      </p>
      {asset.originalFilename && <p className="break-all">File: {asset.originalFilename}</p>}
      <p>
        SHA-256 <code className="font-mono break-all">{asset.sha256.slice(0, 12)}…</code>
      </p>
      {asset.failureReasons && asset.failureReasons.length > 0 && (
        <ul className="list-disc pl-4 text-danger-700">
          {asset.failureReasons.map((reason) => (
            <li key={reason}>{failureReasonText(reason)}</li>
          ))}
        </ul>
      )}
    </div>
  );
}

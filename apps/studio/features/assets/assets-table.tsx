import Link from "next/link";

import { ApiErrorView } from "@/components/ui/api-error-view";
import { buttonVariants } from "@/components/ui/button";
import { DataTable } from "@/components/ui/data-table";
import { FormField } from "@/components/ui/form-field";
import { Select } from "@/components/ui/input";
import { EmptyState } from "@/components/ui/states";
import { listAssets } from "@/lib/api/admin";
import { settle } from "@/lib/api/settle";
import type { Asset, AssetQuery } from "@/lib/api/types";

import { AssetDetails } from "./asset-details";
import { ASSET_STATUS_LABELS } from "./asset-status-badge";

const KINDS = ["audio", "image"] as const;
const STATUSES = Object.keys(ASSET_STATUS_LABELS) as (keyof typeof ASSET_STATUS_LABELS)[];

export function assetQueryFrom(params: Record<string, string | string[] | undefined>): AssetQuery {
  const one = (key: string) => (typeof params[key] === "string" ? params[key] : undefined);
  const kind = KINDS.find((k) => k === one("kind"));
  const status = STATUSES.find((s) => s === one("status"));
  const cursor = one("cursor");
  return { ...(kind && { kind }), ...(status && { status }), ...(cursor && { cursor }) };
}

function assetsHref(query: AssetQuery, cursor: string | null): string {
  const params = new URLSearchParams();
  if (query.kind) params.set("kind", query.kind);
  if (query.status) params.set("status", query.status);
  if (cursor) params.set("cursor", cursor);
  return params.size ? `/assets?${params}` : "/assets";
}

function Preview({ asset }: { asset: Asset }) {
  if (!asset.deliveryUrl) return <span className="text-xs text-ink-600">No preview</span>;
  if (asset.kind === "audio")
    return (
      <audio
        controls
        preload="none"
        src={asset.deliveryUrl}
        aria-label={`Play audio ${asset.id.slice(0, 8)}`}
        className="h-8 w-48"
      />
    );
  return (
    // eslint-disable-next-line @next/next/no-img-element -- API delivery URLs are not known to next/image
    <img
      src={asset.deliveryUrl}
      alt={asset.altText ?? `Image ${asset.id.slice(0, 8)} (no alt text yet)`}
      className="size-12 rounded border border-ink-200 object-contain"
    />
  );
}

export async function AssetsTable({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const query = assetQueryFrom(await searchParams);
  const assets = await settle(listAssets(query));
  if (!assets.ok) return <ApiErrorView error={assets.error} title="Could not load assets" />;
  const { items, nextCursor } = assets.data;
  const filtered = Boolean(query.kind || query.status);

  return (
    <div className="flex flex-col gap-4">
      <form
        method="get"
        action="/assets"
        role="search"
        aria-label="Filter assets"
        className="flex flex-wrap items-end gap-3"
      >
        <FormField label="Kind">
          <Select name="kind" defaultValue={query.kind ?? ""}>
            <option value="">Audio and images</option>
            <option value="audio">Audio</option>
            <option value="image">Images</option>
          </Select>
        </FormField>
        <FormField label="Status">
          <Select name="status" defaultValue={query.status ?? ""}>
            <option value="">Any status</option>
            {STATUSES.map((status) => (
              <option key={status} value={status}>
                {ASSET_STATUS_LABELS[status]}
              </option>
            ))}
          </Select>
        </FormField>
        <button type="submit" className={buttonVariants({ variant: "secondary" })}>
          Apply filters
        </button>
        {filtered && (
          <Link href="/assets" className="h-10 content-center text-sm text-ink-700 underline">
            Clear filters
          </Link>
        )}
      </form>
      <p className="text-sm text-ink-600" aria-live="polite">
        {items.length} {items.length === 1 ? "asset" : "assets"}
        {(query.cursor || nextCursor) && " on this page"}
      </p>
      <DataTable
        caption="Assets"
        rows={items}
        rowKey={(asset) => asset.id}
        empty={
          <EmptyState
            title={filtered ? "No assets match these filters" : "No assets yet"}
            description="Upload pronunciation audio and images from a word's editor."
          />
        }
        columns={[
          { key: "preview", header: "Preview", cell: (asset) => <Preview asset={asset} /> },
          {
            key: "kind",
            header: "Kind",
            cell: (asset) => (asset.kind === "audio" ? "Audio" : "Image"),
          },
          { key: "details", header: "Details", cell: (asset) => <AssetDetails asset={asset} /> },
          {
            key: "id",
            header: "Asset",
            cell: (asset) => (
              <span className="flex flex-col text-xs text-ink-600">
                <code className="font-mono">{asset.id.slice(0, 8)}</code>
                {asset.replacesAssetId && (
                  <span>
                    replaces <code className="font-mono">{asset.replacesAssetId.slice(0, 8)}</code>
                  </span>
                )}
              </span>
            ),
          },
        ]}
      />
      <nav aria-label="Pagination" className="flex items-center justify-between text-sm">
        {query.cursor ? (
          <Link href={assetsHref(query, null)} className="underline">
            ← First page
          </Link>
        ) : (
          <span />
        )}
        {nextCursor && (
          <Link href={assetsHref(query, nextCursor)} className="underline">
            Next page →
          </Link>
        )}
      </nav>
    </div>
  );
}

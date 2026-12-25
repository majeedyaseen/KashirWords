import { createHash } from "node:crypto";

import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { AssetUploadButton } from "@/features/assets/asset-upload-button";
import type { Asset } from "@/lib/api/types";

import { mp3Bytes } from "../fixtures/media";
import { expectNoAxeViolations } from "./axe";

const requestUploadAction = vi.fn();
const completeUploadAction = vi.fn();
const putWithProgress = vi.fn();
vi.mock("@/features/assets/actions", () => ({
  requestUploadAction: (...args: unknown[]) => requestUploadAction(...args),
  completeUploadAction: (...args: unknown[]) => completeUploadAction(...args),
}));
vi.mock("@/lib/assets/put-with-progress", () => ({
  putWithProgress: (...args: unknown[]) => putWithProgress(...args),
}));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

const bytes = mp3Bytes(10);
const mp3 = () => new File([bytes], "word.mp3", { type: "audio/mpeg" });
const asset = (overrides: Partial<Asset> = {}): Asset => ({
  id: "11111111-1111-4111-8111-111111111111",
  kind: "audio",
  mimeType: "audio/mpeg",
  byteSize: bytes.length,
  sha256: createHash("sha256").update(bytes).digest("hex"),
  version: 1,
  status: "ready",
  failureReasons: [],
  createdAt: "2026-12-16T00:00:00Z",
  ...overrides,
});

beforeEach(() => {
  requestUploadAction.mockReset().mockResolvedValue({
    ok: true,
    data: {
      assetId: asset().id,
      uploadUrl: "https://storage.test/put",
      uploadMethod: "PUT",
      uploadHeaders: { "Content-Type": "audio/mpeg" },
    },
  });
  completeUploadAction.mockReset().mockResolvedValue({ ok: true, data: asset() });
  putWithProgress.mockReset().mockResolvedValue(undefined);
});

function setup(props: Partial<Parameters<typeof AssetUploadButton>[0]> = {}) {
  const onUploaded = vi.fn();
  const view = render(
    <AssetUploadButton kind="audio" label="Upload MP3" onUploaded={onUploaded} {...props} />,
  );
  return { onUploaded, ...view };
}

describe("AssetUploadButton", () => {
  it("rejects a non-MP3 file in the browser without contacting the API", async () => {
    setup();
    const fake = new File(["not audio at all"], "renamed.mp3", { type: "audio/mpeg" });
    await userEvent.upload(screen.getByLabelText("Upload MP3 file"), fake);
    expect(await screen.findByRole("alert")).toHaveTextContent("This is not an MP3 file");
    expect(requestUploadAction).not.toHaveBeenCalled();
  });

  it("sends the real SHA-256 and size, shows progress, and reports the verified asset", async () => {
    let finish!: () => void;
    putWithProgress.mockImplementation(
      (options: { onProgress: (n: number) => void; url: string; body: Blob }) =>
        new Promise<void>((resolve) => {
          options.onProgress(0.4);
          finish = resolve;
        }),
    );
    const { onUploaded, container } = setup({ replacesAssetId: "old-asset" });
    await userEvent.upload(screen.getByLabelText("Upload MP3 file"), mp3());

    const bar = await screen.findByRole("progressbar", { name: "Uploading word.mp3" });
    expect(bar).toHaveAttribute("aria-valuenow", "40");
    expect(screen.getByRole("button", { name: "Cancel upload" })).toBeInTheDocument();
    await expectNoAxeViolations(container);
    expect(requestUploadAction).toHaveBeenCalledWith({
      kind: "audio",
      mimeType: "audio/mpeg",
      byteSize: bytes.length,
      sha256: asset().sha256,
      replacesAssetId: "old-asset",
      originalFilename: "word.mp3",
    });
    expect(putWithProgress.mock.calls[0]![0]).toMatchObject({
      url: "https://storage.test/put",
      method: "PUT",
      headers: { "Content-Type": "audio/mpeg" },
    });

    finish();
    await waitFor(() => expect(onUploaded).toHaveBeenCalledWith(asset()));
    expect(completeUploadAction).toHaveBeenCalledWith(asset().id);
    expect(screen.getByText("Uploaded and verified: word.mp3")).toBeInTheDocument();
  });

  it("shows the server's checksum failure and does not attach the asset", async () => {
    completeUploadAction.mockResolvedValue({
      ok: true,
      data: asset({ status: "failed", failureReasons: ["checksum_mismatch"] }),
    });
    const { onUploaded } = setup();
    await userEvent.upload(screen.getByLabelText("Upload MP3 file"), mp3());
    const alert = await screen.findByRole("alert");
    expect(alert).toHaveTextContent("The server rejected the uploaded file.");
    expect(alert).toHaveTextContent("SHA-256 checksum does not match");
    expect(onUploaded).not.toHaveBeenCalled();
  });

  it("reports storage and API errors", async () => {
    putWithProgress.mockRejectedValueOnce(new Error("Storage answered 403."));
    setup();
    await userEvent.upload(screen.getByLabelText("Upload MP3 file"), mp3());
    expect(await screen.findByRole("alert")).toHaveTextContent("Storage answered 403.");

    requestUploadAction.mockResolvedValueOnce({
      ok: false,
      kind: "expired",
      message: "Your session has expired.",
    });
    await userEvent.upload(screen.getByLabelText("Upload MP3 file"), mp3());
    expect(await screen.findByRole("button", { name: "Sign in again" })).toBeInTheDocument();
  });
});

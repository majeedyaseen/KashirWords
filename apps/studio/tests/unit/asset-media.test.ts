// @vitest-environment node
import { readFileSync } from "node:fs";

import { describe, expect, it } from "vitest";

import { formatBytes, formatDuration } from "@/lib/assets/format";
import { imageDimensions, mp3DurationMs, sniffMime } from "@/lib/assets/media";
import { failureReasonText } from "@/lib/assets/policy";
import { LEGACY_WORDS } from "@/lib/mocks/fixtures/legacy-content";

import { jpegHeader, mp3Bytes, mp3DurationOf, pngBytes, webpVp8xHeader } from "../fixtures/media";

describe("sniffMime (magic bytes, never file names)", () => {
  it("recognises MP3 with and without an ID3 tag", () => {
    expect(sniffMime(mp3Bytes(3))).toBe("audio/mpeg");
    expect(sniffMime(mp3Bytes(3, { id3: true }))).toBe("audio/mpeg");
  });

  it("recognises PNG, JPEG and WebP", () => {
    expect(sniffMime(pngBytes(2, 2))).toBe("image/png");
    expect(sniffMime(jpegHeader(10, 10))).toBe("image/jpeg");
    expect(sniffMime(webpVp8xHeader(10, 10))).toBe("image/webp");
  });

  it("rejects text, empty input and an ID3 tag followed by garbage", () => {
    expect(sniffMime(new TextEncoder().encode("hello, not audio"))).toBeNull();
    expect(sniffMime(new Uint8Array())).toBeNull();
    const fake = new Uint8Array(20);
    fake.set([0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 0]);
    expect(sniffMime(fake)).toBeNull();
  });
});

describe("mp3DurationMs", () => {
  it("sums Layer III frames", () => {
    expect(mp3DurationMs(mp3Bytes(40))).toBe(mp3DurationOf(40));
    expect(mp3DurationMs(mp3Bytes(40, { id3: true }))).toBe(mp3DurationOf(40));
  });

  it("returns null when there are no frames", () => {
    expect(mp3DurationMs(new Uint8Array(500))).toBeNull();
  });

  it("reads a real legacy recording (read-only)", () => {
    const legacy = LEGACY_WORDS[0];
    const path = new URL(`../../../../KashirWords/${legacy.audioPath}`, import.meta.url);
    let bytes: Uint8Array;
    try {
      bytes = new Uint8Array(readFileSync(path));
    } catch {
      return; // legacy files moved (iOS stream); covered by the synthetic cases above
    }
    expect(sniffMime(bytes)).toBe("audio/mpeg");
    const ms = mp3DurationMs(bytes);
    expect(ms).toBeGreaterThan(200);
    expect(ms).toBeLessThan(10_000);
  });
});

describe("imageDimensions", () => {
  it("reads PNG, JPEG and WebP (VP8X) sizes", () => {
    expect(imageDimensions(pngBytes(3, 5), "image/png")).toEqual({ width: 3, height: 5 });
    expect(imageDimensions(jpegHeader(640, 480), "image/jpeg")).toEqual({
      width: 640,
      height: 480,
    });
    expect(imageDimensions(webpVp8xHeader(5000, 20), "image/webp")).toEqual({
      width: 5000,
      height: 20,
    });
  });
});

describe("formatting", () => {
  it("formats sizes, durations and failure reasons", () => {
    expect(formatBytes(512)).toBe("512 B");
    expect(formatBytes(31_844)).toBe("31.8 kB");
    expect(formatBytes(4_200_000)).toBe("4.20 MB");
    expect(formatDuration(1045)).toBe("1.0 s");
    expect(formatDuration(75_000)).toBe("1:15");
    expect(failureReasonText("checksum_mismatch")).toMatch(/SHA-256/);
    expect(failureReasonText("something_new")).toBe("something_new");
  });
});

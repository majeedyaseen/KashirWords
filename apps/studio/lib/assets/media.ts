/**
 * Pure byte-level inspection shared by the browser (early feedback before upload) and the mock
 * API's `complete` step. Identifies the real type from magic bytes — never from file names.
 */
export type SniffedMime = "audio/mpeg" | "image/png" | "image/jpeg" | "image/webp";

const ascii = (bytes: Uint8Array, start: number, text: string) =>
  [...text].every((char, i) => bytes[start + i] === char.charCodeAt(0));

function id3Size(bytes: Uint8Array): number {
  if (bytes.length < 10 || !ascii(bytes, 0, "ID3")) return 0;
  const size =
    ((bytes[6]! & 0x7f) << 21) |
    ((bytes[7]! & 0x7f) << 14) |
    ((bytes[8]! & 0x7f) << 7) |
    (bytes[9]! & 0x7f);
  const footer = (bytes[5]! & 0x10) !== 0 ? 10 : 0;
  return 10 + size + footer;
}

interface Mp3Frame {
  length: number;
  samples: number;
  sampleRate: number;
}

const BITRATES_V1 = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320];
const BITRATES_V2 = [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160];
const SAMPLE_RATES = [44100, 48000, 32000];

/** Parses an MPEG audio Layer III frame header at `offset`, or returns null. */
export function mp3FrameAt(bytes: Uint8Array, offset: number): Mp3Frame | null {
  if (offset + 4 > bytes.length) return null;
  const b1 = bytes[offset + 1]!;
  const b2 = bytes[offset + 2]!;
  if (bytes[offset] !== 0xff || (b1 & 0xe0) !== 0xe0) return null;
  const version = (b1 >> 3) & 0x03; // 3 = MPEG-1, 2 = MPEG-2, 0 = MPEG-2.5
  const layer = (b1 >> 1) & 0x03; // 1 = Layer III
  const bitrateIndex = b2 >> 4;
  const rateIndex = (b2 >> 2) & 0x03;
  if (version === 1 || layer !== 1 || bitrateIndex === 0 || bitrateIndex === 15 || rateIndex === 3)
    return null;
  const mpeg1 = version === 3;
  const bitrate = (mpeg1 ? BITRATES_V1 : BITRATES_V2)[bitrateIndex]! * 1000;
  const sampleRate = SAMPLE_RATES[rateIndex]! / (mpeg1 ? 1 : version === 2 ? 2 : 4);
  const padding = (b2 >> 1) & 0x01;
  const length = Math.floor(((mpeg1 ? 144 : 72) * bitrate) / sampleRate) + padding;
  return { length, samples: mpeg1 ? 1152 : 576, sampleRate };
}

export function sniffMime(bytes: Uint8Array): SniffedMime | null {
  if (bytes.length >= 8 && ascii(bytes, 1, "PNG") && bytes[0] === 0x89) return "image/png";
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return "image/jpeg";
  if (bytes.length >= 12 && ascii(bytes, 0, "RIFF") && ascii(bytes, 8, "WEBP")) return "image/webp";
  const start = id3Size(bytes);
  if (start > 0 && start <= bytes.length) {
    // An ID3 tag alone is not proof of MP3: require a frame after it (if the bytes reach it).
    if (start + 4 > bytes.length || mp3FrameAt(bytes, start)) return "audio/mpeg";
    return null;
  }
  return mp3FrameAt(bytes, 0) ? "audio/mpeg" : null;
}

/** Sums Layer III frame durations. Returns null when no consecutive frames are found. */
export function mp3DurationMs(bytes: Uint8Array): number | null {
  let offset = id3Size(bytes);
  let seconds = 0;
  let frames = 0;
  let resyncBudget = 4096;
  while (offset < bytes.length) {
    const frame = mp3FrameAt(bytes, offset);
    if (frame && frame.length > 4) {
      seconds += frame.samples / frame.sampleRate;
      frames += 1;
      offset += frame.length;
      continue;
    }
    if (ascii(bytes, offset, "TAG")) break; // ID3v1 trailer
    if (frames > 0 || --resyncBudget <= 0) break;
    offset += 1;
  }
  return frames >= 2 ? Math.round(seconds * 1000) : null;
}

const u16be = (b: Uint8Array, o: number) => (b[o]! << 8) | b[o + 1]!;
const u24le = (b: Uint8Array, o: number) => b[o]! | (b[o + 1]! << 8) | (b[o + 2]! << 16);

export function imageDimensions(
  bytes: Uint8Array,
  mime: SniffedMime,
): { width: number; height: number } | null {
  if (mime === "image/png") {
    if (bytes.length < 24 || !ascii(bytes, 12, "IHDR")) return null;
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    return { width: view.getUint32(16), height: view.getUint32(20) };
  }
  if (mime === "image/jpeg") {
    let offset = 2;
    while (offset + 9 < bytes.length) {
      if (bytes[offset] !== 0xff) return null;
      const marker = bytes[offset + 1]!;
      if (marker === 0xff) {
        offset += 1;
        continue;
      }
      const isSof =
        marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc;
      if (isSof) return { height: u16be(bytes, offset + 5), width: u16be(bytes, offset + 7) };
      if (marker === 0xd9 || marker === 0xda) return null;
      offset += 2 + u16be(bytes, offset + 2);
    }
    return null;
  }
  if (mime === "image/webp") {
    if (bytes.length < 30) return null;
    if (ascii(bytes, 12, "VP8X"))
      return { width: 1 + u24le(bytes, 24), height: 1 + u24le(bytes, 27) };
    if (ascii(bytes, 12, "VP8 "))
      return {
        width: (bytes[26]! | (bytes[27]! << 8)) & 0x3fff,
        height: (bytes[28]! | (bytes[29]! << 8)) & 0x3fff,
      };
    if (ascii(bytes, 12, "VP8L")) {
      const [b0, b1, b2, b3] = [bytes[21]!, bytes[22]!, bytes[23]!, bytes[24]!];
      return {
        width: 1 + (((b1 & 0x3f) << 8) | b0),
        height: 1 + (((b3 & 0x0f) << 10) | (b2 << 2) | ((b1 & 0xc0) >> 6)),
      };
    }
  }
  return null;
}

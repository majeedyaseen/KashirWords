import { createHash } from "node:crypto";

/** RFC 9562 UUIDv5; the default namespace is ADR-0003's, so tests can name seed records. */
export function uuidV5(name: string, namespace = "90626f4a-f67a-45bd-aac6-bec0b6a517c2"): string {
  const ns = Buffer.from(namespace.replace(/-/g, ""), "hex");
  const hash = createHash("sha1").update(ns).update(name, "utf8").digest();
  hash[6] = (hash[6]! & 0x0f) | 0x50;
  hash[8] = (hash[8]! & 0x3f) | 0x80;
  const hex = hash.subarray(0, 16).toString("hex");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

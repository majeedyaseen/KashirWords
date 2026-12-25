import { afterEach, expect, it, vi } from "vitest";

import { putWithProgress } from "@/lib/assets/put-with-progress";

afterEach(() => vi.unstubAllGlobals());

it("sends exactly the headers of the upload intent, nothing added or changed", async () => {
  const sent: [string, string][] = [];
  const open = vi.fn();
  class FakeXhr {
    status = 200;
    upload = {};
    onload = () => {};
    open = open;
    setRequestHeader = (name: string, value: string) => sent.push([name, value]);
    send = () => this.onload();
  }
  vi.stubGlobal("XMLHttpRequest", FakeXhr);
  const headers = {
    "Content-Type": "audio/mpeg",
    "x-amz-checksum-sha256": "q83vEjRWeJA=",
    "x-future-header": "kept",
  };
  await putWithProgress({
    url: "https://storage.test/put",
    method: "PUT",
    headers,
    body: new Blob(["x"]),
    onProgress: vi.fn(),
    signal: new AbortController().signal,
  });
  expect(open).toHaveBeenCalledWith("PUT", "https://storage.test/put");
  expect(sent).toEqual(Object.entries(headers));
});

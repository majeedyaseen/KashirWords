/**
 * Uploads a file straight to the presigned URL the API returned (the browser never sees API
 * tokens or storage credentials). XHR because fetch has no upload progress events.
 */
export function putWithProgress(options: {
  url: string;
  method: string;
  headers: Record<string, string>;
  body: Blob;
  onProgress: (fraction: number) => void;
  signal: AbortSignal;
}): Promise<void> {
  return new Promise((resolve, reject) => {
    const xhr = new XMLHttpRequest();
    xhr.open(options.method, options.url);
    for (const [name, value] of Object.entries(options.headers)) xhr.setRequestHeader(name, value);
    xhr.upload.onprogress = (event) => {
      if (event.lengthComputable) options.onProgress(event.loaded / event.total);
    };
    xhr.onload = () =>
      xhr.status >= 200 && xhr.status < 300
        ? resolve()
        : reject(new Error(`Storage answered ${xhr.status}.`));
    xhr.onerror = () => reject(new Error("The upload could not reach storage."));
    xhr.onabort = () => reject(new DOMException("Upload cancelled.", "AbortError"));
    options.signal.addEventListener("abort", () => xhr.abort(), { once: true });
    xhr.send(options.body);
  });
}

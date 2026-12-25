/**
 * MOCK MODE E2E (STUDIO_API_MODE=mock): the full upload pipeline — browser SHA-256 → upload
 * intent → PUT to the mock storage route (stand-in for presigned URLs) → complete, where the mock
 * API re-checks size, checksum and magic bytes. Not a backend/object-storage integration test.
 * Media are synthetic (silence / solid colour). Each test uses its own legacy word.
 */
import { expect, test, type Page } from "@playwright/test";

import { mp3Bytes, pngBytes } from "../fixtures/media";
import { accounts, expectAccessible, signIn } from "./helpers";

const mp3File = (name = "pronunciation.mp3", frames = 40) => ({
  name,
  mimeType: "audio/mpeg",
  buffer: Buffer.from(mp3Bytes(frames)),
});
const pngFile = (name: string, width: number, height: number) => ({
  name,
  mimeType: "image/png",
  buffer: Buffer.from(pngBytes(width, height)),
});

async function openWord(page: Page, english: string) {
  await page.goto(`/words?q=${encodeURIComponent(english)}`);
  await page.getByRole("link", { name: english, exact: true }).click();
  await expect(page.getByRole("heading", { name: "Edit word" })).toBeVisible();
}

const fileInput = (page: Page, label: string) =>
  page.locator(`input[type="file"][aria-label="${label} file"]`).filter({ visible: true });

test("replace a legacy recording with a new MP3 version, preview it and save", async ({ page }) => {
  await signIn(page, accounts.editor);
  await openWord(page, "Cat");
  const panel = page
    .locator("div")
    .filter({ has: page.getByRole("heading", { name: "Pronunciation audio" }) })
    .last();
  await expect(panel.getByText("Version 1")).toBeVisible();
  await expect(panel.getByText("The API gave no playback URL for this recording.")).toBeVisible();

  await fileInput(page, "Replace audio").setInputFiles(mp3File());
  await expect(panel.getByText("Uploaded and verified: pronunciation.mp3")).toBeVisible();
  await expect(panel.getByText("Version 2")).toBeVisible();
  await expect(panel.getByText("1.0 s")).toBeVisible();
  await expect(panel.getByText(/Not saved yet/)).toBeVisible();
  const player = panel.getByLabel("Pronunciation preview");
  const src = await player.getAttribute("src");
  expect(src).toMatch(/^\/api\/mock-storage\//);
  const served = await page.request.get(src!);
  expect(served.status()).toBe(200);
  expect(served.headers()["content-type"]).toBe("audio/mpeg");
  await expectAccessible(page);
  await panel.scrollIntoViewIfNeeded();
  await page.screenshot({ path: "test-results/screenshots/s3-word-audio.png" });

  await page.getByRole("button", { name: "Save draft" }).click();
  await expect(page.getByText("Word saved").first()).toBeVisible();
  await page.reload();
  await expect(panel.getByText("Version 2")).toBeVisible();
  await expect(panel.getByText(/Not saved yet/)).toHaveCount(0);
});

test("a file altered in transit fails the server's checksum and is not attached", async ({
  page,
}) => {
  await signIn(page, accounts.editor);
  await openWord(page, "Dog");
  // Corrupt one byte of the upload body on its way to storage.
  await page.route("**/api/mock-storage/**", async (route) => {
    if (route.request().method() !== "PUT") return route.continue();
    const body = Buffer.from(route.request().postDataBuffer()!);
    body[1000] = body[1000]! ^ 0xff;
    await route.continue({ postData: body });
  });
  await fileInput(page, "Replace audio").setInputFiles(mp3File("tampered.mp3"));
  const alert = page
    .getByRole("alert")
    .filter({ hasText: "The server rejected the uploaded file." });
  await expect(alert).toBeVisible();
  await expect(alert).toContainText("SHA-256 checksum does not match");
  await expect(page.getByText("Version 1")).toBeVisible();
  await expect(page.getByRole("button", { name: "Save draft" })).toBeDisabled();
  await expectAccessible(page);
  await alert.scrollIntoViewIfNeeded();
  await page.screenshot({ path: "test-results/screenshots/s3-checksum-failure.png" });

  await page.goto("/assets?status=failed");
  await expect(
    page.getByRole("table", { name: "Assets" }).getByText("Failed checks").first(),
  ).toBeVisible();
});

test("files that are not MP3 are refused in the browser before any upload", async ({ page }) => {
  await signIn(page, accounts.editor);
  await openWord(page, "Cow");
  const intents: string[] = [];
  page.on("request", (request) => {
    if (request.url().includes("/api/mock-storage/")) intents.push(request.url());
  });
  await fileInput(page, "Replace audio").setInputFiles({
    name: "renamed.mp3",
    mimeType: "audio/mpeg",
    buffer: Buffer.from("this is a text file pretending to be audio"),
  });
  await expect(
    page.getByRole("alert").filter({ hasText: "This is not an MP3 file" }),
  ).toBeVisible();
  await fileInput(page, "Replace audio").setInputFiles(pngFile("picture.mp3", 4, 4));
  await expect(
    page.getByRole("alert").filter({ hasText: "it looks like image/png" }),
  ).toBeVisible();
  expect(intents).toEqual([]);
});

test("images: upload, dimensions, primary selection, replace as new version, remove", async ({
  page,
}) => {
  await signIn(page, accounts.publisher);
  await openWord(page, "Bear");
  const images = page.getByRole("list", { name: "Word images" });

  await fileInput(page, "Upload image").setInputFiles(pngFile("bear-a.png", 64, 48));
  await expect(images.getByText("64×48 px")).toBeVisible();
  await expect(images.getByRole("radio", { name: "Primary image" })).toBeChecked();
  await fileInput(page, "Upload image").setInputFiles(pngFile("bear-b.png", 32, 32));
  await expect(images.getByText("32×32 px")).toBeVisible();
  await images.getByRole("listitem").nth(1).getByRole("radio", { name: "Primary image" }).check();
  const first = images.getByRole("listitem").first();
  await first.getByLabel("Alt text for image 1").fill("Test image");
  await first.getByRole("button", { name: "Save alt text" }).click();
  await expect(first.getByRole("img", { name: "Test image" })).toBeVisible();
  await expect(
    page.getByRole("region", { name: "Preview" }).getByRole("img").first(),
  ).toBeVisible();
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s3-word-images.png", fullPage: true });

  await page.getByRole("button", { name: "Save draft" }).click();
  await expect(page.getByText("Word saved").first()).toBeVisible();
  await page.reload();
  await expect(images.getByRole("listitem")).toHaveCount(2);
  await expect(first.getByLabel("Alt text for image 1")).toHaveValue("Test image");
  await expect(images.getByRole("listitem").nth(1).getByRole("radio")).toBeChecked();

  await fileInput(page, "Replace image 1").setInputFiles(pngFile("bear-a2.png", 80, 60));
  await expect(images.getByRole("listitem").first().getByText("80×60 px")).toBeVisible();
  await expect(images.getByRole("listitem").first().getByText("Version 2")).toBeVisible();
  await images.getByRole("button", { name: "Remove image 2" }).click();
  await expect(images.getByRole("listitem")).toHaveCount(1);
  await expect(images.getByRole("radio", { name: "Primary image" })).toBeChecked();
  await page.getByRole("button", { name: "Save draft" }).click();
  await expect(page.getByText("Word saved").first()).toBeVisible();

  const oversized = pngFile("huge.png", 4100, 1);
  await fileInput(page, "Upload image").setInputFiles(oversized);
  await expect(
    page.getByRole("alert").filter({ hasText: "the limit is 4096 px per side" }),
  ).toBeVisible();
});

test("asset library lists recordings and images with filters", async ({ page }) => {
  await signIn(page, accounts.editor);
  await page.goto("/assets?kind=audio");
  const table = page.getByRole("table", { name: "Assets" });
  await expect(page.getByText(/^50 assets on this page$/)).toBeVisible();
  await page.getByRole("link", { name: "Next page →" }).click();
  await expect(page).toHaveURL(/kind=audio&cursor=/);
  await expect(table.getByText("audio/mpeg").first()).toBeVisible();
  await page.getByRole("link", { name: "← First page" }).click();
  await expect(page).not.toHaveURL(/cursor=/);
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s3-assets.png" });

  await page.getByRole("combobox", { name: "Kind" }).selectOption("image");
  await page.getByRole("combobox", { name: "Status" }).selectOption("archived");
  await page.getByRole("button", { name: "Apply filters" }).click();
  await expect(page.getByRole("heading", { name: "No assets match these filters" })).toBeVisible();
});

/**
 * REAL BACKEND integration (no mock) of the brief's S5 journey: sign in → create a word → upload
 * its MP3 → add it to a lesson → validate → publish, then roll back and read the audit log. Needs
 * an API with publishing and object storage, seeded with `--publish`, on a throwaway database.
 * The word is test data with an obviously fake written form, not Kashmiri content.
 */
import { createHash } from "node:crypto";

import { expect, test, type Page } from "@playwright/test";

import { mp3Bytes, pngBytes } from "../fixtures/media";

const api = process.env.STUDIO_IT_API_URL!;
const unique = `Publish ${Date.now().toString(36)}`;

test.describe.configure({ mode: "serial" });

async function signIn(page: Page, role: string) {
  await page.goto("/login");
  await page.getByLabel("Email").fill(`${role}@studio-it.test`);
  await page.getByLabel("Password").fill(process.env.STUDIO_IT_PASSWORD!);
  await page.getByRole("button", { name: "Sign in" }).click();
  await page.waitForURL((url) => url.pathname !== "/login");
}

/** What the iOS app downloads: the active manifest, and the package it points to. */
async function published(page: Page) {
  const manifest = await (await page.request.get(`${api}/content/manifest`)).json();
  const response = await page.request.get(manifest.packageUrl);
  const bytes = await response.body();
  expect(createHash("sha256").update(bytes).digest("hex")).toBe(manifest.packageSha256);
  return { manifest, content: JSON.parse(bytes.toString()) };
}

/** Next keeps hidden copies of visited pages, so only look at the visible one. */
const visible = (page: Page, text: string | RegExp) =>
  page
    .getByText(text, { exact: typeof text === "string" })
    .filter({ visible: true })
    .first();

const hasWord = (content: { words: { translations: { value: string }[] }[] }) =>
  content.words.some((word) => word.translations.some((t) => t.value === unique));

test("create, upload, add to a lesson, validate, publish, roll back", async ({ page, browser }) => {
  test.setTimeout(180_000);
  await signIn(page, "publisher");
  const before = await published(page);
  expect(before.content.words.length).toBeGreaterThanOrEqual(61);

  // A word without a recording yet.
  await page.goto("/words/new");
  await page.getByLabel(/^Translation/).fill(unique);
  await page.getByRole("button", { name: "Add written form" }).click();
  await page.getByLabel("Script").selectOption("Latn");
  await page.getByLabel(/Roman written form/).fill(`test ${unique}`);
  await page.getByRole("button", { name: "Mark verified" }).click();
  await page.getByRole("checkbox", { name: "Fruits" }).check();
  await page.getByRole("button", { name: "Create draft" }).click();
  await expect(page).toHaveURL(/\/words\/[0-9a-f-]{36}$/);
  const wordUrl = page.url();

  // Into a lesson that learners can reach.
  await page.goto("/lessons");
  await page.getByRole("link", { name: "Fruit basket" }).click();
  await page.getByRole("searchbox", { name: "Find words to add" }).fill(unique);
  await page.getByRole("button", { name: `Add ${unique}` }).click();
  await page.getByRole("button", { name: "Save draft" }).click();
  await expect(visible(page, "Lesson saved")).toBeVisible();

  // Validation refuses the draft and links to the word.
  await page.getByRole("link", { name: "Check and publish" }).click();
  await expect(visible(page, "The draft cannot be published yet")).toBeVisible();
  await expect(page.getByRole("button", { name: "Publish draft" })).toBeDisabled();
  await page.getByRole("region", { name: "Errors" }).getByRole("link", { name: unique }).click();
  await expect(page).toHaveURL(wordUrl);

  // Upload straight to object storage, verified by the API.
  const upload = async (label: string, name: string, mimeType: string, bytes: Uint8Array) => {
    await page
      .locator(`input[type="file"][aria-label="${label} file"]`)
      .filter({ visible: true })
      .setInputFiles({ name, mimeType, buffer: Buffer.from(bytes) });
    await expect(visible(page, `Uploaded and verified: ${name}`)).toBeVisible({ timeout: 20_000 });
  };
  // The signed URL only accepts the headers of the upload intent, including the checksum.
  const put = page.waitForRequest((request) => request.method() === "PUT");
  await upload("Upload MP3", "word.mp3", "audio/mpeg", mp3Bytes(40));
  expect(await (await put).allHeaders()).toMatchObject({
    "content-type": "audio/mpeg",
    "x-amz-checksum-sha256": createHash("sha256").update(mp3Bytes(40)).digest("base64"),
  });
  await upload("Upload image", "word.png", "image/png", pngBytes(64, 48));
  await page.getByLabel("Alt text for image 1").fill("Test picture");
  await page.getByRole("button", { name: "Save alt text" }).click();
  await expect(page.getByRole("img", { name: "Test picture" }).first()).toBeVisible();
  await page.getByRole("button", { name: "Save draft" }).click();
  await expect(visible(page, "Revision 2")).toBeVisible();

  // An editor sees the same check but cannot publish.
  const editorContext = await browser.newContext();
  const editor = await editorContext.newPage();
  await signIn(editor, "contentEditor");
  await editor.goto("/publishing");
  await expect(visible(editor, "The draft can be published")).toBeVisible();
  await expect(editor.getByRole("button", { name: "Publish draft" })).toHaveCount(0);

  // Publish: a stale check is refused, the fresh one goes live.
  await page.getByRole("link", { name: "Check and publish" }).click();
  await expect(page.getByRole("button", { name: "Publish draft" })).toBeEnabled();
  await editor.goto(wordUrl);
  await editor.getByLabel(/Notes/).fill("Edited meanwhile");
  await editor.getByRole("button", { name: "Save draft" }).click();
  await expect(visible(editor, "Revision 3")).toBeVisible();
  await editorContext.close();
  const dialog = page.getByRole("dialog");
  const confirmPublish = async () => {
    await page.getByRole("button", { name: "Publish draft" }).click();
    await dialog.getByLabel(/Notes/).fill(unique);
    await dialog.getByRole("button", { name: "Publish new version" }).click();
  };
  await confirmPublish();
  await expect(dialog.getByText(/draft has changed/)).toBeVisible();
  await dialog.getByRole("button", { name: "Cancel" }).click();
  await confirmPublish();
  const version = before.manifest.version + 1;
  await expect(visible(page, `Version ${version} is live`)).toBeVisible();

  const after = await published(page);
  expect(after.manifest.version).toBe(version);
  expect(hasWord(after.content)).toBe(true);
  expect(JSON.stringify(after.content)).not.toContain("Edited meanwhile");
  expect(after.content.words).toHaveLength(before.content.words.length + 1);

  // Roll back: the old content under a new number; the word is a draft again.
  await page
    .getByRole("button", { name: `Roll back to version ${before.manifest.version}`, exact: true })
    .click();
  await dialog.getByRole("button", { name: "Roll back", exact: true }).click();
  await expect(visible(page, `Version ${version + 1} is live`)).toBeVisible();
  const rolledBack = await published(page);
  expect(rolledBack.manifest.version).toBe(version + 1);
  expect(hasWord(rolledBack.content)).toBe(false);
  const live = page
    .getByRole("table", { name: "Published versions" })
    .getByRole("row")
    .filter({ hasText: "Live" });
  await expect(live).toContainText(`v${version + 1}`);
  await expect(live).toContainText(`Same content as v${before.manifest.version}`);
  // Version 1 comes from the seed command, so `publishedBy` is null.
  await expect(
    page.getByRole("row").filter({ hasText: "Content of the released app" }),
  ).toContainText("System or removed user");
  await page.getByRole("button", { name: "Dismiss" }).last().click();
  await page.evaluate(() => window.scrollTo(0, 0));
  await page.screenshot({ path: "test-results/backend/live-publishing.png", fullPage: true });
  await page.goto(wordUrl);
  await expect(visible(page, "Draft")).toBeVisible();

  await page.goto("/audit-log?entityType=publication");
  const log = page.getByRole("table", { name: "Audit log" });
  await expect(log.getByText("Publication rolled back").first()).toBeVisible();
  await expect(log.getByText("publisher@studio-it.test").first()).toBeVisible();
});

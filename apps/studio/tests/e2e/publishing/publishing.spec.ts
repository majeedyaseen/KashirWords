/**
 * MOCK MODE E2E (STUDIO_API_MODE=mock): checking, publishing, rolling back and the audit log.
 * Not a backend integration test. Runs on its own server, because publishing changes the status
 * of every item; the tests build on each other.
 */
import { expect, test, type Page } from "@playwright/test";

import { accounts, expectAccessible, signIn } from "../helpers";

test.describe.configure({ mode: "serial" });

async function openWord(page: Page, english: string) {
  await page.goto(`/words?q=${encodeURIComponent(english)}`);
  await page.getByRole("link", { name: english, exact: true }).click();
  await expect(page.getByRole("heading", { name: "Edit word" })).toBeVisible();
}
const history = (page: Page) => page.getByRole("table", { name: "Published versions" });

test("an editor can check the draft but not publish, roll back or read the audit log", async ({
  page,
}) => {
  await signIn(page, accounts.editor, "/publishing");
  await expect(page.getByText("The draft can be published")).toBeVisible();
  await expect(page.getByText(/Reviewer \/ Publisher or Super Admin publishes it/)).toBeVisible();
  await expect(page.getByRole("button", { name: "Publish draft" })).toHaveCount(0);
  await expect(history(page).getByText("Content of the released app")).toBeVisible();
  await expect(page.getByRole("button", { name: /Roll back/ })).toHaveCount(0);
  await page.goto("/audit-log");
  await expect(page.getByText("You don't have access to this")).toBeVisible();
});

test("an error blocks publishing and links to the item; fixing it unblocks", async ({ page }) => {
  await signIn(page, accounts.publisher);
  await openWord(page, "Apple");
  await page.getByRole("button", { name: "Remove Roman form" }).click();
  await page.getByRole("button", { name: "Save draft" }).click();
  await expect(page.getByText("Revision 2")).toBeVisible();

  await page.getByRole("link", { name: "Check and publish" }).click();
  await expect(page.getByText("The draft cannot be published yet")).toBeVisible();
  await expect(page.getByRole("button", { name: "Publish draft" })).toBeDisabled();
  const errors = page.getByRole("region", { name: "Errors" });
  await expect(errors.getByText("Word has no written form")).toBeVisible();
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s5-errors.png", fullPage: true });

  await errors.getByRole("link", { name: "Apple" }).click();
  await page.getByRole("button", { name: "Add written form" }).click();
  await page.getByLabel("Script").selectOption("Latn");
  await page.getByLabel(/Roman written form/).fill("Chount");
  await page.getByRole("button", { name: "Mark verified" }).click();
  await page.getByRole("button", { name: "Save draft" }).click();
  await expect(page.getByText("Revision 3")).toBeVisible();
  await page.getByRole("link", { name: "Check and publish" }).click();
  await expect(page.getByText("The draft can be published")).toBeVisible();
});

test("publish, refuse a stale check, roll back, and see it all in the audit log", async ({
  page,
  browser,
}) => {
  await signIn(page, accounts.publisher, "/publishing");
  await expect(page.getByRole("button", { name: "Publish draft" })).toBeEnabled();

  // Someone else edits after this page checked the draft.
  const other = await browser.newPage();
  await signIn(other, accounts.editor);
  await openWord(other, "Banana");
  await other.getByLabel(/Notes/).fill("Edited meanwhile");
  await other.getByRole("button", { name: "Save draft" }).click();
  await expect(other.getByText("Revision 2")).toBeVisible();

  await page.getByRole("button", { name: "Publish draft" }).click();
  const dialog = page.getByRole("dialog");
  await dialog.getByLabel(/Notes/).fill("Verified spelling of apple");
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s5-publish-dialog.png" });
  await dialog.getByRole("button", { name: "Publish new version" }).click();
  await expect(dialog.getByText(/draft has changed since you checked it/)).toBeVisible();
  await dialog.getByRole("button", { name: "Cancel" }).click();

  await page.getByRole("button", { name: "Publish draft" }).click();
  await dialog.getByLabel(/Notes/).fill("Verified spelling of apple");
  await dialog.getByRole("button", { name: "Publish new version" }).click();
  await expect(page.getByText("Version 2 is live").first()).toBeVisible();
  const row = (version: number) =>
    history(page)
      .getByRole("row")
      .filter({ hasText: `v${version}` });
  await expect(row(2).first()).toContainText("Live");
  await expect(row(2).first()).toContainText("You");

  await page.getByRole("button", { name: "Roll back to version 1" }).click();
  await dialog.getByRole("button", { name: "Roll back", exact: true }).click();
  await expect(page.getByText("Version 3 is live").first()).toBeVisible();
  await expect(history(page).getByText("Same content as v1")).toBeVisible();
  await expectAccessible(page);
  await page.evaluate(() => window.scrollTo(0, 0));
  await page.screenshot({ path: "test-results/screenshots/s5-publishing.png", fullPage: true });

  await page.goto("/audit-log");
  const log = page.getByRole("table", { name: "Audit log" });
  await expect(log.getByText("Publication rolled back")).toBeVisible();
  await expect(log.getByText(accounts.editor)).toBeVisible();
  await page.getByRole("combobox", { name: "Kind of item" }).selectOption("word");
  await page.getByRole("button", { name: "Apply filter" }).click();
  await expect(page).toHaveURL(/entityType=word/);
  await expect(log.getByText("Publication rolled back")).toHaveCount(0);
  await log
    .getByText(/fields?$/)
    .first()
    .click();
  await expect(log.getByText(/Edited meanwhile/)).toBeVisible();
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s5-audit-log.png" });
});

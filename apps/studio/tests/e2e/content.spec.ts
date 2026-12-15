/**
 * MOCK MODE E2E (STUDIO_API_MODE=mock): words, categories and dashboard against the in-process
 * mock API seeded with the 61 legacy entries. Not a backend integration test.
 * Tests share one mock store, so they create uniquely named records and never assume exact totals
 * after mutations.
 */
import { expect, test, type Page } from "@playwright/test";

import { accounts, expectAccessible, signIn } from "./helpers";

const unique = () =>
  `E2E entry ${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;

async function openApple(page: Page) {
  await page.goto("/words?q=apple");
  await page.getByRole("link", { name: "Apple", exact: true }).click();
  await expect(page.getByRole("heading", { name: "Edit word" })).toBeVisible();
}

test("dashboard shows figures from the API, not invented ones", async ({ page }) => {
  await signIn(page, accounts.editor);
  const stats = page.locator("dl").first();
  await expect(stats.getByText("Words", { exact: true })).toBeVisible();
  await expect(stats.getByText(/^\d+$/).first()).toBeVisible();
  await expect(stats.getByText("Lessons")).toBeVisible();
  await expect(page.getByText("Nothing published from Studio yet")).toBeVisible();
  await expect(page.getByText("No publications yet")).toBeVisible();
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s2-dashboard.png", fullPage: true });
});

test("words list searches, filters by category and status, and paginates", async ({ page }) => {
  await signIn(page, accounts.editor);
  await page.goto("/words");
  const table = page.getByRole("table", { name: "Words" });
  await expect(table.getByRole("row")).toHaveCount(26); // header + 25
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s2-words.png", fullPage: true });

  await page.getByRole("link", { name: "Next page →" }).click();
  await expect(page).toHaveURL(/cursor=/);
  await page.getByRole("link", { name: "← First page" }).click();
  await expect(page).not.toHaveURL(/cursor=/);

  await page.getByRole("searchbox", { name: "Search" }).fill("Chount");
  await page.getByRole("button", { name: "Apply filters" }).click();
  await expect(page).toHaveURL(/q=Chount/);
  await expect(table.getByRole("link", { name: "Apple", exact: true })).toBeVisible();
  await expect(table.getByText("Legacy — needs review")).toBeVisible();

  await page.goto("/words");
  await page.getByRole("combobox", { name: "Category" }).selectOption({ label: "Colors" });
  await page.getByRole("combobox", { name: "Status" }).selectOption("published");
  await page.getByRole("button", { name: "Apply filters" }).click();
  await expect(table.getByRole("link", { name: "Blonde" })).toBeVisible();
  await expect(table.getByRole("link", { name: "Apple", exact: true })).toHaveCount(0);

  await page.getByRole("searchbox", { name: "Search" }).fill("zzzz-no-match");
  await page.getByRole("button", { name: "Apply filters" }).click();
  await expect(page.getByRole("heading", { name: "No words match these filters" })).toBeVisible();
});

test("an editor creates a draft word, gets validation and a duplicate warning", async ({
  page,
}) => {
  await signIn(page, accounts.editor);
  await page.goto("/words/new");
  await page.getByRole("button", { name: "Create draft" }).click();
  await expect(page.getByText("Enter the translation, or remove this row.")).toBeVisible();

  await page.getByLabel(/^Translation/).fill("Apple");
  await expect(page.getByText("Possible duplicate")).toBeVisible();
  await expect(page.getByRole("link", { name: "Apple" }).first()).toHaveAttribute(
    "href",
    /\/words\//,
  );

  await page.getByRole("button", { name: "Add written form" }).click();
  const arabic = page.getByLabel(/Perso-Arabic written form/);
  await expect(arabic).toHaveAttribute("dir", "rtl");
  await expect(arabic).toHaveAttribute("lang", "ks-Arab");
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s2-new-word.png", fullPage: true });
  await page.getByRole("button", { name: "Remove Perso-Arabic form" }).click();

  const name = unique();
  await page.getByLabel(/^Translation/).fill(name);
  await page.getByLabel("Fruits").check();
  await page.getByLabel(/Notes/).fill("Created by the E2E suite (mock mode).");
  await page.getByRole("button", { name: "Create draft" }).click();
  await expect(page).toHaveURL(/\/words\/[0-9a-f-]{36}$/);
  await expect(page.getByText("Revision 1")).toBeVisible();
  await expect(page.getByText("Draft", { exact: true }).first()).toBeVisible();

  await page.goto(`/words?q=${encodeURIComponent(name)}&status=draft`);
  await expect(page.getByRole("link", { name })).toBeVisible();
});

test("editing a legacy written form marks it unverified; only reviewers can verify", async ({
  page,
  browser,
}) => {
  await signIn(page, accounts.editor);
  await openApple(page);
  await expect(page.getByRole("button", { name: "Mark verified" })).toHaveCount(0);
  await expect(page.getByText("A reviewer or Super Admin verifies written forms.")).toBeVisible();
  const roman = page.getByLabel(/Roman written form/);
  await roman.press("End");
  await roman.pressSequentially("x");
  await expect(page.getByText("Unverified").first()).toBeVisible();
  await roman.press("Backspace");
  await expect(page.getByText("Legacy — needs review").first()).toBeVisible();
  await expectAccessible(page);
  await page.screenshot({
    path: "test-results/screenshots/s2-edit-word-editor.png",
    fullPage: true,
  });

  const publisher = await browser.newPage();
  await signIn(publisher, accounts.publisher);
  await openApple(publisher);
  await publisher.getByRole("button", { name: "Mark verified" }).click();
  await publisher.getByRole("button", { name: "Save draft" }).click();
  await expect(publisher.getByText("Word saved").first()).toBeVisible();
  await expect(publisher.getByText("Verified", { exact: true }).first()).toBeVisible();
});

test("a stale revision opens the conflict dialog and can load the latest version", async ({
  browser,
}) => {
  const first = await browser.newPage();
  const second = await browser.newPage();
  await signIn(first, accounts.editor);
  await signIn(second, accounts.superAdmin);
  await first.goto("/words?q=banana");
  await first.getByRole("link", { name: "Banana" }).click();
  await expect(first.getByRole("heading", { name: "Edit word" })).toBeVisible();
  await second.goto(first.url());
  await expect(second.getByLabel(/Notes/)).toBeVisible();

  await first.getByLabel(/Notes/).fill(`First editor ${unique()}`);
  await first.getByRole("button", { name: "Save draft" }).click();
  await expect(first.getByText("Word saved").first()).toBeVisible();

  await second.getByLabel(/Notes/).fill("Second editor");
  await second.getByRole("button", { name: "Save draft" }).click();
  const dialog = second.getByRole("dialog", { name: "This word was changed by someone else" });
  await expect(dialog).toBeVisible();
  await dialog.getByRole("button", { name: "Load latest version" }).click();
  await expect(second.getByLabel(/Notes/)).toHaveValue(/^First editor/);
});

test("categories: create, edit, reorder and archive", async ({ page }) => {
  await signIn(page, accounts.editor);
  await page.goto("/categories");
  const table = page.getByRole("table", { name: "Categories in display order" });
  await expect(table.getByText("Vegetables")).toBeVisible();
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s2-categories.png", fullPage: true });

  const title = unique();
  await page.getByRole("button", { name: "New category" }).click();
  const dialog = page.getByRole("dialog", { name: "New category" });
  await expect(dialog.getByRole("button", { name: /Upload/ })).toBeDisabled();
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/s2-category-dialog.png" });
  await dialog.getByLabel(/^Title/).fill(title);
  await dialog.getByLabel(/Sort order/).fill("100000");
  await dialog.getByRole("button", { name: "Create category" }).click();
  await expect(dialog).toBeHidden();
  const row = table.getByRole("row").filter({ hasText: title });
  await expect(row.getByText("Draft")).toBeVisible();
  await expect(table.getByRole("row").last()).toContainText(title);

  await row.getByRole("button", { name: `Edit ${title}` }).click();
  const edit = page.getByRole("dialog");
  await edit.getByLabel("Description").fill("Made in mock mode");
  await edit.getByRole("button", { name: "Save category" }).click();
  await expect(row.getByText("Made in mock mode")).toBeVisible();

  await row.getByRole("button", { name: `Move ${title} up` }).click();
  await expect(table.getByRole("row").last()).not.toContainText(title);

  await row.getByRole("button", { name: `Archive ${title}` }).click();
  await page.getByRole("dialog").getByRole("button", { name: "Archive category" }).click();
  await expect(row.getByText("Archived")).toBeVisible();
  await row.getByRole("button", { name: "Restore" }).click();
  await expect(row.getByText("Draft")).toBeVisible();
});

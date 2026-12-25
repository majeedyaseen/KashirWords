/**
 * MOCK MODE E2E: the Studio runs with STUDIO_API_MODE=mock (see playwright.config.ts).
 * These tests prove the Studio's own auth layer, not integration with the real backend.
 */
import { expect, test } from "@playwright/test";

import { MOCK_ACCESS_TTL_SECONDS } from "../../playwright.config";

import { accounts, expectAccessible, sessionCookie, signIn } from "./helpers";

test("unauthenticated visits are sent to the login page, which shows the mock banner", async ({
  page,
}) => {
  await page.goto("/dashboard");
  await expect(page).toHaveURL(/\/login\?next=%2Fdashboard$/);
  await expect(page).toHaveTitle("Sign in · Kashir Words Studio");
  await expect(page.getByText("MOCK DATA — not connected to the backend")).toBeVisible();
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/login.png", fullPage: true });
});

test("wrong credentials show an error and set no session", async ({ page }) => {
  await page.goto("/login");
  await page.getByLabel("Email").fill(accounts.editor);
  await page.getByLabel("Password").fill("wrong-password");
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page.getByRole("alert").filter({ hasText: "incorrect" })).toHaveText(
    "Email or password is incorrect.",
  );
  expect(await sessionCookie(page)).toBeUndefined();
});

test("client-side validation runs before submitting", async ({ page }) => {
  await page.goto("/login");
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page.getByText("Enter your email address.")).toBeVisible();
  await expect(page.getByLabel("Email")).toHaveAttribute("aria-invalid", "true");
  await expectAccessible(page);
});

test("a content editor signs in to an httpOnly session and sees editorial navigation only", async ({
  page,
}) => {
  await signIn(page, accounts.editor, "/dashboard");
  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(page.getByRole("heading", { level: 1, name: "Dashboard" })).toBeVisible();

  const cookie = await sessionCookie(page);
  expect(cookie?.httpOnly).toBe(true);
  expect(cookie?.sameSite).toBe("Lax");
  expect(await page.evaluate(() => document.cookie)).not.toContain("kw_studio_session");
  expect(cookie?.value).not.toContain("mock.access");

  const nav = page.getByRole("navigation", { name: "Studio sections" });
  await expect(nav.getByRole("link", { name: "Words" })).toBeVisible();
  await expect(nav.getByRole("link", { name: "Publishing" })).toBeVisible();
  await expect(nav.getByText("Audit log")).toHaveCount(0);
  await expect(page.getByRole("complementary").getByLabel("Roles")).toHaveText("Content Editor");
  await expect(page.getByText("Mock API — no backend connected")).toBeVisible();
  await expectAccessible(page);
  await page.screenshot({ path: "test-results/screenshots/dashboard-editor.png", fullPage: true });
});

test("a publisher and a super admin also see the audit log", async ({ browser }) => {
  const publisher = await browser.newPage();
  await signIn(publisher, accounts.publisher);
  const publisherNav = publisher.getByRole("navigation", { name: "Studio sections" });
  await expect(publisherNav.getByText("Publishing")).toBeVisible();
  await expect(publisherNav.getByText("Audit log")).toBeVisible();

  const admin = await browser.newPage();
  await signIn(admin, accounts.superAdmin);
  const adminNav = admin.getByRole("navigation", { name: "Studio sections" });
  await expect(adminNav.getByText("Audit log")).toBeVisible();
  await expect(admin.getByRole("complementary").getByLabel("Roles")).toHaveText("Super Admin");
  await admin.screenshot({
    path: "test-results/screenshots/dashboard-superadmin.png",
    fullPage: true,
  });
});

test("signed-in users visiting /login go to the dashboard", async ({ page }) => {
  await signIn(page, accounts.editor);
  await expect(page).toHaveURL(/\/dashboard$/);
  await page.goto("/login");
  await expect(page).toHaveURL(/\/dashboard$/);
});

test("an expiring access token is refreshed transparently with a rotated cookie", async ({
  page,
}) => {
  test.slow();
  await signIn(page, accounts.editor);
  await expect(page).toHaveURL(/\/dashboard$/);
  const before = await sessionCookie(page);

  // The proxy refreshes 30 s before expiry; wait until the token is inside that window.
  await page.waitForTimeout((MOCK_ACCESS_TTL_SECONDS - 30 + 2) * 1000);
  await page.reload();

  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(page.getByRole("complementary").getByLabel("Roles")).toHaveText("Content Editor");
  const after = await sessionCookie(page);
  expect(after?.value).toBeTruthy();
  expect(after?.value).not.toBe(before?.value);
  expect(after?.httpOnly).toBe(true);
});

test("a tampered session cookie is rejected", async ({ page }) => {
  await signIn(page, accounts.editor);
  await expect(page).toHaveURL(/\/dashboard$/);
  const cookie = (await sessionCookie(page))!;
  await page.context().addCookies([{ ...cookie, value: `${cookie.value.slice(0, -6)}AAAAAA` }]);
  await page.goto("/dashboard");
  await expect(page).toHaveURL(/\/login\?next=%2Fdashboard$/);
});

test("signing out clears the session and protects pages again", async ({ page }) => {
  await signIn(page, accounts.publisher);
  await expect(page).toHaveURL(/\/dashboard$/);
  await page.getByRole("button", { name: "Sign out" }).click();
  await expect(page).toHaveURL(/\/login\?signedOut=1$/);
  await expect(page.getByText("You have signed out.")).toBeVisible();
  expect(await sessionCookie(page)).toBeUndefined();
  await page.goto("/dashboard");
  await expect(page).toHaveURL(/\/login\?next=%2Fdashboard$/);
});

test("unknown routes render the not-found page", async ({ page }) => {
  await signIn(page, accounts.editor);
  await expect(page).toHaveURL(/\/dashboard$/);
  const response = await page.goto("/no-such-section");
  expect(response?.status()).toBe(404);
  await expect(page.getByRole("heading", { name: "Page not found" })).toBeVisible();
});

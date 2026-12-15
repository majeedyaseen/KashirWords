import { expect, test } from "@playwright/test";

test("root redirects to the dashboard inside the Studio shell", async ({ page }) => {
  await page.goto("/");
  await expect(page).toHaveURL(/\/dashboard$/);
  await expect(page).toHaveTitle("Dashboard · Kashir Words Studio");
  await expect(page.getByRole("heading", { level: 1, name: "Dashboard" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "No metrics yet" })).toBeVisible();

  const nav = page.getByRole("navigation", { name: "Studio sections" });
  await expect(nav.getByRole("link", { name: "Dashboard" })).toHaveAttribute(
    "aria-current",
    "page",
  );
  await expect(nav.getByRole("link")).toHaveCount(1);
  await expect(nav.getByText("Not yet implemented")).toHaveCount(7);

  await expect(page.getByText("Not connected yet")).toBeVisible();
  await page.screenshot({ path: "test-results/screenshots/dashboard.png", fullPage: true });
});

test("shows the configured API base URL without calling it", async ({ page }) => {
  await page.goto("/dashboard");
  await expect(page.getByText("http://localhost:8080/v1")).toBeVisible();
  await expect(page.getByText("Not connected yet")).toBeVisible();
});

test("unknown routes render the not-found page", async ({ page }) => {
  const response = await page.goto("/words");
  expect(response?.status()).toBe(404);
  await expect(page.getByRole("heading", { name: "Page not found" })).toBeVisible();
});

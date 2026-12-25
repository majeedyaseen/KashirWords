/** LIVE MODE with no API listening: the Studio must say so, never pretend. */
import { expect, test } from "@playwright/test";

test("live mode shows no mock banner and reports an unreachable API on sign-in", async ({
  page,
}) => {
  await page.goto("/dashboard");
  await expect(page).toHaveURL(/\/login\?next=%2Fdashboard$/);
  await expect(page.getByText("MOCK DATA")).toHaveCount(0);
  await expect(page.getByText("Mock accounts")).toHaveCount(0);

  await page.getByLabel("Email").fill("editor@example.test");
  await page.getByLabel("Password").fill("anything");
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page.getByRole("alert").filter({ hasText: "could not be reached" })).toBeVisible();
  expect(
    (await page.context().cookies()).find((cookie) => cookie.name === "kw_studio_session"),
  ).toBeUndefined();
});

test("the mock storage route does not exist in live mode", async ({ request }) => {
  expect(
    (await request.get("/api/mock-storage/00000000-0000-4000-8000-000000000000")).status(),
  ).toBe(404);
  expect(
    (
      await request.put("/api/mock-storage/00000000-0000-4000-8000-000000000000?token=x", {
        data: "x",
      })
    ).status(),
  ).toBe(404);
});

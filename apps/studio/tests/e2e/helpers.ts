import AxeBuilder from "@axe-core/playwright";
import { expect, type Page } from "@playwright/test";

export const MOCK_PASSWORD = "mock-password";
export const accounts = {
  superAdmin: "superadmin@mock.kashirwords.test",
  editor: "editor@mock.kashirwords.test",
  publisher: "publisher@mock.kashirwords.test",
} as const;

export async function signIn(page: Page, email: string, next?: string) {
  await page.goto(next ? `/login?next=${encodeURIComponent(next)}` : "/login");
  await page.getByLabel("Email").fill(email);
  await page.getByLabel("Password").fill(MOCK_PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  // The Server Action sets the cookie and redirects; wait for that before navigating elsewhere.
  await page.waitForURL((url) => url.pathname !== "/login");
}

export async function expectAccessible(page: Page) {
  const results = await new AxeBuilder({ page })
    .withTags(["wcag2a", "wcag2aa", "wcag21aa"])
    .analyze();
  expect(
    results.violations.flatMap((violation) =>
      violation.nodes.map(
        (node) => `${violation.id}: ${node.target.join(" ")} ${node.any[0]?.message ?? ""}`,
      ),
    ),
  ).toEqual([]);
}

export async function sessionCookie(page: Page) {
  return (await page.context().cookies()).find((cookie) => cookie.name === "kw_studio_session");
}

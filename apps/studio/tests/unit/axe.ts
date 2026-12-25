import axe from "axe-core";
import { expect } from "vitest";

/** Runs axe-core on a rendered container. jsdom cannot compute colour contrast, so that rule is
 *  covered by the Playwright axe checks instead. */
export async function expectNoAxeViolations(container: Element) {
  const results = await axe.run(container, { rules: { "color-contrast": { enabled: false } } });
  const summary = results.violations.map((violation) => `${violation.id}: ${violation.help}`);
  expect(summary).toEqual([]);
}

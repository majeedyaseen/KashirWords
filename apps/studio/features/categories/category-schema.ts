import { z } from "zod";

/** Mirrors CategoryInput (UX only; the API is final). */
export const categoryFormSchema = z.object({
  title: z
    .string()
    .trim()
    .min(1, "Enter a title.")
    .max(120, "Keep the title under 120 characters."),
  description: z.string().trim().max(500, "Keep the description under 500 characters."),
  themeKey: z
    .string()
    .trim()
    .regex(/^([a-z][A-Za-z0-9]*)?$/, "Use a camelCase theme key, e.g. dalLake."),
  sortOrder: z
    .number({ error: "Enter a whole number." })
    .int("Enter a whole number.")
    .min(0, "Use 0 or more."),
});

export type CategoryFormValues = z.infer<typeof categoryFormSchema>;

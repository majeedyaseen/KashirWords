const format = new Intl.DateTimeFormat("en-GB", {
  dateStyle: "medium",
  timeStyle: "short",
  timeZone: "UTC",
});

/** e.g. `16 Dec 2026, 10:00`; always UTC, so label it. */
export const formatUtc = (iso: string) => format.format(new Date(iso));

/** Only same-origin, absolute paths inside the Studio are allowed as post-login targets. */
export function safeNextPath(value: string | null | undefined, fallback = "/dashboard"): string {
  if (!value || !value.startsWith("/") || value.startsWith("//") || value.includes("\\")) {
    return fallback;
  }
  if (value === "/login" || value.startsWith("/login?") || value.startsWith("/api/")) {
    return fallback;
  }
  return value;
}

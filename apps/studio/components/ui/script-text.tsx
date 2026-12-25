import type { Script } from "@/lib/api/types";
import { cn } from "@/lib/utils/cn";

export const SCRIPT_LABELS: Record<Script, string> = {
  Arab: "Perso-Arabic",
  Deva: "Devanagari",
  Latn: "Roman",
};

/** lang/dir/font attributes for a Kashmiri written form (ADR-0004). */
export function scriptAttributes(script: Script) {
  return {
    lang: `ks-${script}`,
    dir: script === "Arab" ? ("rtl" as const) : ("ltr" as const),
    className:
      script === "Arab" ? "font-nastaliq" : script === "Deva" ? "font-devanagari" : undefined,
  };
}

export function ScriptText({
  script,
  children,
  className,
}: {
  script: Script;
  children: string;
  className?: string;
}) {
  const attrs = scriptAttributes(script);
  return (
    <span lang={attrs.lang} dir={attrs.dir} className={cn(attrs.className, className)}>
      {children}
    </span>
  );
}

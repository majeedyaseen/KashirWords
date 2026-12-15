import { SCRIPT_LABELS, ScriptText } from "@/components/ui/script-text";
import { VerificationBadge } from "@/components/ui/verification-badge";
import type { Asset, Category, Visual } from "@/lib/api/types";

import type { WordFormValues } from "./word-schema";

function VisualPreview({ visual }: { visual: Visual }) {
  if (visual.kind === "color") {
    return (
      <span className="flex items-center gap-2 text-sm text-ink-700">
        <span
          aria-hidden="true"
          className="size-8 rounded-md border border-ink-200"
          style={{ backgroundColor: visual.value }}
        />
        Colour {visual.value}
      </span>
    );
  }
  return (
    <span className="text-4xl" role="img" aria-label={`${visual.kind} ${visual.value}`}>
      {visual.value}
    </span>
  );
}

/** How the word reads with the current (unsaved) values. Shows only what exists — no placeholders. */
export function WordPreview({
  values,
  categories,
  visual,
  primaryImage,
}: {
  values: WordFormValues;
  categories: Category[];
  visual: Visual | null | undefined;
  primaryImage?: Asset;
}) {
  const english = values.translations.find((t) => t.language === "en")?.value.trim();
  const categoryTitles = categories
    .filter((c) => values.categoryIds.includes(c.id))
    .map((c) => c.title);

  return (
    <section
      aria-labelledby="word-preview-title"
      className="rounded-lg border border-ink-200 bg-white p-5"
    >
      <h2
        id="word-preview-title"
        className="text-xs font-medium tracking-wide text-ink-600 uppercase"
      >
        Preview
      </h2>
      {primaryImage?.deliveryUrl && (
        // eslint-disable-next-line @next/next/no-img-element -- API delivery URLs are not known to next/image
        <img
          src={primaryImage.deliveryUrl}
          alt={primaryImage.altText ?? ""}
          className="mt-3 max-h-40 w-full rounded-md bg-ink-50 object-contain"
        />
      )}
      <div className="mt-3 flex items-start gap-4">
        {visual && <VisualPreview visual={visual} />}
        <div className="min-w-0">
          <p className="text-lg font-semibold text-ink-900">
            {english || <span className="text-ink-500">No English translation</span>}
          </p>
          {categoryTitles.length > 0 && (
            <p className="text-xs text-ink-600">{categoryTitles.join(" · ")}</p>
          )}
        </div>
      </div>

      {values.writtenForms.filter((f) => f.value.trim()).length === 0 && (
        <p className="mt-4 text-sm text-ink-600">No Kashmiri written form yet.</p>
      )}
      <dl className="mt-4 flex flex-col gap-3">
        {values.writtenForms
          .filter((form) => form.value.trim())
          .map((form) => (
            <div key={form.script}>
              <dt className="flex items-center gap-2 text-xs text-ink-600">
                {SCRIPT_LABELS[form.script]} <VerificationBadge status={form.verificationStatus} />
              </dt>
              <dd className="mt-0.5 text-2xl text-ink-900">
                <ScriptText script={form.script}>{form.value.trim()}</ScriptText>
              </dd>
            </div>
          ))}
        {values.translations
          .filter((t) => t.language !== "en" && t.value.trim())
          .map((t, index) => (
            <div key={`${t.language}-${index}`}>
              <dt className="text-xs text-ink-600">Translation ({t.language})</dt>
              <dd lang={t.language} className="text-sm text-ink-900">
                {t.value.trim()}
              </dd>
            </div>
          ))}
      </dl>

      <p className="mt-4 text-xs text-ink-600">
        {values.audioAssetId ? "Pronunciation audio attached" : "No pronunciation audio"}
      </p>
    </section>
  );
}

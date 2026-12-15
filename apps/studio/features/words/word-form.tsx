"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState, useTransition } from "react";
import { useFieldArray, useForm, useWatch, type FieldPath } from "react-hook-form";

import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent } from "@/components/ui/dialog";
import { FormField } from "@/components/ui/form-field";
import { Input, Select, Textarea } from "@/components/ui/input";
import { SCRIPT_LABELS, scriptAttributes } from "@/components/ui/script-text";
import { useToast } from "@/components/ui/toast";
import { VerificationBadge } from "@/components/ui/verification-badge";
import { AudioPanel } from "@/features/assets/audio-panel";
import { ImagesPanel } from "@/features/assets/images-panel";
import type { Asset, Category, Word } from "@/lib/api/types";

import { findDuplicatesAction, saveWordAction, type DuplicateCandidate } from "./actions";
import { WordPreview } from "./word-preview";
import {
  SCRIPTS,
  formValuesFrom,
  statusAfterEdit,
  wordFormSchema,
  type WordFormValues,
} from "./word-schema";

export function WordForm({
  word,
  categories,
  canVerify,
  assets: initialAssets,
}: {
  word?: Word;
  categories: Category[];
  canVerify: boolean;
  /** Metadata of assets the API already knows (uploads made here are added). */
  assets: Record<string, Asset>;
}) {
  const router = useRouter();
  const notify = useToast();
  const [pending, startTransition] = useTransition();
  const [serverError, setServerError] = useState<string | null>(null);
  const [conflict, setConflict] = useState(false);
  const [duplicates, setDuplicates] = useState<DuplicateCandidate[]>([]);
  const [uploaded, setUploaded] = useState<Record<string, Asset>>({});
  const assets = { ...initialAssets, ...uploaded };
  const rememberAsset = (asset: Asset) => setUploaded((prev) => ({ ...prev, [asset.id]: asset }));

  const form = useForm<WordFormValues>({
    resolver: zodResolver(wordFormSchema),
    defaultValues: formValuesFrom(word),
  });
  const {
    control,
    register,
    handleSubmit,
    setValue,
    setError,
    reset,
    formState: { errors, isDirty },
  } = form;
  const forms = useFieldArray({ control, name: "writtenForms" });
  const translations = useFieldArray({ control, name: "translations" });
  const values = useWatch({ control }) as WordFormValues;

  // Re-sync when the server sends a newer revision (after save or "load latest").
  // Keyed on id + revision, so a refetch of the same revision never discards unsaved edits.
  const revisionKey = word ? `${word.id}@${word.revision}` : "new";
  useEffect(
    () => reset(formValuesFrom(word)),
    // eslint-disable-next-line react-hooks/exhaustive-deps -- revisionKey identifies `word`
    [revisionKey, reset],
  );

  const usedScripts = new Set(values.writtenForms?.map((f) => f.script));
  const nextScript = SCRIPTS.find((script) => !usedScripts.has(script));

  // Advisory duplicate check, debounced on written forms and English translation.
  const probeKey = JSON.stringify([
    values.writtenForms?.map((f) => [f.script, f.value?.trim()]),
    values.translations?.find((t) => t.language === "en")?.value?.trim(),
  ]);
  const lastProbe = useRef(probeKey);
  useEffect(() => {
    if (probeKey === lastProbe.current && word) return;
    lastProbe.current = probeKey;
    const timer = setTimeout(async () => {
      const result = await findDuplicatesAction({
        excludeId: word?.id,
        writtenForms: (values.writtenForms ?? []).map((f) => ({
          script: f.script,
          value: f.value ?? "",
        })),
        english: values.translations?.find((t) => t.language === "en")?.value,
      });
      setDuplicates(result);
    }, 600);
    return () => clearTimeout(timer);
    // eslint-disable-next-line react-hooks/exhaustive-deps -- probeKey captures the relevant values
  }, [probeKey]);

  function originalForm(script: string) {
    return word?.writtenForms.find((f) => f.script === script);
  }

  const onSubmit = handleSubmit((submitted) => {
    setServerError(null);
    startTransition(async () => {
      const result = await saveWordAction(
        word ? { id: word.id, revision: word.revision } : null,
        submitted,
      );
      if (result.ok) {
        notify({ title: word ? "Word saved" : "Word created as draft", tone: "success" });
        if (word) router.refresh();
        else router.push(`/words/${result.data.id}`);
        return;
      }
      if (result.kind === "expired") {
        router.push("/login?reason=expired");
        return;
      }
      if (result.kind === "conflict") {
        setConflict(true);
        return;
      }
      setServerError(result.message);
      for (const [field, message] of Object.entries(result.fieldErrors ?? {})) {
        setError(field as FieldPath<WordFormValues>, { message });
      }
    });
  });

  return (
    <form onSubmit={onSubmit} noValidate className="grid gap-8 lg:grid-cols-[minmax(0,1fr)_20rem]">
      <div className="flex flex-col gap-8">
        {serverError && <Alert tone="danger">{serverError}</Alert>}
        {duplicates.length > 0 && (
          <Alert tone="warning" title="Possible duplicate">
            <ul className="list-disc pl-4">
              {duplicates.map((candidate) => (
                <li key={candidate.id}>
                  <Link className="font-medium underline" href={`/words/${candidate.id}`}>
                    {candidate.label}
                  </Link>{" "}
                  — {candidate.reason}
                </li>
              ))}
            </ul>
          </Alert>
        )}

        <fieldset className="flex flex-col gap-4">
          <legend className="mb-3 text-base font-semibold">Kashmiri written forms</legend>
          <p className="text-sm text-ink-600">
            Enter exactly what a verified source gives. Never transliterate or convert between
            scripts.
          </p>
          {forms.fields.length === 0 && (
            <p className="text-sm text-ink-600">No written forms yet.</p>
          )}
          {forms.fields.map((field, index) => {
            const script = values.writtenForms?.[index]?.script ?? field.script;
            const status =
              values.writtenForms?.[index]?.verificationStatus ?? field.verificationStatus;
            const attrs = scriptAttributes(script);
            const valueField = register(`writtenForms.${index}.value`, {
              onChange: (event: React.ChangeEvent<HTMLInputElement>) =>
                setValue(
                  `writtenForms.${index}.verificationStatus`,
                  statusAfterEdit(event.target.value, originalForm(script)),
                ),
            });
            return (
              <div
                key={field.id}
                className="grid gap-3 rounded-lg border border-ink-200 bg-white p-4 sm:grid-cols-[13rem_minmax(0,1fr)]"
              >
                <FormField label="Script" error={errors.writtenForms?.[index]?.script?.message}>
                  <Select
                    {...register(`writtenForms.${index}.script`, {
                      onChange: () =>
                        setValue(`writtenForms.${index}.verificationStatus`, "unverified"),
                    })}
                  >
                    {SCRIPTS.map((option) => (
                      <option key={option} value={option}>
                        {SCRIPT_LABELS[option]} ({option})
                      </option>
                    ))}
                  </Select>
                </FormField>
                <FormField
                  label={`${SCRIPT_LABELS[script]} written form`}
                  error={errors.writtenForms?.[index]?.value?.message}
                  required
                >
                  <Input
                    {...valueField}
                    lang={attrs.lang}
                    dir={attrs.dir}
                    className={attrs.className ? `${attrs.className} h-12 text-lg` : undefined}
                    autoComplete="off"
                    spellCheck={false}
                  />
                </FormField>
                <div className="flex flex-wrap items-center gap-2 sm:col-span-2">
                  <VerificationBadge status={status} />
                  {canVerify && status !== "verified" && (
                    <Button
                      size="sm"
                      variant="secondary"
                      onClick={() =>
                        setValue(`writtenForms.${index}.verificationStatus`, "verified", {
                          shouldDirty: true,
                        })
                      }
                    >
                      Mark verified
                    </Button>
                  )}
                  {!canVerify && status !== "verified" && (
                    <span className="text-xs text-ink-600">
                      A reviewer or Super Admin verifies written forms.
                    </span>
                  )}
                  <Button
                    size="sm"
                    variant="ghost"
                    className="ml-auto"
                    onClick={() => forms.remove(index)}
                  >
                    Remove {SCRIPT_LABELS[script]} form
                  </Button>
                </div>
              </div>
            );
          })}
          {nextScript && (
            <Button
              variant="secondary"
              className="self-start"
              onClick={() =>
                forms.append({ script: nextScript, value: "", verificationStatus: "unverified" })
              }
            >
              Add written form
            </Button>
          )}
        </fieldset>

        <fieldset className="flex flex-col gap-4">
          <legend className="mb-3 text-base font-semibold">Translations</legend>
          {typeof errors.translations?.message === "string" && (
            <Alert tone="danger">{errors.translations.message}</Alert>
          )}
          {translations.fields.map((field, index) => (
            <div
              key={field.id}
              className="grid items-start gap-3 sm:grid-cols-[8rem_minmax(0,1fr)_auto]"
            >
              <FormField
                label="Language"
                error={errors.translations?.[index]?.language?.message}
                required
              >
                <Input {...register(`translations.${index}.language`)} autoComplete="off" />
              </FormField>
              <FormField
                label="Translation"
                error={errors.translations?.[index]?.value?.message}
                required
              >
                <Input
                  {...register(`translations.${index}.value`)}
                  lang={values.translations?.[index]?.language}
                />
              </FormField>
              <Button
                variant="ghost"
                className="sm:mt-7"
                disabled={translations.fields.length === 1}
                onClick={() => translations.remove(index)}
                aria-label={`Remove translation ${index + 1}`}
              >
                Remove
              </Button>
            </div>
          ))}
          <Button
            variant="secondary"
            className="self-start"
            onClick={() => translations.append({ language: "", value: "" })}
          >
            Add translation
          </Button>
        </fieldset>

        <fieldset className="flex flex-col gap-2">
          <legend className="mb-3 text-base font-semibold">Categories</legend>
          {categories.length === 0 ? (
            <p className="text-sm text-ink-600">
              No categories exist yet.{" "}
              <Link href="/categories" className="underline">
                Create one
              </Link>
              .
            </p>
          ) : (
            <div className="grid gap-2 sm:grid-cols-2">
              {categories.map((category) => (
                <label key={category.id} className="flex items-center gap-2 text-sm">
                  <input
                    type="checkbox"
                    value={category.id}
                    {...register("categoryIds")}
                    className="size-4 accent-ink-900"
                  />
                  {category.title}
                  {category.status === "archived" && (
                    <span className="text-xs text-ink-500">(archived)</span>
                  )}
                </label>
              ))}
            </div>
          )}
        </fieldset>

        <FormField
          label="Notes"
          hint="Usage, source of the written form, or context for reviewers."
          error={errors.notes?.message}
        >
          <Textarea {...register("notes")} />
        </FormField>

        <fieldset className="flex flex-col gap-3">
          <legend className="mb-3 text-base font-semibold">Audio and images</legend>
          <AudioPanel
            value={values.audioAssetId ?? null}
            savedValue={word?.audioAssetId ?? null}
            assets={assets}
            onUploaded={rememberAsset}
            onChange={(id) => setValue("audioAssetId", id, { shouldDirty: true })}
          />
          <ImagesPanel
            ids={values.imageAssetIds ?? []}
            primaryId={values.primaryImageAssetId ?? null}
            assets={assets}
            onUploaded={rememberAsset}
            dirty={
              JSON.stringify([values.imageAssetIds, values.primaryImageAssetId]) !==
              JSON.stringify([word?.imageAssetIds ?? [], word?.primaryImageAssetId ?? null])
            }
            onChange={(ids, primary) => {
              setValue("imageAssetIds", ids, { shouldDirty: true });
              setValue("primaryImageAssetId", primary, { shouldDirty: true });
            }}
          />
          {errors.primaryImageAssetId?.message && (
            <Alert tone="danger">{errors.primaryImageAssetId.message}</Alert>
          )}
        </fieldset>

        <div className="flex items-center gap-3 border-t border-ink-200 pt-6">
          <Button type="submit" loading={pending} disabled={word ? !isDirty : false}>
            {word ? "Save draft" : "Create draft"}
          </Button>
          <Link href="/words" className="text-sm text-ink-700 underline">
            Back to words
          </Link>
          <Button variant="ghost" className="ml-auto" notImplemented>
            Validate and publish
          </Button>
        </div>
      </div>

      <aside className="lg:sticky lg:top-6 lg:self-start">
        <WordPreview
          values={{
            writtenForms: values.writtenForms ?? [],
            translations: values.translations ?? [],
            categoryIds: values.categoryIds ?? [],
            notes: values.notes ?? "",
            audioAssetId: values.audioAssetId ?? null,
            imageAssetIds: values.imageAssetIds ?? [],
            primaryImageAssetId: values.primaryImageAssetId ?? null,
          }}
          categories={categories}
          visual={word?.visual}
          primaryImage={values.primaryImageAssetId ? assets[values.primaryImageAssetId] : undefined}
        />
      </aside>

      <Dialog open={conflict} onOpenChange={setConflict}>
        <DialogContent
          title="This word was changed by someone else"
          description="Your changes were not saved. Load the latest version to see their changes, then re-apply yours."
        >
          <div className="mt-6 flex justify-end gap-2">
            <Button variant="secondary" onClick={() => setConflict(false)}>
              Keep my edits on screen
            </Button>
            <Button
              onClick={() => {
                setConflict(false);
                router.refresh();
              }}
            >
              Load latest version
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </form>
  );
}

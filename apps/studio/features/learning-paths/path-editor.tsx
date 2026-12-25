"use client";

import { useRouter } from "next/navigation";
import { useId, useState, useTransition } from "react";

import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { ConflictDialog } from "@/components/ui/conflict-dialog";
import { ConfirmDialog } from "@/components/ui/dialog";
import { FormField } from "@/components/ui/form-field";
import { Input, Select } from "@/components/ui/input";
import { useToast } from "@/components/ui/toast";
import type { Category, LearningPath, LearningPathUnit, Lesson } from "@/lib/api/types";

import { saveLearningPathAction } from "./actions";
import { isLocal, newPath, newUnit, pathInputFrom, pathWarnings, sortUnits } from "./path-model";

function move<T>(items: T[], from: number, to: number): T[] {
  const next = [...items];
  const [item] = next.splice(from, 1);
  next.splice(to, 0, item!);
  return next;
}

/**
 * Edits draft learning paths: units, their category, map location key and lesson order. Each
 * changed path is saved in one transaction with the revision it was loaded at.
 */
export function PathEditor({
  initialPaths,
  lessons,
  categories,
}: {
  initialPaths: LearningPath[];
  lessons: Lesson[];
  categories: Category[];
}) {
  const router = useRouter();
  const notify = useToast();
  const [pending, startTransition] = useTransition();
  const [saved, setSaved] = useState(() => sortUnits(initialPaths));
  const [paths, setPaths] = useState(saved);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [serverError, setServerError] = useState<string | null>(null);
  const [conflict, setConflict] = useState(false);
  const lessonMap = new Map(lessons.map((l) => [l.id, l]));
  const categoryMap = new Map(categories.map((c) => [c.id, c]));
  const dirty = JSON.stringify(paths) !== JSON.stringify(saved);
  const warnings = pathWarnings(paths, lessonMap, categoryMap);

  const updatePath = (p: number, change: (path: LearningPath) => LearningPath) =>
    setPaths((all) => all.map((path, i) => (i === p ? change(path) : path)));
  const updateUnit = (p: number, u: number, change: Partial<LearningPathUnit>) =>
    updatePath(p, (path) => ({
      ...path,
      units: path.units.map((unit, i) => (i === u ? { ...unit, ...change } : unit)),
    }));

  function save() {
    setServerError(null);
    setErrors({});
    startTransition(async () => {
      let next = paths;
      let nextSaved = saved;
      const fieldErrors: Record<string, string> = {};
      let failure: string | null = null;
      for (const [p, path] of paths.entries()) {
        const before = saved.find((other) => other.id === path.id);
        if (before && JSON.stringify(before) === JSON.stringify(path)) continue;
        const result = await saveLearningPathAction(
          isLocal(path.id) ? null : { id: path.id, revision: path.revision },
          pathInputFrom(path),
        );
        if (result.ok) {
          const [fresh] = sortUnits([result.data]);
          next = next.map((other) => (other.id === path.id ? fresh! : other));
          nextSaved = before
            ? nextSaved.map((other) => (other.id === path.id ? fresh! : other))
            : [...nextSaved, fresh!];
          continue;
        }
        if (result.kind === "expired") {
          router.push("/login?reason=expired");
          return;
        }
        if (result.kind === "conflict") setConflict(true);
        else failure = result.message;
        for (const [field, message] of Object.entries(result.fieldErrors ?? {}))
          fieldErrors[`${p}.${field}`] = message;
      }
      setPaths(next);
      setSaved(nextSaved);
      setErrors(fieldErrors);
      setServerError(failure);
      if (JSON.stringify(next) === JSON.stringify(nextSaved)) {
        notify({ title: "Learning paths saved", tone: "success" });
        router.refresh();
      }
    });
  }

  return (
    <div className="flex flex-col gap-8">
      {serverError && <Alert tone="danger">{serverError}</Alert>}
      {paths.length === 0 && (
        <div className="flex flex-col items-start gap-3 rounded-lg border border-dashed border-ink-300 p-6">
          <p className="text-sm text-ink-700">No learning path exists yet.</p>
          <Button variant="secondary" onClick={() => setPaths([newPath()])}>
            Create a learning path
          </Button>
        </div>
      )}

      {paths.map((path, p) => (
        <section
          key={path.id}
          aria-label={`Learning path ${path.title || p + 1}`}
          className="flex flex-col gap-4"
        >
          <FormField
            label="Learning path title"
            error={errors[`${p}.title`]}
            required
            className="max-w-md"
          >
            <Input
              value={path.title}
              onChange={(event) =>
                updatePath(p, (current) => ({ ...current, title: event.target.value }))
              }
            />
          </FormField>

          <ol className="flex flex-col gap-4" aria-label="Units in order">
            {path.units.map((unit, u) => (
              <UnitCard
                key={unit.id}
                unit={unit}
                index={u}
                count={path.units.length}
                errorsFor={(field) => errors[`${p}.units.${u}.${field}`]}
                categories={categories}
                lessonMap={lessonMap}
                availableLessons={lessons.filter(
                  (lesson) =>
                    lesson.status !== "archived" &&
                    !paths.some((p) =>
                      p.units.some((other) => other.lessonIds.includes(lesson.id)),
                    ),
                )}
                onChange={(change) => updateUnit(p, u, change)}
                onMove={(to) =>
                  updatePath(p, (current) => ({ ...current, units: move(current.units, u, to) }))
                }
                onRemove={() =>
                  updatePath(p, (current) => ({
                    ...current,
                    units: current.units.filter((_, i) => i !== u),
                  }))
                }
              />
            ))}
          </ol>
          <Button
            variant="secondary"
            className="self-start"
            onClick={() =>
              updatePath(p, (current) => ({ ...current, units: [...current.units, newUnit()] }))
            }
          >
            Add unit
          </Button>
        </section>
      ))}

      {warnings.length > 0 && (
        <Alert tone="warning" title={`Check before publishing (${warnings.length})`}>
          <ul className="list-disc pl-4">
            {warnings.map((warning) => (
              <li key={warning}>{warning}</li>
            ))}
          </ul>
        </Alert>
      )}

      {paths.length > 0 && (
        <div className="flex items-center gap-3 border-t border-ink-200 pt-6">
          <Button loading={pending} disabled={!dirty} onClick={save}>
            Save learning paths
          </Button>
          <Button variant="ghost" disabled={!dirty || pending} onClick={() => setPaths(saved)}>
            Discard changes
          </Button>
          <p className="text-xs text-ink-600">
            {dirty ? "Unsaved changes." : "All changes saved."}
          </p>
        </div>
      )}

      <ConflictDialog
        open={conflict}
        onOpenChange={setConflict}
        item="learning path"
        onLoadLatest={() => router.refresh()}
      />
    </div>
  );
}

function UnitCard({
  unit,
  index,
  count,
  errorsFor,
  categories,
  lessonMap,
  availableLessons,
  onChange,
  onMove,
  onRemove,
}: {
  unit: LearningPathUnit;
  index: number;
  count: number;
  errorsFor: (field: string) => string | undefined;
  categories: Category[];
  lessonMap: Map<string, Lesson>;
  availableLessons: Lesson[];
  onChange: (change: Partial<LearningPathUnit>) => void;
  onMove: (to: number) => void;
  onRemove: () => void;
}) {
  const [toAdd, setToAdd] = useState("");
  const addId = useId();
  const name = `unit ${index + 1}`;
  const sameCategory = availableLessons.filter((l) => l.categoryId === unit.categoryId);
  const others = availableLessons.filter((l) => l.categoryId !== unit.categoryId);
  const lessonErrors = unit.lessonIds.map((_, l) => errorsFor(`lessonIds.${l}`)).filter(Boolean);

  return (
    <li
      className="flex flex-col gap-4 rounded-lg border border-ink-200 bg-white p-4"
      aria-label={`Unit ${index + 1}`}
    >
      <div className="flex items-center gap-2">
        <h2 className="text-sm font-semibold text-ink-900">
          Unit {index + 1}
          {unit.title.trim() && (
            <span className="font-normal text-ink-600"> · {unit.title.trim()}</span>
          )}
        </h2>
        <span className="ml-auto flex items-center gap-1">
          <Button
            size="sm"
            variant="ghost"
            disabled={index === 0}
            aria-label={`Move ${name} up`}
            onClick={() => onMove(index - 1)}
          >
            ↑
          </Button>
          <Button
            size="sm"
            variant="ghost"
            disabled={index === count - 1}
            aria-label={`Move ${name} down`}
            onClick={() => onMove(index + 1)}
          >
            ↓
          </Button>
          <ConfirmDialog
            trigger={
              <Button size="sm" variant="ghost">
                Remove {name}
              </Button>
            }
            title={`Remove ${name}?`}
            description="Its lessons stay in the lesson list but learners will not reach them until you place them in a unit. Nothing is saved until you press Save learning paths."
            confirmLabel="Remove unit"
            destructive
            onConfirm={onRemove}
          />
        </span>
      </div>
      <div className="grid gap-3 sm:grid-cols-3">
        <FormField label="Unit title" error={errorsFor("title")} required>
          <Input value={unit.title} onChange={(event) => onChange({ title: event.target.value })} />
        </FormField>
        <FormField label="Category" error={errorsFor("categoryId")} required>
          <Select
            value={unit.categoryId}
            onChange={(event) => onChange({ categoryId: event.target.value })}
          >
            <option value="">Choose a category</option>
            {categories.map((category) => (
              <option key={category.id} value={category.id}>
                {category.title}
                {category.status === "archived" ? " (archived)" : ""}
              </option>
            ))}
          </Select>
        </FormField>
        <FormField
          label="Map location key"
          hint="camelCase key agreed with the iOS map. Leave empty if none."
          error={errorsFor("locationKey")}
        >
          <Input
            value={unit.locationKey ?? ""}
            autoComplete="off"
            spellCheck={false}
            onChange={(event) => onChange({ locationKey: event.target.value.trim() || null })}
          />
        </FormField>
      </div>

      <div className="flex flex-col gap-2">
        <h3 className="text-sm font-medium text-ink-900">Lessons ({unit.lessonIds.length})</h3>
        {lessonErrors.length > 0 && <Alert tone="danger">{lessonErrors.join(" ")}</Alert>}
        {unit.lessonIds.length === 0 ? (
          <p className="text-sm text-ink-600">No lessons in this unit.</p>
        ) : (
          <ol
            className="flex flex-col divide-y divide-ink-100 rounded-md border border-ink-200"
            aria-label={`Lessons in unit ${index + 1}`}
          >
            {unit.lessonIds.map((id, l) => {
              const lesson = lessonMap.get(id);
              const title = lesson?.title ?? "Missing lesson";
              return (
                <li key={id} className="flex items-center gap-3 px-3 py-1.5 text-sm">
                  <span className="w-5 text-right text-ink-600 tabular-nums">{l + 1}.</span>
                  <span className="text-ink-900">{title}</span>
                  {lesson && lesson.exerciseSequence.length === 0 && (
                    <span className="text-xs text-warning-800">No exercises</span>
                  )}
                  <span className="ml-auto flex items-center gap-1">
                    <Button
                      size="sm"
                      variant="ghost"
                      disabled={l === 0}
                      aria-label={`Move ${title} up`}
                      onClick={() => onChange({ lessonIds: move(unit.lessonIds, l, l - 1) })}
                    >
                      ↑
                    </Button>
                    <Button
                      size="sm"
                      variant="ghost"
                      disabled={l === unit.lessonIds.length - 1}
                      aria-label={`Move ${title} down`}
                      onClick={() => onChange({ lessonIds: move(unit.lessonIds, l, l + 1) })}
                    >
                      ↓
                    </Button>
                    <Button
                      size="sm"
                      variant="ghost"
                      aria-label={`Remove ${title} from ${name}`}
                      onClick={() =>
                        onChange({ lessonIds: unit.lessonIds.filter((other) => other !== id) })
                      }
                    >
                      Remove
                    </Button>
                  </span>
                </li>
              );
            })}
          </ol>
        )}
        <div className="flex flex-wrap items-end gap-2">
          <div className="flex flex-col gap-1.5">
            <label htmlFor={addId} className="text-sm text-ink-700">
              Add a lesson to {name}
            </label>
            <Select
              id={addId}
              value={toAdd}
              onChange={(event) => setToAdd(event.target.value)}
              className="min-w-64"
            >
              <option value="">Choose a lesson</option>
              {sameCategory.length > 0 && (
                <optgroup label="Same category">
                  {sameCategory.map((lesson) => (
                    <option key={lesson.id} value={lesson.id}>
                      {lesson.title}
                    </option>
                  ))}
                </optgroup>
              )}
              {others.length > 0 && (
                <optgroup label="Other lessons">
                  {others.map((lesson) => (
                    <option key={lesson.id} value={lesson.id}>
                      {lesson.title}
                    </option>
                  ))}
                </optgroup>
              )}
            </Select>
          </div>
          <Button
            variant="secondary"
            disabled={!toAdd}
            onClick={() => {
              onChange({ lessonIds: [...unit.lessonIds, toAdd] });
              setToAdd("");
            }}
          >
            Add lesson
          </Button>
        </div>
      </div>
    </li>
  );
}

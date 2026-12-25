"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import { useRouter } from "next/navigation";
import { useState, useTransition, type ReactNode } from "react";
import { useForm } from "react-hook-form";

import { Alert } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Dialog, DialogClose, DialogContent, DialogTrigger } from "@/components/ui/dialog";
import { FormField } from "@/components/ui/form-field";
import { Input, Textarea } from "@/components/ui/input";
import { useToast } from "@/components/ui/toast";
import type { Category } from "@/lib/api/types";

import { saveCategoryAction } from "./actions";
import { categoryFormSchema, type CategoryFormValues } from "./category-schema";

export function CategoryFormDialog({
  category,
  nextSortOrder,
  trigger,
}: {
  category?: Category;
  nextSortOrder: number;
  trigger: ReactNode;
}) {
  const [open, setOpen] = useState(false);
  const [serverError, setServerError] = useState<string | null>(null);
  const [pending, startTransition] = useTransition();
  const router = useRouter();
  const notify = useToast();
  const defaults: CategoryFormValues = {
    title: category?.title ?? "",
    description: category?.description ?? "",
    themeKey: category?.themeKey ?? "",
    sortOrder: category?.sortOrder ?? nextSortOrder,
  };
  const {
    register,
    handleSubmit,
    reset,
    setError,
    formState: { errors },
  } = useForm<CategoryFormValues>({
    resolver: zodResolver(categoryFormSchema),
    defaultValues: defaults,
  });

  const onSubmit = handleSubmit((values) => {
    setServerError(null);
    startTransition(async () => {
      const result = await saveCategoryAction(
        category ? { id: category.id, revision: category.revision } : null,
        values,
      );
      if (result.ok) {
        notify({ title: category ? "Category saved" : "Category created", tone: "success" });
        setOpen(false);
        router.refresh();
        return;
      }
      setServerError(result.message);
      for (const [field, message] of Object.entries(result.fieldErrors ?? {})) {
        setError(field as keyof CategoryFormValues, { message });
      }
    });
  });

  return (
    <Dialog
      open={open}
      onOpenChange={(next) => {
        if (pending) return;
        setOpen(next);
        if (next) {
          reset(defaults);
          setServerError(null);
        }
      }}
    >
      <DialogTrigger asChild>{trigger}</DialogTrigger>
      <DialogContent title={category ? `Edit “${category.title}”` : "New category"}>
        <form onSubmit={onSubmit} noValidate className="mt-4 flex flex-col gap-4">
          {serverError && <Alert tone="danger">{serverError}</Alert>}
          <FormField label="Title" error={errors.title?.message} required>
            <Input {...register("title")} />
          </FormField>
          <FormField label="Description" error={errors.description?.message}>
            <Textarea {...register("description")} />
          </FormField>
          <FormField
            label="Visual theme key"
            hint="Theme id understood by the iOS app, e.g. dalLake or chinarGarden. Leave empty if unsure."
            error={errors.themeKey?.message}
          >
            <Input {...register("themeKey")} />
          </FormField>
          <FormField
            label="Sort order"
            hint="Lower numbers come first."
            error={errors.sortOrder?.message}
            required
          >
            <Input
              type="number"
              inputMode="numeric"
              {...register("sortOrder", { valueAsNumber: true })}
            />
          </FormField>
          <div className="flex items-center justify-between gap-2 rounded-md bg-ink-50 px-3 py-2 text-sm text-ink-700">
            <span>Category illustration</span>
            <Button size="sm" variant="secondary" notImplemented>
              Upload
            </Button>
          </div>
          <div className="mt-2 flex justify-end gap-2">
            <DialogClose asChild>
              <Button variant="secondary" disabled={pending}>
                Cancel
              </Button>
            </DialogClose>
            <Button type="submit" loading={pending}>
              {category ? "Save category" : "Create category"}
            </Button>
          </div>
        </form>
      </DialogContent>
    </Dialog>
  );
}

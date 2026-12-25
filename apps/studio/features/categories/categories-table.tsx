import { ApiErrorView } from "@/components/ui/api-error-view";
import { Button } from "@/components/ui/button";
import { DataTable } from "@/components/ui/data-table";
import { EmptyState } from "@/components/ui/states";
import { StatusBadge } from "@/components/ui/status-badge";
import { listCategories } from "@/lib/api/admin";
import { settle } from "@/lib/api/settle";

import { CategoryFormDialog } from "./category-form-dialog";
import { CategoryRowActions } from "./category-row-actions";

export async function CategoriesTable() {
  const result = await settle(listCategories());
  if (!result.ok) return <ApiErrorView error={result.error} title="Could not load categories" />;

  const categories = [...result.data].sort((a, b) => a.sortOrder - b.sortOrder);
  const nextSortOrder = (categories.at(-1)?.sortOrder ?? -1) + 1;
  const newButton = (
    <CategoryFormDialog nextSortOrder={nextSortOrder} trigger={<Button>New category</Button>} />
  );

  return (
    <div className="flex flex-col gap-4">
      <div className="flex justify-end">{newButton}</div>
      {categories.length === 0 ? (
        <EmptyState
          title="No categories yet"
          description="Create the first category to group words."
        />
      ) : (
        <DataTable
          caption="Categories in display order"
          rows={categories}
          rowKey={(row) => row.id}
          columns={[
            {
              key: "order",
              header: "Order",
              cell: (row) => row.sortOrder,
              className: "w-20 tabular-nums",
            },
            {
              key: "title",
              header: "Title",
              cell: (row) => (
                <div>
                  <p className="font-medium">{row.title}</p>
                  {row.description && <p className="text-xs text-ink-600">{row.description}</p>}
                </div>
              ),
            },
            {
              key: "theme",
              header: "Theme",
              cell: (row) => row.themeKey ?? <span className="text-ink-600">—</span>,
            },
            { key: "status", header: "Status", cell: (row) => <StatusBadge status={row.status} /> },
            {
              key: "actions",
              header: <span className="sr-only">Actions</span>,
              className: "text-right",
              cell: (row) => (
                <CategoryRowActions
                  category={row}
                  isFirst={row.id === categories[0]?.id}
                  isLast={row.id === categories.at(-1)?.id}
                  nextSortOrder={nextSortOrder}
                />
              ),
            },
          ]}
        />
      )}
    </div>
  );
}

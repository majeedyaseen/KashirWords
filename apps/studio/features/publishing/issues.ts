import type { AuditEntityType, ValidationIssue } from "@/lib/api/types";

export const ENTITY_LABELS: Record<AuditEntityType, string> = {
  word: "Word",
  category: "Category",
  lesson: "Lesson",
  learningPath: "Learning path",
  asset: "Asset",
  publication: "Publication",
  user: "User",
  rewardConfiguration: "Reward configuration",
  featureConfiguration: "Feature configuration",
  entitlementConfiguration: "Entitlement configuration",
};

/** Where Studio shows an item; undefined when it has no page for it. */
export function entityHref(type?: AuditEntityType, id?: string | null): string | undefined {
  switch (type) {
    case "word":
      return id ? `/words/${id}` : "/words";
    case "lesson":
      return id ? `/lessons/${id}` : "/lessons";
    case "category":
      return "/categories";
    case "learningPath":
      return "/learning-paths";
    case "asset":
      return "/assets";
    case "publication":
      return "/publishing";
    default:
      return undefined;
  }
}

const FIELD_LABELS: Record<string, string> = {
  audioAssetId: "Audio",
  categoryId: "Category",
  exerciseSequence: "Exercise",
  illustrationAssetId: "Illustration",
  imageAssetIds: "Image",
  lessonIds: "Lesson",
  rewardConfigurationId: "Rewards",
  units: "Unit",
  wordIds: "Word",
  writtenForms: "Written form",
};

const sentence = (key: string) => {
  const words = key.replace(/([A-Z])/g, " $1").toLowerCase();
  return words.charAt(0).toUpperCase() + words.slice(1);
};

/** `units[0].lessonIds[2]` → `Unit 1 › Lesson 3` */
export function describeField(field: string): string {
  return field
    .split(".")
    .filter((part) => part !== "config")
    .map((part) => {
      const [, key = part, index] = /^(\w+)(?:\[(\d+)\])?$/.exec(part) ?? [];
      const label = FIELD_LABELS[key] ?? sentence(key);
      return index === undefined ? label : `${label} ${Number(index) + 1}`;
    })
    .join(" › ");
}

export interface IssueGroup {
  key: string;
  entityType?: AuditEntityType;
  entityId?: string;
  issues: ValidationIssue[];
}

/** One group per item, in the order the API reports them. */
export function groupIssues(issues: readonly ValidationIssue[]): IssueGroup[] {
  const groups = new Map<string, IssueGroup>();
  for (const issue of issues) {
    const key = `${issue.entityType ?? "draft"}:${issue.entityId ?? ""}`;
    const group = groups.get(key) ?? {
      key,
      entityType: issue.entityType,
      entityId: issue.entityId,
      issues: [],
    };
    group.issues.push(issue);
    groups.set(key, group);
  }
  return [...groups.values()];
}

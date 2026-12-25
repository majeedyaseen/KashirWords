import type { components, paths } from "./schema";

export type Schemas = components["schemas"];
export type AdminUser = Schemas["AdminUser"];
export type Role = Schemas["Role"];
export type TokenPair = Schemas["TokenPair"];
export type ApiErrorBody = Schemas["Error"];
export type ValidationIssue = Schemas["ValidationIssue"];

export type Word = Schemas["Word"];
export type WordInput = Schemas["WordInput"];
export type WrittenForm = Schemas["WrittenForm"];
export type Script = WrittenForm["script"];
export type VerificationStatus = Schemas["VerificationStatus"];
export type Translation = Schemas["Translation"];
export type Visual = Schemas["Visual"];
export type ContentStatus = Schemas["ContentStatus"];
export type Category = Schemas["Category"];
export type CategoryInput = Schemas["CategoryInput"];
export type Publication = Schemas["Publication"];
export type PublishRequest = Schemas["PublishRequest"];
export type ValidationReport = Schemas["ValidationReport"];
export type AuditEntry = Schemas["AuditEntry"];
export type AuditEntityType = Schemas["AuditEntityType"];
export type AuditPage = Schemas["AuditPage"];
export type AuditQuery = NonNullable<paths["/admin/audit-log"]["get"]["parameters"]["query"]>;

export type WordPage = Schemas["WordPage"];
export type WordQuery = NonNullable<paths["/admin/words"]["get"]["parameters"]["query"]>;
export type DashboardSummary = Schemas["Dashboard"];
export type DuplicateCheckResult = Schemas["DuplicateCheckResult"];
export type CategoryReorderRequest = Schemas["CategoryReorderRequest"];
export type ContentPackage = Schemas["ContentPackage"];

export type Asset = Schemas["Asset"];
export type AssetStatus = Schemas["AssetStatus"];
export type AssetKind = Asset["kind"];
export type AssetQuery = NonNullable<paths["/admin/assets"]["get"]["parameters"]["query"]>;
export type AssetPage = Schemas["AssetPage"];
export type AssetUpdate = Schemas["AssetUpdate"];
export type UploadIntentInput = Schemas["UploadIntentRequest"];
export type UploadIntent = Schemas["UploadIntent"];

export type Lesson = Schemas["Lesson"];
export type LessonInput = Schemas["LessonInput"];
export type ExerciseStep = Schemas["ExerciseStep"];
export type ExerciseType = Schemas["ExerciseType"];
export type Difficulty = ExerciseStep["difficulty"];
export type Entitlement = NonNullable<Lesson["entitlement"]>;
export type LearningPath = Schemas["LearningPath"];
export type LearningPathUnit = LearningPath["units"][number];
export type LearningPathInput = Schemas["LearningPathInput"];
export type LessonQuery = NonNullable<paths["/admin/lessons"]["get"]["parameters"]["query"]>;
export type RewardConfiguration = Schemas["RewardConfiguration"];

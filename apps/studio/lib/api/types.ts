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

export type WordPage =
  paths["/admin/words"]["get"]["responses"]["200"]["content"]["application/json"];
export type WordQuery = NonNullable<paths["/admin/words"]["get"]["parameters"]["query"]>;
export type DashboardSummary =
  paths["/admin/dashboard"]["get"]["responses"]["200"]["content"]["application/json"];

export type Asset = Schemas["Asset"];
export type AssetStatus = Schemas["AssetStatus"];
export type AssetKind = Asset["kind"];
export type AssetQuery = NonNullable<paths["/admin/assets"]["get"]["parameters"]["query"]>;
export type UploadIntentInput =
  paths["/admin/assets/upload-intents"]["post"]["requestBody"]["content"]["application/json"];
export type UploadIntent =
  paths["/admin/assets/upload-intents"]["post"]["responses"]["201"]["content"]["application/json"];

export type Lesson = Schemas["Lesson"];
export type LessonInput = Schemas["LessonInput"];
export type ExerciseStep = Schemas["ExerciseStep"];
export type ExerciseType = Schemas["ExerciseType"];
export type Difficulty = ExerciseStep["difficulty"];
export type Entitlement = NonNullable<Lesson["entitlement"]>;
export type LearningPath = Schemas["LearningPath"];
export type LearningPathUnit = LearningPath["units"][number];
export type RewardConfiguration = Schemas["RewardConfiguration"];

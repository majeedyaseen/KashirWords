import Vapor

func routes(_ app: Application) throws {
    let v1 = app.grouped("v1")
    try v1.grouped("health").register(collection: HealthController())
    try v1.grouped("auth").register(collection: AuthController())
    try v1.register(collection: PublishedContentController())

    // Everything under /admin needs a valid admin session; each controller adds the permission.
    let admin = v1.grouped("admin").grouped(AdminAuthMiddleware())
    try admin.register(collection: UserController())
    try admin.register(collection: WordController())
    try admin.register(collection: CategoryController())
    try admin.register(collection: LessonController())
    try admin.register(collection: LearningPathController())
    try admin.register(collection: AssetController())
    try admin.register(collection: PublishingController())
    try admin.register(collection: AuditLogController())
    try admin.register(collection: DashboardController())
}

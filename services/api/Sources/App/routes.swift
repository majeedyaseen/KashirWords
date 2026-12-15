import Vapor

func routes(_ app: Application) throws {
    let v1 = app.grouped("v1")
    try v1.grouped("health").register(collection: HealthController())
}

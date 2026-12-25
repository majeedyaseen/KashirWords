import Logging
import Vapor

/// Process entry point. Bootstraps logging before the application exists so every log line
/// (including Vapor's own) goes through the configured handler — JSON in deployed environments.
@main
enum Entrypoint {
    static func main() async throws {
        var env = try Environment.detect()
        env = EnvironmentResolver.resolve(env, processEnvironment: ProcessInfo.processInfo.environment)
        let logFormat = LogFormat.resolve(
            explicit: ProcessInfo.processInfo.environment["LOG_FORMAT"],
            environment: env
        )
        try LoggingSystem.bootstrap(from: &env) { level in
            { label in
                switch logFormat {
                case .json:
                    var handler = JSONLogHandler(label: label)
                    handler.logLevel = level
                    return handler
                case .text:
                    var handler = StreamLogHandler.standardOutput(label: label)
                    handler.logLevel = level
                    return handler
                }
            }
        }

        let app = try await Application.make(env)
        do {
            try await configure(app)
            try await app.execute()
        } catch let failure as CommandFailure {
            // A mistake by the operator, not a crash: say what is wrong and exit with an error.
            app.console.error(failure.description)
            try? await app.asyncShutdown()
            exit(1)
        } catch {
            app.logger.report(error: error)
            try? await app.asyncShutdown()
            throw error
        }
        try await app.asyncShutdown()
    }
}

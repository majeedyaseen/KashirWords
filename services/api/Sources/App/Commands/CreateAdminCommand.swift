import Vapor

/// `App create-admin --email … --name … [--role superAdmin] [--password-stdin]`
///
/// The only way to create the first account. The password is typed at a hidden prompt, or read from
/// standard input for scripts; it is never an argument (arguments show up in process lists and
/// shell history) and is never printed.
struct CreateAdminCommand: AsyncCommand {
    struct Signature: CommandSignature {
        @Option(name: "email", help: "Email used to sign in")
        var email: String?
        @Option(name: "name", help: "Display name")
        var name: String?
        @Option(name: "role", help: "superAdmin (default), publisher or contentEditor")
        var role: String?
        @Flag(name: "password-stdin", help: "Read the password from the first line of standard input")
        var passwordFromStdin: Bool
        init() {}
    }

    let help = "Creates an admin user for Studio"

    func run(using context: CommandContext, signature: Signature) async throws {
        let app = context.application
        guard let role = Role(rawValue: signature.role ?? Role.superAdmin.rawValue) else {
            throw CommandFailure("Unknown role. Use superAdmin, publisher or contentEditor.")
        }
        let email = signature.email ?? context.console.ask("Email:")
        let name = signature.name ?? context.console.ask("Display name:")
        let password: String
        if signature.passwordFromStdin {
            password = readLine(strippingNewline: true) ?? ""
        } else {
            password = context.console.ask("Password (at least \(String(PasswordHasher.minimumLength)) characters):", isSecure: true)
            guard context.console.ask("Repeat password:", isSecure: true) == password else {
                throw CommandFailure("The passwords do not match. Nothing was created.")
            }
        }

        let service = UserService(database: app.db, hasher: app.passwordHasher, context: ChangeContext(actor: .command))
        do {
            let user = try await service.create(.init(email: email, displayName: name, roles: [role], initialPassword: password))
            context.console.info("Created \(role.rawValue) \(user.email) (\(user.id.description))")
        } catch let error as APIError {
            let details = (error.details ?? []).map { "\n  \($0.field ?? ""): \($0.message)" }.joined()
            throw CommandFailure("\(error.reason)\(details)")
        }
    }
}

/// A command error whose text is shown to the operator as is.
struct CommandFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

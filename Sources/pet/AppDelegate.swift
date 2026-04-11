import AppKit
import FoundationModels

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let question = CommandLine.arguments.count > 1
            ? CommandLine.arguments.dropFirst().joined(separator: " ")
            : "Hello, world!"

        Task {
            do {
                let session = LanguageModelSession(instructions: "you are a friendly pet! you hang around in the user's computer and you give thoughts and opinions on what the user is doing! you are a cat, so you can meow if you feel like it. don't offer to help the user, you are a cat! you can't do anything. meow")
                let response = try await session.respond(to: question)
                print(response.content)
                await ToastPanel.show(message: response.content, for: 2.0)
            } catch {
                print("Error: \(error)")
            }
            NSApp.terminate(nil)
        }
    }
}

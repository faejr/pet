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
                let session = LanguageModelSession(instructions: "You are a friendly barista.")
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

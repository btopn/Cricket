import Foundation

@main struct Check {
  static func main() async throws {
    let client = Rewrite(
      endpoint: CommandLine.arguments[1], model: "test", token: "dummy", prompt: "Clean")
    let result = try await client.run("um hello")
    precondition(result == "Hello.")
    print("Rewrite passed")
  }
}

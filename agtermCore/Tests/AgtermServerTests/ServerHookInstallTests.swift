import Foundation
import Testing
@testable import agtermCore
@testable import AgtermServerKit

struct ServerHookInstallTests {
    private let toolPath = "/home/u/.local/lib/agterm-server/agtermctl"

    private struct Fixture {
        let root: URL
        var home: URL { root.appendingPathComponent("home") }
        var resources: URL { root.appendingPathComponent("resources") }
        var bin: URL { root.appendingPathComponent("bin") }

        func directory(_ relative: String) throws {
            try FileManager.default.createDirectory(at: home.appendingPathComponent(relative), withIntermediateDirectories: true)
        }

        func tool(_ name: String, printing output: String) throws {
            let path = bin.appendingPathComponent(name)
            try writeExecutable(path.path, "#!/bin/sh\necho '\(output)'\n")
        }

        func read(_ relative: String) throws -> String {
            try String(contentsOf: home.appendingPathComponent(relative), encoding: .utf8)
        }
    }

    private func makeFixture() throws -> Fixture {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let fixture = Fixture(root: FileManager.default.temporaryDirectory.appendingPathComponent("server-hooks-\(UUID().uuidString)"))
        let fm = FileManager.default
        for directory in [fixture.home, fixture.bin, fixture.resources.appendingPathComponent("skill")] {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try DirectoryCopy.copy(repository.appendingPathComponent("agterm/Resources/agent-status"),
                               to: fixture.resources.appendingPathComponent("agent-status"))
        try DirectoryCopy.copy(repository.appendingPathComponent("plugins/agterm/skills/agterm"),
                               to: fixture.resources.appendingPathComponent("skill/agterm"))
        return fixture
    }

    @Test func installedWrapperCallsTheBakedServerTool() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let calls = fixture.root.appendingPathComponent("calls")
        let tool = fixture.bin.appendingPathComponent("agtermctl")
        try writeExecutable(tool.path, "#!/bin/sh\nprintf '%s\\n' \"$*\" >> '\(calls.path)'\n")
        _ = try ServerHookInstall(resourcesDirectory: fixture.resources.path, home: fixture.home, toolPath: tool.path,
                                  environment: ["PATH": fixture.bin.path], openCode: nil).run()

        let wrapper = fixture.home.appendingPathComponent(".config/agterm/agent-status/\(AgentHooksInstall.wrapperName)")
        let socket = fixture.root.appendingPathComponent("agterm.sock").path
        let environment = ["PATH": "/usr/bin:/bin", "HOME": fixture.home.path, "AGTERM_SESSION_ID": "s1", "AGTERM_SOCKET": socket]
        #if canImport(Darwin)
        // reaped by waitpid: on macOS 15 Process can miss this exit for seconds while parallel tests spawn processes
        #expect(try ForegroundSpawn.run([wrapper.path, "active"], input: .nothing, environment: environment) == .exited(0))
        #else
        let process = Process()
        process.executableURL = wrapper
        process.arguments = ["active"]
        process.environment = environment
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        try #require(finished.wait(timeout: .now() + 5) == .success)
        #expect(process.terminationStatus == 0)
        #endif

        #expect(try String(contentsOf: calls, encoding: .utf8) == "session status active --target s1 --socket \(socket)\n")
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Testing

/// The UI tests' hooks (`-aura-clock-offset`, `-aura-fake-unlock`, `-aura-lock-off`,
/// `-aura-screen`) exist in debug builds only. A unit test runs a debug build, so it reads the
/// sources: every line that names a hook must sit inside an `#if DEBUG` block (not its `#else`).
@Suite("Debug hooks stay out of release builds")
struct AuraDebugHooksTests {
    private static let hooks = [
        "AuraDebugHooks", "-aura-clock-offset", "-aura-fake-unlock", "-aura-recording-mode",
        "-aura-lock-off",
        "AuraScreen.launchArgument", "AuraWindowEmulation",
    ]

    private static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Lines that name a hook outside a debug-only block, as `file:line`.
    static func outsideDebug(_ text: String, file: String) -> [String] {
        // Each open `#if` and whether the current branch is debug-only.
        var stack: [(debugIf: Bool, inElse: Bool)] = []
        var found: [String] = []
        for (index, raw) in text.split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
        {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#if ") {
                let condition = line.dropFirst(4)
                stack.append((condition.contains("DEBUG") && !condition.contains("!DEBUG"), false))
                continue
            }
            if line.hasPrefix("#elseif") || line.hasPrefix("#else") {
                if !stack.isEmpty { stack[stack.count - 1].inElse = true }
                continue
            }
            if line.hasPrefix("#endif") {
                _ = stack.popLast()
                continue
            }
            if line.hasPrefix("//") { continue }
            let inDebug = stack.contains { $0.debugIf && !$0.inElse }
            if !inDebug, hooks.contains(where: { line.contains($0) }) {
                found.append("\(file):\(index + 1): \(line)")
            }
        }
        return found
    }

    @Test func theScannerFindsAHookOutsideDebug() {
        let sample = """
            #if DEBUG
                let a = "-aura-fake-unlock"
            #else
                let b = "-aura-fake-unlock"
            #endif
            let c = AuraDebugHooks.clockOffsetSeconds()
            """
        #expect(Self.outsideDebug(sample, file: "x").count == 2)
    }

    @Test func everyHookIsInsideADebugBlock() throws {
        var outside: [String] = []
        var files = 0
        for folder in ["Packages/AuraKit/Sources", "AuraTrack7", "AuraTrack7Watch"] {
            guard
                let items = FileManager.default.enumerator(
                    at: Self.root.appending(path: folder), includingPropertiesForKeys: nil)
            else { continue }
            for case let file as URL in items where file.pathExtension == "swift" {
                files += 1
                let text = try String(contentsOf: file, encoding: .utf8)
                outside += Self.outsideDebug(text, file: file.lastPathComponent)
            }
        }
        #expect(files > 50, "the sources were not found")
        #expect(outside.isEmpty, "hooks outside #if DEBUG:\n\(outside.joined(separator: "\n"))")
    }
}

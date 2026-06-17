import Foundation

struct AssistantExecutableLocator {
    let executableName: String
    var extraCandidateDirectories: [String]
    var environment: [String: String] = ProcessInfo.processInfo.environment
    var isExecutableFile: (String) -> Bool = AssistantExecutableLocator.defaultIsExecutableFile

    func locate() -> String? {
        candidatePaths().first(where: isExecutableFile)
    }

    func candidatePaths() -> [String] {
        Self.candidatePaths(
            executableName: executableName,
            extraCandidateDirectories: extraCandidateDirectories,
            environment: environment
        )
    }

    static func candidatePaths(
        executableName: String,
        extraCandidateDirectories: [String],
        environment: [String: String]
    ) -> [String] {
        var paths: [String] = []

        for dir in extraCandidateDirectories {
            paths.append("\(dir)/\(executableName)")
        }

        if let path = environment["PATH"] {
            paths.append(contentsOf: path
                .split(separator: ":")
                .map { "\($0)/\(executableName)" })
        }

        return paths.reduce(into: []) { uniquePaths, path in
            if !uniquePaths.contains(path) {
                uniquePaths.append(path)
            }
        }
    }

    private static func defaultIsExecutableFile(_ path: String) -> Bool {
        FileManager.default.isExecutableFile(atPath: path)
    }
}

struct CodexExecutableLocator {
    var environment: [String: String] = ProcessInfo.processInfo.environment
    var isExecutableFile: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }

    func locate() -> String? {
        Self.candidatePaths(environment: environment).first(where: isExecutableFile)
    }

    static func candidatePaths(environment: [String: String]) -> [String] {
        var extra: [String] = []
        if let home = environment["HOME"], !home.isEmpty {
            extra.append("\(home)/.local/bin")
        }

        extra.append("/opt/homebrew/bin")
        extra.append("/usr/local/bin")

        return AssistantExecutableLocator.candidatePaths(
            executableName: "codex",
            extraCandidateDirectories: extra,
            environment: environment
        )
    }
}

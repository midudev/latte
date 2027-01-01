import Foundation

/// Reconoce Claude Code por su ejecutable o por el script que ejecuta Node o Bun.
nonisolated enum ClaudeCodeProcess {
    /// Script de la CLI en el paquete de npm (versiones que se ejecutan con Node o Bun).
    static let scriptSuffix = "/@anthropic-ai/claude-code/cli.js"
    /// Binario nativo que el paquete de npm copia sobre su `bin/claude.exe` al instalarse.
    static let npmBinarySuffix = "/@anthropic-ai/claude-code/bin/claude.exe"

    /// Ejecutable de Claude Code: un binario llamado `claude`, una versión del instalador
    /// nativo (`…/claude/versions/<versión>`) o el binario del paquete de npm.
    static func isExecutable(path: String) -> Bool {
        (path as NSString).lastPathComponent == "claude"
            || path.contains("/claude/versions/")
            || path.hasSuffix(npmBinarySuffix)
    }

    /// `arguments` (con `argv[0]`) de un proceso de Node o Bun que ejecuta la CLI.
    /// Solo cuenta el script que se ejecuta, no cualquier argumento: `node build.js
    /// …/claude-code-examples` no es Claude Code. Al lanzarse con `claude`, el script
    /// llega como el enlace de `bin` (`/opt/homebrew/bin/claude`), así que se resuelve.
    static func isScript(arguments: [String], resolve: (String) -> String = resolvingSymlinks) -> Bool {
        var rest = arguments.dropFirst().drop { $0.hasPrefix("-") }
        if rest.first == "run" { rest = rest.dropFirst().drop { $0.hasPrefix("-") } }
        guard let script = rest.first, !script.isEmpty else { return false }
        return resolve(script).hasSuffix(scriptSuffix)
    }

    /// Instantánea del entorno que carga el shell de cada comando de la herramienta Bash.
    static let shellSnapshotMarker = "/shell-snapshots/snapshot-"
    static let shellNames: Set<String> = ["zsh", "bash", "sh", "fish"]

    /// `arguments` de un shell hijo de Claude Code que ejecuta un comando de la herramienta
    /// Bash (en primer plano o en segundo). Otros shells hijos, como los que vigilan git,
    /// siguen abiertos con la sesión en reposo y no cuentan.
    static func isToolShell(arguments: [String]) -> Bool {
        guard let shell = arguments.first,
              shellNames.contains((shell as NSString).lastPathComponent)
        else { return false }
        return arguments.dropFirst().contains { $0.contains(shellSnapshotMarker) }
    }

    /// Ruta real de `path` si es absoluta; si es relativa (al directorio del proceso), tal cual.
    static func resolvingSymlinks(_ path: String) -> String {
        guard path.hasPrefix("/"), let real = realpath(path, nil) else { return path }
        defer { free(real) }
        return String(cString: real)
    }
}

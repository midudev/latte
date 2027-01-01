import Darwin
import Foundation

/// Foto de la tabla de procesos.
nonisolated struct ProcessTable {
    let pids: [pid_t]
    private var names: [pid_t: String] = [:]
    private var parents: [pid_t: pid_t] = [:]

    static func snapshot() -> ProcessTable {
        var buffer = [pid_t](repeating: 0, count: 8192)
        let count = max(0, Int(proc_listallpids(&buffer, Int32(buffer.count * MemoryLayout<pid_t>.size))))
        var table = ProcessTable(pids: Array(buffer.prefix(count)).filter { $0 > 0 })
        for pid in table.pids {
            var info = proc_bsdshortinfo()
            let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size else { continue }
            table.parents[pid] = pid_t(info.pbsi_ppid)
            table.names[pid] = withUnsafeBytes(of: info.pbsi_comm) { raw in
                String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
            }
        }
        return table
    }

    private init(pids: [pid_t]) {
        self.pids = pids
    }

    // MARK: Claude Code

    /// Procesos de Claude Code, se instale como se instale:
    /// - Instalador nativo: `~/.local/share/claude/versions/<versión>` (el proceso se llama como la versión).
    /// - Homebrew, extensiones de IDE, app de escritorio: un ejecutable llamado `claude`.
    /// - npm: el binario nativo en `…/@anthropic-ai/claude-code/bin/claude.exe` o, en
    ///   versiones antiguas, `node …/@anthropic-ai/claude-code/cli.js`.
    func claudeCodePIDs() -> [pid_t] {
        pids.filter { pid in
            guard let name = names[pid] else { return false }
            if name == "node" || name == "bun" {
                guard let block = ProcessArguments.read(pid: pid) else { return false }
                return ClaudeCodeProcess.isScript(arguments: ProcessArguments.arguments(in: block))
            }
            let isVersion = name.contains(".") && name.allSatisfy { $0.isNumber || $0 == "." }
            guard isVersion || name.lowercased().hasPrefix("claude") else { return false }
            guard let path = Self.path(of: pid) else { return false }
            return ClaudeCodeProcess.isExecutable(path: path)
        }
    }

    /// Algún `caffeinate` cuelga (hasta 3 niveles) de uno de `owners`.
    func hasCaffeinate(under owners: Set<pid_t>) -> Bool {
        names.contains { pid, name in
            name == "caffeinate" && descends(pid, from: owners, levels: 3)
        }
    }

    /// `pid` cuelga de alguno de `owners`, como mucho `levels` niveles por debajo.
    private func descends(_ pid: pid_t, from owners: Set<pid_t>, levels: Int) -> Bool {
        var ancestor = parents[pid]
        for _ in 0..<levels {
            guard let current = ancestor, current > 1 else { return false }
            if owners.contains(current) { return true }
            ancestor = parents[current]
        }
        return false
    }

    /// Algún hijo directo de `owners` es un shell ejecutando un comando de Claude Code.
    func hasToolShell(under owners: Set<pid_t>) -> Bool {
        names.contains { pid, name in
            guard ClaudeCodeProcess.shellNames.contains(name),
                  let parent = parents[pid], owners.contains(parent),
                  let block = ProcessArguments.read(pid: pid)
            else { return false }
            return ClaudeCodeProcess.isToolShell(arguments: ProcessArguments.arguments(in: block))
        }
    }

    /// Carpetas de configuración de esos procesos, ya confirmados como Claude Code
    /// (`CLAUDE_CONFIG_DIR` o `~/.claude`).
    func configDirectories(of owners: [pid_t]) -> Set<String> {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var result: Set<String> = []
        for pid in owners {
            let custom = ProcessArguments.read(pid: pid)
                .flatMap { ProcessArguments.environmentValue("CLAUDE_CONFIG_DIR", in: $0) }
            if let custom, !custom.isEmpty {
                result.insert((custom as NSString).expandingTildeInPath)
            } else {
                result.insert((home as NSString).appendingPathComponent(".claude"))
            }
        }
        return result
    }

    // MARK: App de Claude

    /// La app y sus procesos auxiliares: los que cuelgan de ella y se ejecutan desde su paquete
    /// (no los servidores MCP ni las terminales que abra). Primero se mira el árbol, que ya está
    /// leído: pedir la ruta de cada proceso del Mac triplica lo que cuesta la muestra.
    func pids(of app: DesktopApp, excluding excluded: Set<pid_t>) -> [pid_t] {
        let owner: Set = [app.pid]
        return pids.filter { pid in
            if pid == app.pid { return true }
            guard !excluded.contains(pid), descends(pid, from: owner, levels: 8) else { return false }
            return Self.path(of: pid)?.hasPrefix(app.path) == true
        }
    }

    // MARK: Utilidades

    static func path(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(length)), as: UTF8.self)
    }

    /// Tiempo de CPU consumido (ns). `ri_*_time` viene en unidades de `mach_absolute_time`.
    static func cpuTime(of pid: pid_t) -> UInt64 {
        var usage = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        guard result == 0 else { return 0 }
        return (usage.ri_user_time &+ usage.ri_system_time) * timebase.numer / timebase.denom
    }

    private static let timebase: (numer: UInt64, denom: UInt64) = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return (UInt64(info.numer), UInt64(max(1, info.denom)))
    }()
}

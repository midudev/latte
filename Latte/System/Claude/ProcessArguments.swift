import Darwin

/// Lee los argumentos y una variable de entorno de un proceso del mismo usuario
/// (`KERN_PROCARGS2`). El bloque trae también el entorno completo, que puede contener
/// credenciales: solo se convierte en texto lo que se busca, nunca el resto.
///
/// Formato: `argc` (Int32), ruta del ejecutable, ceros de relleno, `argv[argc]`,
/// entorno y, tras un texto vacío, los parámetros de arranque de macOS.
nonisolated enum ProcessArguments {
    static func read(pid: pid_t) -> [UInt8]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        var block = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &block, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        block.removeSubrange(size...)
        return block
    }

    /// `argv`, con `argv[0]`. No llega a leer el entorno.
    static func arguments(in block: [UInt8]) -> [String] {
        guard let (argc, start) = header(of: block) else { return [] }
        var result: [String] = []
        var index = start
        while result.count < argc, index < block.count {
            let end = block[index...].firstIndex(of: 0) ?? block.count
            result.append(String(decoding: block[index..<end], as: UTF8.self))
            index = end + 1
        }
        return result
    }

    /// Valor de la variable `name`. Recorre el entorno como bytes y solo convierte ese valor.
    static func environmentValue(_ name: String, in block: [UInt8]) -> String? {
        guard let (argc, start) = header(of: block) else { return nil }
        var index = start
        for _ in 0..<argc {
            guard index < block.count, let end = block[index...].firstIndex(of: 0) else { return nil }
            index = end + 1
        }
        let prefix = Array("\(name)=".utf8)
        while index < block.count {
            let end = block[index...].firstIndex(of: 0) ?? block.count
            // Un texto vacío cierra el entorno; lo que sigue son parámetros de macOS.
            guard end > index else { return nil }
            let entry = block[index..<end]
            if entry.starts(with: prefix) {
                return String(decoding: entry.dropFirst(prefix.count), as: UTF8.self)
            }
            index = end + 1
        }
        return nil
    }

    /// `argc` y dónde empieza `argv[0]` (tras la ruta del ejecutable y su relleno).
    private static func header(of block: [UInt8]) -> (argc: Int, start: Int)? {
        let size = MemoryLayout<Int32>.size
        guard block.count > size else { return nil }
        let argc = Int(block.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        guard argc >= 0, var index = block[size...].firstIndex(of: 0) else { return nil }
        while index < block.count, block[index] == 0 { index += 1 }
        return (argc, index)
    }
}

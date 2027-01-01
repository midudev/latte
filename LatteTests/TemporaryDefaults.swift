import Foundation

extension UserDefaults {
    /// Ajustes vacíos para un test. Con una ruta como nombre se guardan en la carpeta
    /// temporal, sin dejar un `.plist` por test en `~/Library/Preferences`.
    static func temporary() -> UserDefaults {
        let file = FileManager.default.temporaryDirectory.appending(path: "LatteTests-\(UUID().uuidString)")
        return UserDefaults(suiteName: file.path)!
    }
}

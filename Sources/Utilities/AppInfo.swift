import Foundation

/// Version de l'app, affichée dans les réglages et inscrite dans les sauvegardes.
///
/// Elle vient d'Info.plist, renseigné à la compilation depuis
/// `MARKETING_VERSION` et `CURRENT_PROJECT_VERSION` (project.yml) : aucun
/// numéro écrit en dur à tenir à jour à chaque version.
enum AppInfo {
    /// Par exemple « 1.8.1 (10) ».
    static var versionDescription: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

import Foundation
import SwiftData

/// Échecs propres à la sauvegarde automatique.
enum AutoBackupError: LocalizedError {
    case storeUnavailable
    case externalFolderUnavailable

    var errorDescription: String? {
        switch self {
        case .storeUnavailable:
            "Vos données n'ont pas pu être ouvertes. Pour ne rien écraser, aucune sauvegarde n'est écrite ni restaurée pendant cette session : fermez complètement l'app puis rouvrez-la."
        case .externalFolderUnavailable:
            "Le dossier choisi pour la copie hors de l'app n'est plus accessible. Choisissez-le à nouveau."
        }
    }
}

/// Sauvegarde JSON automatique, une fois par semaine.
///
/// Deux destinations :
/// - le dossier « HabitFlow > Sauvegardes » de l'app Fichiers, toujours ;
/// - un dossier choisi par l'utilisateur (par exemple « Sur mon iPhone »),
///   qui survit à une suppression de l'app ou à une signature expirée.
@MainActor
enum AutoBackupService {
    private static let enabledKey = "habitflow.autoBackup.enabled"
    private static let lastKey = "habitflow.autoBackup.last"
    private static let bookmarkKey = "habitflow.autoBackup.folderBookmark"
    private static let failureKey = "habitflow.autoBackup.lastFailure"
    private static let localFolderName = "Sauvegardes"

    private static var defaults: UserDefaults { .standard }

    static var isEnabled: Bool {
        get { defaults.bool(forKey: enabledKey) }
        set { defaults.set(newValue, forKey: enabledKey) }
    }

    static var lastBackup: Date? {
        defaults.object(forKey: lastKey) as? Date
    }

    /// Motif du dernier échec, total ou partiel (copie hors de l'app),
    /// affiché dans les réglages. Effacé par une sauvegarde complète.
    static var lastFailure: String? {
        defaults.string(forKey: failureKey)
    }

    /// Nom du dossier externe choisi, s'il est encore accessible.
    static var externalFolderName: String? {
        resolveExternalFolder()?.lastPathComponent
    }

    // MARK: - Dossier externe

    static func setExternalFolder(_ url: URL) throws {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(bookmark, forKey: bookmarkKey)
    }

    static func clearExternalFolder() {
        defaults.removeObject(forKey: bookmarkKey)
        defaults.removeObject(forKey: failureKey)
    }

    private static func resolveExternalFolder() -> URL? {
        guard let data = defaults.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return nil
        }
        if stale, let refreshed = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(refreshed, forKey: bookmarkKey)
        }
        return url
    }

    // MARK: - Sauvegarde

    /// Lance la sauvegarde si elle est activée et qu'une semaine est passée.
    static func runIfDue(context: ModelContext, preferences: PreferencesStore, now: Date = .now) {
        guard isEnabled,
            !AppEnvironment.shared.isUsingFallbackStore,
            AutoBackupPolicy.isDue(lastBackup: lastBackup, now: now)
        else { return }
        do {
            try backupNow(context: context, preferences: preferences, now: now)
        } catch {
            // Motif mémorisé par `backupNow` et affiché dans les réglages ;
            // la sauvegarde est retentée au prochain retour dans l'app.
        }
    }

    /// Écrit la sauvegarde dans toutes les destinations disponibles.
    ///
    /// - Returns: le nombre de destinations écrites.
    @discardableResult
    static func backupNow(context: ModelContext, preferences: PreferencesStore, now: Date = .now) throws -> Int {
        // Une sauvegarde du stockage de secours (vide) remplacerait une
        // sauvegarde réelle lors du nettoyage des anciennes copies.
        guard !AppEnvironment.shared.isUsingFallbackStore else {
            throw AutoBackupError.storeUnavailable
        }
        let backup = try BackupService.makeBackup(context: context, preferences: preferences)
        let data = try BackupService.encode(backup)
        let filename = AutoBackupPolicy.filename(for: now)
        var written = 0
        var lastError: Error?

        do {
            let folder = try localFolder()
            try write(data, named: filename, in: folder)
            written += 1
        } catch {
            lastError = error
        }

        if let external = resolveExternalFolder() {
            let accessed = external.startAccessingSecurityScopedResource()
            defer { if accessed { external.stopAccessingSecurityScopedResource() } }
            do {
                try write(data, named: filename, in: external)
                written += 1
            } catch {
                lastError = error
            }
        } else if defaults.data(forKey: bookmarkKey) != nil {
            // Dossier choisi puis déplacé, supprimé ou hors de portée.
            lastError = AutoBackupError.externalFolderUnavailable
        }

        // Un échec partiel compte aussi : la copie hors de l'app est celle
        // qui survit à une suppression de l'app.
        if let lastError {
            defaults.set(lastError.localizedDescription, forKey: failureKey)
        } else {
            defaults.removeObject(forKey: failureKey)
        }
        if written > 0 {
            defaults.set(now, forKey: lastKey)
        } else if let lastError {
            throw lastError
        }
        return written
    }

    private static func localFolder() throws -> URL {
        let documents = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let folder = documents.appendingPathComponent(localFolderName, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func write(_ data: Data, named filename: String, in folder: URL) throws {
        try data.write(to: folder.appendingPathComponent(filename), options: .atomic)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in AutoBackupPolicy.filesToPrune(names) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }
}

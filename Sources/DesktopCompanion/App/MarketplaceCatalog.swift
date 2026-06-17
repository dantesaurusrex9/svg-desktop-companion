import Foundation

// MARK: - Model

struct MarketplaceCatalogEntry: Decodable, Equatable {
    let id: String
    let displayName: String
    let tagline: String
    /// Path to companion.json, relative to the catalog file.
    let manifest: String
    /// Path to companion.svg, relative to the catalog file.
    let svg: String
}

struct MarketplaceCatalog: Decodable {
    let schemaVersion: Int
    let companions: [MarketplaceCatalogEntry]
}

// MARK: - Loader

enum MarketplaceCatalogLoader {
    /// The canonical remote catalog URL — same source the web marketplace uses.
    /// Points to the raw GitHub `web/public/companions/catalog.json`.
    static let defaultRemoteCatalogURL = URL(string: "https://raw.githubusercontent.com/dantesaurusrex9/svg-desktop-companion/main/web/public/companions/catalog.json")!

    /// Load the catalog.  On failure returns `.failure`; caller decides how to present it.
    ///
    /// Sources:
    ///   (a) If `desktopCompanion.marketplace.catalogURL` is set and valid, use that remote URL.
    ///   (b) Otherwise try the default remote GitHub catalog (same source as web marketplace).
    ///   (c) On any network error, fall back to the bundled Resources/Marketplace/catalog.json.
    static func load(
        userDefaults: UserDefaults = .standard,
        completion: @escaping @MainActor (Result<(catalog: MarketplaceCatalog, baseURL: URL), Error>) -> Void
    ) {
        let overrideURLString = userDefaults.string(forKey: AppUserDefaultsKeys.marketplaceCatalogURL) ?? ""
        if !overrideURLString.isEmpty, let remoteURL = URL(string: overrideURLString), remoteURL.scheme?.hasPrefix("http") == true {
            fetchRemote(url: remoteURL, completion: completion)
        } else {
            // Try the canonical remote catalog first so the Mac app stays 1:1 with
            // the web marketplace.  On failure (offline, not yet deployed) fall back
            // to the bundled catalog which the other agent populates at build time.
            fetchRemote(url: defaultRemoteCatalogURL, completion: completion)
        }
    }

    // MARK: - Private helpers

    private static func fetchRemote(
        url: URL,
        completion: @escaping @MainActor (Result<(catalog: MarketplaceCatalog, baseURL: URL), Error>) -> Void
    ) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "GET"

        let task = URLSession.shared.dataTask(with: request) { data, _, error in
            if let error {
                AppLogger.marketplace.warning("Remote catalog fetch failed: \(error.localizedDescription, privacy: .public) — falling back to bundled")
                let fallback = loadBundled()
                Task { @MainActor in completion(fallback) }
                return
            }

            guard let data else {
                AppLogger.marketplace.warning("Remote catalog returned empty data — falling back to bundled")
                let fallback = loadBundled()
                Task { @MainActor in completion(fallback) }
                return
            }

            do {
                let catalog = try JSONDecoder().decode(MarketplaceCatalog.self, from: data)
                let baseURL = url.deletingLastPathComponent()
                AppLogger.marketplace.info("Loaded remote catalog: \(catalog.companions.count, privacy: .public) entries from \(url.host ?? "?", privacy: .public)")
                Task { @MainActor in completion(.success((catalog: catalog, baseURL: baseURL))) }
            } catch {
                AppLogger.marketplace.warning("Remote catalog decode failed: \(error.localizedDescription, privacy: .public) — falling back to bundled")
                let fallback = loadBundled()
                Task { @MainActor in completion(fallback) }
            }
        }
        task.resume()
    }

    static func loadBundled() -> Result<(catalog: MarketplaceCatalog, baseURL: URL), Error> {
        guard let catalogURL = Bundle.module.url(forResource: "catalog", withExtension: "json", subdirectory: "Marketplace") else {
            return .failure(MarketplaceCatalogError.notFound)
        }

        do {
            let data = try Data(contentsOf: catalogURL)
            let catalog = try JSONDecoder().decode(MarketplaceCatalog.self, from: data)
            let baseURL = catalogURL.deletingLastPathComponent()
            AppLogger.marketplace.info("Loaded bundled catalog: \(catalog.companions.count, privacy: .public) entries")
            return .success((catalog: catalog, baseURL: baseURL))
        } catch {
            return .failure(error)
        }
    }
}

enum MarketplaceCatalogError: Error {
    case notFound
}

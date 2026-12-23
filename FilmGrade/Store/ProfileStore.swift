import Foundation
import Combine

/// Holds the 17 built-in film looks plus the user's own "剧照仿色" looks.
final class ProfileStore: ObservableObject {
    @Published var builtInFilms: [FilmProfile] = []
    @Published var userFilms: [FilmProfile] = []

    private let userDir: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FilmGrade/profiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        userDir = base
        builtInFilms = EmbeddedProfiles.all
        reloadUserFilms()
    }

    var allFilms: [FilmProfile] {
        builtInFilms + userFilms
    }

    func reloadUserFilms() {
        var list: [FilmProfile] = []
        let urls = (try? FileManager.default.contentsOfDirectory(at: userDir,
                                                                 includingPropertiesForKeys: nil)) ?? []
        for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
        where url.pathExtension.lowercased() == "json" {
            if let data = try? Data(contentsOf: url),
               let profile = try? JSONDecoder().decode(FilmProfile.self, from: data) {
                list.append(profile)
            }
        }
        userFilms = list
    }

    func addUserFilm(_ profile: FilmProfile) throws {
        let key = "custom-" + UUID().uuidString.prefix(8).lowercased()
        let url = userDir.appendingPathComponent("\(key).json")
        let data = try JSONEncoder().encode(profile)
        try data.write(to: url, options: .atomic)
        reloadUserFilms()
    }

    func deleteUserFilm(_ profile: FilmProfile) {
        let urls = (try? FileManager.default.contentsOfDirectory(at: userDir,
                                                                 includingPropertiesForKeys: nil)) ?? []
        for url in urls where url.pathExtension.lowercased() == "json" {
            if let data = try? Data(contentsOf: url),
               let p = try? JSONDecoder().decode(FilmProfile.self, from: data),
               p.name == profile.name {
                try? FileManager.default.removeItem(at: url)
            }
        }
        reloadUserFilms()
    }
}
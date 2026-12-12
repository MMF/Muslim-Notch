import Foundation
import Observation

struct Surah: Identifiable, Decodable {
    let number: Int
    let name: String
    let transliteration: String
    let type: String
    let ayahs: [String]
    var id: Int { number }
}

private struct QuranFile: Decodable {
    let source: String
    let license: [String]
    let surahs: [Surah]
}

/// Bundled Tanzil Uthmani text plus the reader's position (remembered across reminders).
@Observable
final class QuranStore {
    private(set) var surahs: [Surah] = []
    private(set) var loadError: String?
    private(set) var licenseNotice: [String] = []

    /// 1-based surah and ayah numbers.
    private(set) var surahNumber: Int
    private(set) var ayahNumber: Int

    private let d = UserDefaults.standard

    /// The basmala as it prefixes ayah 1 of every surah except 1 and 9 in the Tanzil text.
    static let basmala = "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ"

    init() {
        surahNumber = max(1, d.integer(forKey: K.surah))
        ayahNumber = max(1, d.integer(forKey: K.ayah))
    }

    var isLoaded: Bool { !surahs.isEmpty }

    /// Parses the ~1.4 MB JSON off the main thread. Safe to call repeatedly.
    func loadIfNeeded() {
        guard surahs.isEmpty, loadError == nil else { return }
        Task.detached(priority: .utility) {
            let result: Result<QuranFile, Error>
            do {
                guard let url = Bundle.main.url(forResource: "quran-uthmani", withExtension: "json") else {
                    throw CocoaError(.fileNoSuchFile)
                }
                result = .success(try JSONDecoder().decode(QuranFile.self, from: Data(contentsOf: url)))
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                switch result {
                case .success(let file):
                    self.surahs = file.surahs
                    self.licenseNotice = file.license
                    self.clampPosition()
                case .failure(let error):
                    self.loadError = "Quran text could not be loaded (\(error.localizedDescription)). Run the app from the built .app bundle."
                }
            }
        }
    }

    var currentSurah: Surah? { surahs.indices.contains(surahNumber - 1) ? surahs[surahNumber - 1] : nil }

    /// Ayah text for display. For ayah 1 the basmala prefix is split off so it can be
    /// shown as a separate header line (the text itself is not altered).
    var currentAyah: (basmala: Bool, text: String)? {
        guard let surah = currentSurah, surah.ayahs.indices.contains(ayahNumber - 1) else { return nil }
        let text = surah.ayahs[ayahNumber - 1]
        if ayahNumber == 1, surah.number != 1, surah.number != 9, text.hasPrefix(Self.basmala) {
            let rest = text.dropFirst(Self.basmala.count).trimmingCharacters(in: .whitespaces)
            return (true, rest)
        }
        return (false, text)
    }

    func next() {
        guard let surah = currentSurah else { return }
        if ayahNumber < surah.ayahs.count {
            go(surah: surahNumber, ayah: ayahNumber + 1)
        } else {
            go(surah: surahNumber % surahs.count + 1, ayah: 1)
        }
    }

    func previous() {
        if ayahNumber > 1 {
            go(surah: surahNumber, ayah: ayahNumber - 1)
        } else {
            let prev = surahNumber == 1 ? surahs.count : surahNumber - 1
            go(surah: prev, ayah: surahs.indices.contains(prev - 1) ? surahs[prev - 1].ayahs.count : 1)
        }
    }

    func go(surah: Int, ayah: Int) {
        surahNumber = surah
        ayahNumber = ayah
        clampPosition()
        d.set(surahNumber, forKey: K.surah)
        d.set(ayahNumber, forKey: K.ayah)
    }

    private func clampPosition() {
        guard !surahs.isEmpty else { return }
        surahNumber = min(max(1, surahNumber), surahs.count)
        ayahNumber = min(max(1, ayahNumber), surahs[surahNumber - 1].ayahs.count)
    }

    private enum K {
        static let surah = "quran.surah"
        static let ayah = "quran.ayah"
    }
}

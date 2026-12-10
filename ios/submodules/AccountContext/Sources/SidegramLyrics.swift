import Foundation
import QuartzCore
import UniversalMediaPlayer

public struct SidegramLyrics: Decodable {
    public struct Line: Decodable {
        public let time: Double
        public let text: String
    }

    public struct Track: Hashable {
        public let title: String
        public let artist: String
        public let duration: Int

        public init?(title: String?, artist: String?, duration: Int) {
            guard let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
                  let artist = artist?.trimmingCharacters(in: .whitespacesAndNewlines), !artist.isEmpty else { return nil }
            self.title = title
            self.artist = artist
            self.duration = duration
        }
    }

    public enum Failure: Error {
        case notFound, unavailable
    }

    public let text: String
    public let lines: [Line]?

    private static let endpoint = URL(string: "https://api.67671488.xyz/v1/lyrics")!
    private static var pending: [Track: [(Result<Self, Failure>) -> Void]] = [:]
    private static var cache: [Track: (result: Result<Self, Failure>, expires: Double)] = [:]

    // Both lyric surfaces call this on the main queue.
    public static func fetch(_ track: Track, completion: @escaping (Result<Self, Failure>) -> Void) {
        let now = CACurrentMediaTime()
        if let cached = self.cache[track], cached.expires > now {
            completion(cached.result)
            return
        }
        if self.pending[track] != nil {
            self.pending[track]?.append(completion)
            return
        }
        let body: [String: Any] = ["title": track.title, "artist": track.artist, "duration": track.duration]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else {
            completion(.failure(.unavailable))
            return
        }
        self.pending[track] = [completion]
        var request = URLRequest(url: self.endpoint, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode
            let result: Result<Self, Failure>
            let lifetime: Double
            if status == 200, let data, let lyrics = try? JSONDecoder().decode(Self.self, from: data) {
                result = .success(lyrics)
                lifetime = 900
            } else if status == 404 {
                result = .failure(.notFound)
                lifetime = 300
            } else {
                result = .failure(.unavailable)
                lifetime = 30
            }
            DispatchQueue.main.async {
                let now = CACurrentMediaTime()
                self.cache = self.cache.filter { $0.value.expires > now }
                if self.cache.count >= 32, let oldest = self.cache.min(by: { $0.value.expires < $1.value.expires }) {
                    self.cache.removeValue(forKey: oldest.key)
                }
                self.cache[track] = (result, now + lifetime)
                for callback in self.pending.removeValue(forKey: track) ?? [] {
                    callback(result)
                }
            }
        }.resume()
    }

    public static func duration(for status: MediaPlayerStatus?) -> Int {
        guard let duration = status?.duration, duration.isFinite, duration > 0, duration <= 3600 else { return 0 }
        return Int(duration.rounded())
    }

    public static func position(for status: MediaPlayerStatus) -> Double {
        var elapsed = 0.0
        if case .playing = status.status, status.generationTimestamp > 0 {
            elapsed = max(0, CACurrentMediaTime() - status.generationTimestamp) * status.baseRate
        }
        return max(0, min(status.duration, status.timestamp + elapsed))
    }

    public static func lineIndex(in lines: [Line], at position: Double) -> Int? {
        var lower = 0
        var upper = lines.count
        while lower < upper {
            let mid = (lower + upper) / 2
            if lines[mid].time <= position {
                lower = mid + 1
            } else {
                upper = mid
            }
        }
        return lower > 0 ? lower - 1 : nil
    }
}

public enum SidegramLyricsAnimation: Int {
    case blurAndFade = 2
    case crossfade = 3
    case scale = 4
    case flip = 5
    case words = 6
    case spring = 7

    public var title: String {
        switch self {
        case .blurAndFade: return "Размытие и проявление"
        case .crossfade: return "Плавная смена"
        case .scale: return "Увеличение"
        case .flip: return "3D-поворот"
        case .words: return "Появление по словам"
        case .spring: return "Пружина"
        }
    }

    public enum Surface: String {
        case player, miniPlayer

        public var options: [SidegramLyricsAnimation] {
            switch self {
            case .player: return [.blurAndFade, .scale, .spring]
            case .miniPlayer: return [.crossfade, .flip, .words]
            }
        }

        public var animation: SidegramLyricsAnimation {
            get {
                let value = UserDefaults.standard.integer(forKey: "Sidegram.LyricsAnimation.\(self.rawValue)")
                return self.options.first(where: { $0.rawValue == value }) ?? self.options[0]
            }
            nonmutating set {
                guard self.options.contains(newValue) else { return }
                UserDefaults.standard.set(newValue.rawValue, forKey: "Sidegram.LyricsAnimation.\(self.rawValue)")
            }
        }
    }
}

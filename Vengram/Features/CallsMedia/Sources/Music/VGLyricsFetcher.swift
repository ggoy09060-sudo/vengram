import Foundation
import SwiftSignalKit

struct VGLyricsWord: Equatable {
    let time: Double
    let endTime: Double
    let text: String
}

struct VGLyricsLine: Equatable {
    let time: Double
    let endTime: Double
    let text: String
    let words: [VGLyricsWord]
}

enum VGLyricsResult: Equatable {
    case synced([VGLyricsLine])
    case plain(String)
    case empty
}

/// Song lyrics (after FullGram): LRCLIB (lrclib.net, synced when it has them), then lyrics.ovh for plain
/// text. Only the title, the performer and the duration leave the device, and only when the user opens
/// the lyrics. The 32 last answers are kept in memory.
enum VGLyricsFetcher {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 6.0
        configuration.timeoutIntervalForResource = 10.0
        return URLSession(configuration: configuration)
    }()

    private static let extensionRegex = try? NSRegularExpression(pattern: #"\.(mp3|flac|m4a|wav|ogg|aac|opus)$"#, options: .caseInsensitive)
    private static let tagRegex = try? NSRegularExpression(pattern: #"\s*[\(\[](?:official\s*(?:music\s*)?(?:video|audio|lyric\s*video)|lyrics?|hd|hq|4k|320\s*kbps|prod\.[^\)\]]*)[\)\]]"#, options: .caseInsensitive)

    private static let cacheLock = NSLock()
    private static var cache: [String: VGLyricsResult] = [:]
    private static var cacheOrder: [String] = []

    /// «Artist - Title.mp3» with no performer tag → («Title», «Artist»); release tags dropped.
    static func normalize(title rawTitle: String, artist rawArtist: String?) -> (title: String, artist: String?) {
        var title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        var artist = rawArtist?.trimmingCharacters(in: .whitespacesAndNewlines)
        for regex in [VGLyricsFetcher.extensionRegex, VGLyricsFetcher.tagRegex].compactMap({ $0 }) {
            title = regex.stringByReplacingMatches(in: title, range: NSRange(location: 0, length: (title as NSString).length), withTemplate: "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let value = artist?.lowercased(), value.isEmpty || value == "unknown" || value == "unknown artist" || value == "<unknown>" {
            artist = nil
        }
        if artist == nil {
            for separator in [" — ", " – ", " - "] {
                if let range = title.range(of: separator) {
                    let left = String(title[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let right = String(title[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !left.isEmpty && !right.isEmpty {
                        artist = left
                        title = right
                        break
                    }
                }
            }
        }
        return (title, artist)
    }

    static func fetch(title rawTitle: String, artist rawArtist: String?, duration: Double) -> Signal<VGLyricsResult, NoError> {
        let (title, artist) = VGLyricsFetcher.normalize(title: rawTitle, artist: rawArtist)
        guard !title.isEmpty else {
            return .single(.empty)
        }
        let key = "\(artist?.lowercased() ?? "")|\(title.lowercased())"
        VGLyricsFetcher.cacheLock.lock()
        let cached = VGLyricsFetcher.cache[key]
        VGLyricsFetcher.cacheLock.unlock()
        if let cached {
            return .single(cached)
        }
        return VGLyricsFetcher.lrclib(title: title, artist: artist, duration: duration)
        |> mapToSignal { result -> Signal<VGLyricsResult, NoError> in
            if let result {
                return .single(result)
            }
            return VGLyricsFetcher.lyricsOvh(title: title, artist: artist)
            |> map { $0 ?? .empty }
        }
        |> beforeNext { result in
            guard result != .empty else {
                return
            }
            VGLyricsFetcher.cacheLock.lock()
            if VGLyricsFetcher.cache[key] == nil {
                VGLyricsFetcher.cacheOrder.append(key)
                if VGLyricsFetcher.cacheOrder.count > 32 {
                    VGLyricsFetcher.cache.removeValue(forKey: VGLyricsFetcher.cacheOrder.removeFirst())
                }
            }
            VGLyricsFetcher.cache[key] = result
            VGLyricsFetcher.cacheLock.unlock()
        }
    }

    private static func request(_ url: URL) -> Signal<Any?, NoError> {
        return Signal { subscriber in
            var request = URLRequest(url: url)
            request.setValue("Vengram (https://github.com/ggoy09060-sudo/vengram)", forHTTPHeaderField: "User-Agent")
            let task = VGLyricsFetcher.session.dataTask(with: request) { data, response, _ in
                if let http = response as? HTTPURLResponse, http.statusCode == 200, let data {
                    subscriber.putNext(try? JSONSerialization.jsonObject(with: data))
                } else {
                    subscriber.putNext(nil)
                }
                subscriber.putCompletion()
            }
            task.resume()
            return ActionDisposable {
                task.cancel()
            }
        }
    }

    private static func entry(_ json: [String: Any], duration: Double) -> VGLyricsResult? {
        if let synced = json["syncedLyrics"] as? String, !synced.isEmpty {
            let lines = VGLyricsFetcher.parseLRC(synced, duration: duration)
            if !lines.isEmpty {
                return .synced(lines)
            }
        }
        if let plain = json["plainLyrics"] as? String, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .plain(plain)
        }
        return nil
    }

    private static func lrclib(title: String, artist: String?, duration: Double) -> Signal<VGLyricsResult?, NoError> {
        var exact = URLComponents(string: "https://lrclib.net/api/get")!
        var items = [URLQueryItem(name: "track_name", value: title)]
        if let artist {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        }
        if duration > 1.0 {
            items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded()))))
        }
        exact.queryItems = items
        var search = URLComponents(string: "https://lrclib.net/api/search")!
        search.queryItems = [URLQueryItem(name: "q", value: [artist ?? "", title].filter { !$0.isEmpty }.joined(separator: " "))]
        guard let exactURL = exact.url, let searchURL = search.url else {
            return .single(nil)
        }
        return VGLyricsFetcher.request(exactURL)
        |> mapToSignal { json -> Signal<VGLyricsResult?, NoError> in
            if let json = json as? [String: Any], let result = VGLyricsFetcher.entry(json, duration: duration) {
                return .single(result)
            }
            return VGLyricsFetcher.request(searchURL)
            |> map { json -> VGLyricsResult? in
                guard let array = json as? [[String: Any]], let first = array.first else {
                    return nil
                }
                return VGLyricsFetcher.entry(first, duration: duration)
            }
        }
    }

    private static func lyricsOvh(title: String, artist: String?) -> Signal<VGLyricsResult?, NoError> {
        guard let artist, let encodedArtist = artist.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed), let encodedTitle = title.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed), let url = URL(string: "https://api.lyrics.ovh/v1/\(encodedArtist)/\(encodedTitle)") else {
            return .single(nil)
        }
        return VGLyricsFetcher.request(url)
        |> map { json -> VGLyricsResult? in
            guard let json = json as? [String: Any], let lyrics = (json["lyrics"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !lyrics.isEmpty else {
                return nil
            }
            return .plain(lyrics)
        }
    }

    static func parseLRC(_ raw: String, duration: Double) -> [VGLyricsLine] {
        var entries: [(Double, String)] = []
        let pattern = #"\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        for line in raw.components(separatedBy: .newlines) {
            let nsLine = line as NSString
            let matches = regex.matches(in: line, range: NSRange(location: 0, length: nsLine.length))
            guard !matches.isEmpty else { continue }
            let lastEnd = matches.last!.range.location + matches.last!.range.length
            let text = nsLine.substring(from: lastEnd).trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }

            for match in matches {
                let minStr = nsLine.substring(with: match.range(at: 1))
                let secStr = nsLine.substring(with: match.range(at: 2))
                let msRange = match.range(at: 3)
                let frac: Double
                if msRange.location != NSNotFound {
                    let s = nsLine.substring(with: msRange)
                    let val = Double(s) ?? 0.0
                    frac = s.count == 3 ? val / 1000.0 : (s.count == 2 ? val / 100.0 : val / 10.0)
                } else {
                    frac = 0.0
                }
                let timestamp = (Double(minStr) ?? 0.0) * 60.0 + (Double(secStr) ?? 0.0) + frac
                entries.append((timestamp, text))
            }
        }

        entries.sort { $0.0 < $1.0 }
        var lines: [VGLyricsLine] = []
        for idx in entries.indices {
            let start = entries[idx].0
            let end = idx + 1 < entries.count ? max(start + 0.3, entries[idx + 1].0) : max(start + 3.0, duration)
            let wordsText = entries[idx].1.split(separator: " ").map(String.init)
            let span = max(0.3, end - start)
            let wordDur = span / Double(max(1, wordsText.count))
            let words = wordsText.enumerated().map { i, w in
                VGLyricsWord(
                    time: start + Double(i) * wordDur,
                    endTime: start + Double(i + 1) * wordDur,
                    text: w
                )
            }
            lines.append(VGLyricsLine(time: start, endTime: end, text: entries[idx].1, words: words))
        }
        return lines
    }
}

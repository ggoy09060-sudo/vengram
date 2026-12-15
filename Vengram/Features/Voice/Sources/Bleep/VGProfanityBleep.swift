import Foundation
import SwiftSignalKit
import VGCore
import VGSettingsUI
import VGFeaturesShared
import VGVoiceTranscription

/// «Запикивать мат» (after FullGram): a finished voice message is recognized (the same recognizer as
/// the transcription: on the device when the language has a local model, Apple's server otherwise),
/// and every swear word is covered with a beep or with silence before the message is sent or
/// previewed. Without recognition permission, or when nothing is found in 12 s, the recording goes
/// out as it was.
enum VGProfanityBleep {
    enum Sound: String, CaseIterable {
        case beep
        case silence
    }

    static let enabled = VGSetting<Bool>("voice.bleep.enabled", default: false)
    static let sound = VGSetting<String>("voice.bleep.sound", default: Sound.beep.rawValue)

    static func register() {
        let _ = VGProfanityBleep.enabled
        let _ = VGProfanityBleep.sound
        VGVoiceRecordingHooks.finishedRecording.register({ data in
            guard VGProfanityBleep.enabled.value else {
                return nil
            }
            return VGProfanityBleep.process(data)
        })
        VGMenuRegistry.register(VGMenuRow(id: "voice.bleep.enabled", section: VGVoiceMenu.morphSection, order: 900, title: { VGStrings.Voice.Bleep.enabled }, subtitle: { VGStrings.Voice.Bleep.enabledInfo }, kind: .toggle(.global(VGProfanityBleep.enabled)), searchKeywords: { [VGStrings.Voice.Bleep.keywords] }))
        let options = Sound.allCases.map { sound in
            return VGMenuChoiceOption(value: sound.rawValue, title: { sound == .beep ? VGStrings.Voice.Bleep.soundBeep : VGStrings.Voice.Bleep.soundSilence })
        }
        VGMenuRegistry.register(VGMenuRow(id: "voice.bleep.sound", section: VGVoiceMenu.morphSection, order: 910, title: { VGStrings.Voice.Bleep.sound }, kind: .choice(.global(VGProfanityBleep.sound), options: options), isVisible: { _ in VGProfanityBleep.enabled.value }))
    }

    private static func process(_ data: Data) -> Signal<Data?, NoError> {
        let interfaceLanguage = Locale.preferredLanguages.first ?? "en"
        let sound = Sound(rawValue: VGProfanityBleep.sound.value) ?? .beep
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vg-bleep-\(UInt64.random(in: 1 ... UInt64.max)).ogg")
        guard (try? data.write(to: url)) != nil else {
            return .single(nil)
        }
        return VGVoiceTranscription.recognize(path: url.path, interfaceLanguage: interfaceLanguage)
        |> map { transcript -> Data? in
            let ranges = VGProfanityBleep.ranges(in: transcript)
            if ranges.isEmpty {
                return nil
            }
            guard var samples = VGOpusCodec.decode(data) else {
                return nil
            }
            VGProfanityBleep.apply(ranges, sound: sound, to: &samples)
            return VGOpusCodec.encode(samples)?.data
        }
        |> `catch` { _ -> Signal<Data?, NoError> in
            return .single(nil)
        }
        |> timeout(12.0, queue: Queue.concurrentDefaultQueue(), alternate: .single(nil))
        |> afterDisposed {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: Words → time ranges

    static func ranges(in transcript: VGSpeechTranscript) -> [ClosedRange<Double>] {
        let text = transcript.text as NSString
        let words = transcript.words
        var ranges: [ClosedRange<Double>] = []
        for (index, word) in words.enumerated() {
            guard word.location >= 0, word.length > 0, word.location + word.length <= text.length else {
                continue
            }
            let token = text.substring(with: NSRange(location: word.location, length: word.length))
            var matched = VGProfanityBleep.isProfanity(token)
            // Split forms: «на» + «хуй».
            if !matched, index + 1 < words.count {
                let next = words[index + 1]
                if next.location + next.length <= text.length {
                    let nextToken = text.substring(with: NSRange(location: next.location, length: next.length))
                    let joined = VGProfanityBleep.normalize(token) + VGProfanityBleep.normalize(nextToken)
                    matched = joined.count >= 4 && VGProfanityBleep.isProfanity(joined) && !VGProfanityBleep.isProfanity(nextToken)
                }
            }
            guard matched, word.duration > 0.02 else {
                continue
            }
            var start = word.start
            var duration = word.duration
            if index > 0 {
                let previous = words[index - 1]
                if previous.location + previous.length <= text.length {
                    let previousToken = VGProfanityBleep.normalize(text.substring(with: NSRange(location: previous.location, length: previous.length)))
                    if VGProfanityBleep.splitPrefixes.contains(previousToken), start - previous.start <= 0.32 {
                        duration += start - previous.start
                        start = previous.start
                    }
                }
            }
            let lower = max(0.0, start - 0.05)
            ranges.append(lower ... lower + max(0.24, duration + 0.10))
        }
        return VGProfanityBleep.merge(ranges)
    }

    private static func merge(_ ranges: [ClosedRange<Double>]) -> [ClosedRange<Double>] {
        var merged: [ClosedRange<Double>] = []
        for range in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = merged.last, range.lowerBound <= last.upperBound + 0.09 {
                merged[merged.count - 1] = last.lowerBound ... max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    // MARK: Sound

    /// A 1 kHz tone (or silence) over each range, with 8 ms fades so the edges do not click.
    static func apply(_ ranges: [ClosedRange<Double>], sound: Sound, to samples: inout [Int16]) {
        let rate = VGOpusCodec.sampleRate
        let fade = Int(rate * 0.008)
        for range in ranges {
            let start = max(0, Int(range.lowerBound * rate))
            let end = min(samples.count, Int(range.upperBound * rate))
            guard start < end else {
                continue
            }
            for i in start ..< end {
                let edge = min(i - start, end - 1 - i)
                let ramp = edge < fade ? Double(edge) / Double(fade) : 1.0
                let original = Double(samples[i]) * (1.0 - ramp)
                let replacement: Double
                switch sound {
                case .beep:
                    replacement = sin(2.0 * Double.pi * 1000.0 * Double(i - start) / rate) * 9000.0 * ramp
                case .silence:
                    replacement = 0.0
                }
                samples[i] = Int16(clamping: Int(original + replacement))
            }
        }
    }

    // MARK: Words (FullGram's lists)

    static func isProfanity(_ rawWord: String) -> Bool {
        let trimmed = rawWord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }
        // The recognizer itself masks some words: «б***ь», «f**k».
        if trimmed.contains("*") && (trimmed.rangeOfCharacter(from: .letters) != nil || trimmed.contains("**")) {
            return true
        }
        let word = VGProfanityBleep.normalize(trimmed)
        guard word.count >= 2, !VGProfanityBleep.safeWords.contains(word) else {
            return false
        }
        if VGProfanityBleep.russianExact.contains(word) || VGProfanityBleep.englishExact.contains(word) {
            return true
        }
        guard word.count >= 3 else {
            return false
        }
        if VGProfanityBleep.russianRoots.contains(where: { word.contains($0) }) || VGProfanityBleep.englishRoots.contains(where: { word.contains($0) }) {
            return true
        }
        return VGProfanityBleep.russianPrefixes.contains(where: { word.hasPrefix($0) })
    }

    static func normalize(_ word: String) -> String {
        var result = word.lowercased().replacingOccurrences(of: "ё", with: "е")
        result.removeAll { !$0.isLetter && !$0.isNumber }
        return result
    }

    private static let safeWords: Set<String> = [
        "тебя", "себя", "ребята", "ребятам", "ребятами", "ребенок", "ребенка", "ребенку", "ребенком",
        "учеба", "учебы", "учебе", "учебу", "учебой", "учебник", "учебный", "учебная", "учебное",
        "небо", "неба", "небе", "небом", "небеса", "небесный",
        "хлеб", "хлеба", "хлебу", "хлебом", "хлебный", "хлебобулочный",
        "обед", "обеда", "обеду", "обедом", "обедать", "пообедать",
        "победа", "победы", "победе", "победу", "победой", "победить", "победитель",
        "мебель", "мебели", "мебельный", "лебедь", "лебеди", "лебединый",
        "стебель", "стебля", "стебли", "щебень", "щебня", "гребень", "гребня",
        "дебаты", "дебатов", "требовать", "требует", "требуется", "потребовать", "потребность",
        "истреблять", "истребление", "употреблять", "употребление", "злоупотреблять",
        "оскорблять", "оскорбление", "ослаблять", "ослабление", "влюблять", "влюбленный",
        "углублять", "углубление", "усугублять", "пособлять", "приспособлять", "обособлять",
        "корабль", "корабли", "корабля", "кораблем", "рубль", "рубля", "рублей", "рубли", "рублем",
        "дубль", "ансамбль", "сабля", "сабли", "грабли", "оглобля", "дирижабль", "констебль",
        "сукно", "сукна", "барсук", "барсука", "суккулент", "сук", "сучок",
        "команда", "команды", "команде", "команду", "командой", "командир", "командовать", "командование",
        "мандат", "мандарин", "мандарины", "мандаринов", "мандолина", "нормандский", "нормандия",
        "педагог", "педагогика", "педиатр", "педиатрия", "педикюр", "логопед", "ортопед", "велосипед", "мопед", "энциклопедия",
        "скипидар", "херсон", "херувим", "парикмахер", "парикмахерская", "мохер",
        "страхуй", "страхуйте", "застрахуй", "перестрахуй", "подстрахуй", "страховка", "страхование",
        "пастух", "петух", "лопух", "слух", "дух", "пух", "муха", "сухо", "сухой", "сухая", "сухое",
        "ухо", "брюхо", "кухня", "бухгалтер", "бухгалтерия", "бухта", "шахматы", "вахта", "яхта", "пихта",
        "сразу", "сражение", "сражаться", "сравнить", "сравнение", "сравнивать", "срабатывать", "сработать", "срастаться"
    ]

    private static let russianExact: Set<String> = [
        "бля", "бляд", "блядь", "блять", "бляди", "блядей", "блядям", "блядью", "блядина", "блядство", "блядский",
        "сука", "суки", "суке", "суку", "сукой", "сучка", "сучки", "сучку", "сучкой", "сучара", "сученыш", "сучий", "сучья", "сучье",
        "хуй", "хуя", "хуе", "хуи", "хую", "хуем", "хуями", "хуях", "хуйня", "хуйни", "хуйню", "хуйней", "хуета", "хуетень",
        "хуевый", "хуевая", "хуевое", "хуево", "хуесос", "хуила", "хуище", "нахуй", "нахуя", "похуй", "похую", "нехуй", "нихуя", "дохуя",
        "пизда", "пизды", "пизде", "пизду", "пиздой", "пиздец", "пиздеца", "пиздеж", "пиздатый", "пиздатая", "пиздатое", "пиздато",
        "пиздобол", "пиздабол", "пиздюк", "пиздюки", "пиздюлина", "пиздень", "пиздеть", "спиздить", "спиздил", "распиздяй",
        "еб", "ебать", "ебал", "ебала", "ебали", "ебаный", "ебаная", "ебаное", "ебанутый", "ебанутая", "ебанат", "ебанашка",
        "ебан", "еблан", "ебло", "ебало", "ебальник", "ебут", "ебет", "ебешь", "ебем", "ебете", "еби", "ебите", "ебля", "ебливый",
        "ебашить", "ебошить", "заебал", "заебала", "заебали", "заебать", "заебись", "заебок", "выебал", "выебан", "выебываться",
        "наебал", "наебать", "наебалово", "отъебись", "отьебись", "подъеб", "подьеб", "разъеб", "разьеб", "съебался", "сьебался",
        "уебок", "уебище", "уебан", "долбоеб", "долбоебы", "долбоящер", "охуеть", "охуел", "охуенно", "охуенный", "ахуеть", "ахуел", "ахуенно",
        "мудак", "мудаки", "мудила", "мудило", "мудозвон", "мудень", "мудя",
        "гандон", "гондон", "гандоны", "гондоны",
        "пидор", "пидоры", "пидар", "пидары", "пидр", "пидры", "педик", "педики", "пидорас", "пидорасы", "пидарас", "пидрила", "пидорасина",
        "шлюха", "шлюхи", "шлюху", "шлюхой", "шалава", "шалавы", "проститутка", "курва",
        "дрочить", "дрочу", "дрочит", "дрочила", "дрочка", "залупа", "залупы", "залупу", "манда", "манды", "манду", "елда",
        "хер", "хера", "херу", "хером", "херня", "херовый", "херово", "нахер", "нахера", "похер", "нихера", "охереть", "ахереть",
        "говно", "говна", "говном", "говнюк", "дерьмо", "дерьма", "жопа", "жопы", "жопу", "жопой", "срать", "срака", "засранец", "обосрался",
        "мразь", "мрази", "мразота", "гнида", "падла", "ублюдок", "ублюдки", "выблядок",
        "фак", "факинг", "шит", "бич", "булшит", "мазафакер"
    ]

    private static let russianRoots: [String] = [
        "хуй", "хуя", "хуе", "хуи", "хую",
        "пизд",
        "бляд", "блят", "блядин", "выбляд", "ублюд",
        "еба", "еблан", "ебан", "еби", "ебу", "ебну", "ебш", "ебош", "ебл", "ебт", "ебыв", "ебеш", "ебет",
        "ъеб", "ьеб", "долбоеб", "долбоящ", "уеб", "выеб", "заеб", "наеб", "доеб", "приеб", "проеб", "отьеб", "подьеб", "поеб", "сьеб", "разьеб", "вьеб", "обьеб",
        "мудак", "мудач", "мудил", "мудо",
        "пидор", "пидар", "пидр", "пидри", "педик", "педераст",
        "гандон", "гондон",
        "шлюх", "шлюш", "шалав",
        "залуп", "дроч", "елда",
        "сучар", "сучк", "сучен",
        "херн", "херов", "похер", "нахер", "нихер", "охер", "ахер",
        "говн", "дерьм", "жоп", "засран", "обоср", "проср", "насра", "высра", "срать", "сран", "срак",
        "мразот", "падл", "гнид"
    ]

    private static let russianPrefixes: [String] = [
        "бля", "сук", "хер", "манд"
    ]

    private static let englishExact: Set<String> = [
        "fuck", "fucking", "fucked", "fucker", "fuckers", "fucks", "motherfucker", "motherfucking", "mf",
        "shit", "shits", "shitting", "shitty", "bullshit", "horseshit", "dipshit",
        "bitch", "bitches", "bitching", "bitchy", "sonofabitch",
        "ass", "asses", "asshole", "assholes", "arse", "arsehole", "jackass", "dumbass", "badass", "fatass",
        "bastard", "bastards", "cunt", "cunts", "dick", "dicks", "dickhead",
        "pussy", "pussies", "whore", "whores", "slut", "sluts", "cock", "cocks", "cocksucker",
        "fag", "fags", "faggot", "faggots", "retard", "retarded", "nigger", "niggers", "nigga", "niggas",
        "wanker", "prick", "twat", "douche", "douchebag", "cum", "slutty", "goddamn", "damn"
    ]

    private static let englishRoots: [String] = [
        "fuck", "shit", "bitch", "asshole", "bastard", "cunt", "dickhead", "cocksuck",
        "motherfuck", "bullshit", "pussy", "whore", "slut", "faggot", "nigger", "nigga", "retard", "douche"
    ]

    private static let splitPrefixes: Set<String> = [
        "на", "по", "не", "ни", "до", "за", "во", "в", "от", "об", "при", "про", "вы", "у", "о", "а"
    ]
}

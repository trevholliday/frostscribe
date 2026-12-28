import Foundation

extension JSONEncoder {
    static let frostscribe: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()
}

extension JSONDecoder {
    static let frostscribe: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)

            // The format we write. Building a formatter per date made a long queue take seconds of CPU to read.
            if let date = Date(plainISO8601: string) { return date }

            // ISO 8601 with timezone + fractional seconds (frostscribe native)
            let withFraction = ISO8601DateFormatter()
            withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = withFraction.date(from: string) { return date }

            // ISO 8601 with timezone, no fractional seconds
            let standard = ISO8601DateFormatter()
            standard.formatOptions = [.withInternetDateTime]
            if let date = standard.date(from: string) { return date }

            // Python ripper naive datetimes: "2026-03-21T19:38:54.163428" (no timezone)
            let naive = DateFormatter()
            naive.locale = Locale(identifier: "en_US_POSIX")
            naive.timeZone = TimeZone(identifier: "UTC")
            for fmt in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss"] {
                naive.dateFormat = fmt
                if let date = naive.date(from: string) { return date }
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Cannot decode date from: \(string)"
            )
        }
        return decoder
    }()
}

extension Date {
    /// Parses exactly "2026-12-28T17:04:42Z". Nil for anything else, including out-of-range fields.
    init?(plainISO8601 string: String) {
        let text = Array(string.utf8)
        guard text.count == 20, text[4] == 45, text[7] == 45, text[10] == 84,
              text[13] == 58, text[16] == 58, text[19] == 90 else { return nil }
        func number(_ range: Range<Int>) -> Int? {
            var value = 0
            for byte in text[range] {
                guard (48...57).contains(byte) else { return nil }
                value = value * 10 + Int(byte) - 48
            }
            return value
        }
        guard let year = number(0..<4), let month = number(5..<7), let day = number(8..<10),
              let hour = number(11..<13), let minute = number(14..<16), let second = number(17..<19),
              year >= 1970, (1...12).contains(month), hour < 24, minute < 60, second < 60 else { return nil }
        let isLeap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
        let monthLengths = [31, isLeap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard (1...monthLengths[month - 1]).contains(day) else { return nil }
        let past = year - 1
        let leapDays = past / 4 - past / 100 + past / 400 - 477   // 477 leap days before 1970
        let days = (year - 1970) * 365 + leapDays + monthLengths[..<(month - 1)].reduce(0, +) + day - 1
        self.init(timeIntervalSince1970: Double(days * 86400 + hour * 3600 + minute * 60 + second))
    }
}

extension Data {
    func writeAtomically(to url: URL) throws {
        // Foundation picks a unique temporary name. With one shared name, simultaneous writers swapped the
        // same two files and locked each other up inside the kernel, freezing the worker.
        try write(to: url, options: .atomic)
    }
}

extension MediaServer {
    // Emby uses the same folder structure as Jellyfin.
    static var emby: MediaServer { .jellyfin }
}

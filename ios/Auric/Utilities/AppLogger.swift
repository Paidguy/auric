import Foundation
import os

enum AppLogger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.paidguy.auric"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let audio = Logger(subsystem: subsystem, category: "audio")
    static let library = Logger(subsystem: subsystem, category: "library")
    static let metadata = Logger(subsystem: subsystem, category: "metadata")
    static let database = Logger(subsystem: subsystem, category: "database")
    static let artwork = Logger(subsystem: subsystem, category: "artwork")
    static let lyrics = Logger(subsystem: subsystem, category: "lyrics")
}

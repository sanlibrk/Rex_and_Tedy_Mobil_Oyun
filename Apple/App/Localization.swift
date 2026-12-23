import Foundation

func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Display the record in the device's current local time and language.
/// An existing score without a timestamp must not pretend it was set today.
func endlessRecordDateText(_ date: Date?, score: Int) -> String {
    guard let date else { return L(score > 0 ? "endless.date.unknown" : "endless.date.none") }
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return formatter.string(from: date)
}

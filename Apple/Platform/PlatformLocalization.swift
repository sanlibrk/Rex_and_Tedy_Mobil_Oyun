import Foundation

/// Independent strings for controller guidance, so changes in the shared story
/// localization files never overwrite platform-specific labels.
func PL(_ key: String) -> String {
    NSLocalizedString(key, tableName: "Platform", comment: "")
}

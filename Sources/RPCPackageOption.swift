import Foundation

struct RPCPackageOption: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var help: String?
    var defaultChoice: String
    var choices: [RPCPackageChoice]
}

struct RPCPackageChoice: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var changes: RPCPackageOptionChanges
}

struct RPCPackageOptionChanges: Codable, Equatable {
    var statusDisplay: PresenceStatusDisplay?
    var displayName: String?
    var details: String?
    var state: String?
    var activityType: PresenceActivityType?
    var includeTrackTimestamps: Bool?
    var pauseBehavior: PresencePauseBehavior?
}

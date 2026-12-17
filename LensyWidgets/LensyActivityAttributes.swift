import ActivityKit
import Foundation

struct LensyActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var removeAt: Date
    }
}

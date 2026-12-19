import Foundation
#if canImport(ActivityKit)
import ActivityKit

@available(iOS 16.2, *)
public struct RettyAgentActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var workingCount: Int
        public var blockedCount: Int
        public var doneCount: Int
        public var headlineAgent: String
        public var headlineState: String // "blocked" | "error" | "working" | "done"
        public var headlineTitle: String
        public var headlineSubtitle: String
        public var deepLinkURL: String

        public init(
            workingCount: Int,
            blockedCount: Int,
            doneCount: Int,
            headlineAgent: String,
            headlineState: String,
            headlineTitle: String,
            headlineSubtitle: String,
            deepLinkURL: String
        ) {
            self.workingCount = workingCount
            self.blockedCount = blockedCount
            self.doneCount = doneCount
            self.headlineAgent = headlineAgent
            self.headlineState = headlineState
            self.headlineTitle = headlineTitle
            self.headlineSubtitle = headlineSubtitle
            self.deepLinkURL = deepLinkURL
        }
    }

    public var startedAt: Date

    public init(startedAt: Date) {
        self.startedAt = startedAt
    }
}
#endif

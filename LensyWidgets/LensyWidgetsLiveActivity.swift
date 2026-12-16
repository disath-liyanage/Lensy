//
//  LensyWidgetsLiveActivity.swift
//  LensyWidgets
//
//  Created by Disath Liyanage on 2026-12-17.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct LensyWidgetsAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        // Dynamic stateful properties about your activity go here!
        var emoji: String
    }

    // Fixed non-changing properties about your activity go here!
    var name: String
}

struct LensyWidgetsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LensyWidgetsAttributes.self) { context in
            // Lock screen/banner UI goes here
            VStack {
                Text("Hello \(context.state.emoji)")
            }
            .activityBackgroundTint(Color.cyan)
            .activitySystemActionForegroundColor(Color.black)

        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded UI goes here.  Compose the expanded UI through
                // various regions, like leading/trailing/center/bottom
                DynamicIslandExpandedRegion(.leading) {
                    Text("Leading")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Trailing")
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Bottom \(context.state.emoji)")
                    // more content
                }
            } compactLeading: {
                Text("L")
            } compactTrailing: {
                Text("T \(context.state.emoji)")
            } minimal: {
                Text(context.state.emoji)
            }
            .widgetURL(URL(string: "http://www.apple.com"))
            .keylineTint(Color.red)
        }
    }
}

extension LensyWidgetsAttributes {
    fileprivate static var preview: LensyWidgetsAttributes {
        LensyWidgetsAttributes(name: "World")
    }
}

extension LensyWidgetsAttributes.ContentState {
    fileprivate static var smiley: LensyWidgetsAttributes.ContentState {
        LensyWidgetsAttributes.ContentState(emoji: "😀")
     }
     
     fileprivate static var starEyes: LensyWidgetsAttributes.ContentState {
         LensyWidgetsAttributes.ContentState(emoji: "🤩")
     }
}

#Preview("Notification", as: .content, using: LensyWidgetsAttributes.preview) {
   LensyWidgetsLiveActivity()
} contentStates: {
    LensyWidgetsAttributes.ContentState.smiley
    LensyWidgetsAttributes.ContentState.starEyes
}

//
//  OpenStrapBreathingLiveActivity.swift
//  Live breathing-session activity — lock screen + Dynamic Island. Shows the
//  real McCraty & Zayas 2014 cardiac-coherence score (never a fabricated
//  number — an honest "Calibrating…" until enough live RR has accumulated,
//  matching CalmBreathingView's in-app state) and a live-counting timer.
//
//  Deliberately separate from OpenStrapWidgetLiveActivity.swift (the workout
//  one) — different content entirely (coherence, not HR/zone/strain) — kept
//  independent so the well-tuned workout activity is never at risk here.
//
//  The attributes struct MUST stay identical to the copy in
//  BreathingLiveActivityBridge.swift (Runner target) — ActivityKit matches by
//  type name + Codable shape.
//
//  No per-breath animation sync here on purpose: ActivityKit rate-limits
//  updates, and the phone screen (not the lock screen) is the pacer while the
//  session is active — this is a passive coherence readout, not a driver.
//

import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Attributes

struct OpenStrapBreathingAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    var coherenceScore: Double // -1 = not yet available ("Calibrating…")
  }
  var startedAt: Date
}

private let kAppGroup = AppGroup.identifier

private func shownScore(_ context: ActivityViewContext<OpenStrapBreathingAttributes>) -> Double? {
  guard !context.isStale, context.state.coherenceScore.isFinite else { return nil }
  return context.state.coherenceScore
}

private func scoreText(_ value: Double?) -> String {
  guard let value else { return String(localized: "No signal") }
  guard value >= 0 else { return String(localized: "Calibrating…") }
  return (value / 100).formatted(.percent.precision(.fractionLength(0)))
}

// MARK: - Interactive stop (iOS 17+) — separate flag from the workout's
// end_session so the two Live Activities never collide.

@available(iOSApplicationExtension 17.0, *)
struct EndBreathingIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "End session"
  func perform() async throws -> some IntentResult {
    UserDefaults(suiteName: kAppGroup)?.set(true, forKey: "end_breathing_session")
    for activity in Activity<OpenStrapBreathingAttributes>.activities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    return .result()
  }
}

// MARK: - Lock screen

private struct BreathingLockScreenView: View {
  let context: ActivityViewContext<OpenStrapBreathingAttributes>
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var body: some View {
    let score = shownScore(context)
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 4) {
        Label("Coherence", systemImage: "wind")
          .font(.subheadline)
          .symbolEffect(.pulse, options: .repeating, isActive: score != nil && !reduceMotion)
        Text(scoreText(score)).font(.headline.monospacedDigit())
          .contentTransition(.numericText())
      }
      .accessibilityElement(children: .combine)
      Spacer(minLength: 0)
      Text(context.attributes.startedAt, style: .timer)
        .font(.subheadline.monospacedDigit()).multilineTextAlignment(.trailing)
        .accessibilityLabel(Text("Elapsed time"))
        .accessibilityValue(Text(context.attributes.startedAt, style: .timer))
      Button(intent: EndBreathingIntent()) {
        Image(systemName: "stop.fill")
      }
      .accessibilityLabel(Text("End session"))
      .tint(.teal).buttonBorderShape(.capsule)
    }
    .padding(12)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    .padding(6)
  }
}

// MARK: - Widget config

struct OpenStrapBreathingLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: OpenStrapBreathingAttributes.self) { context in
      BreathingLockScreenView(context: context)
        .activitySystemActionForegroundColor(.teal)
    } dynamicIsland: { context in
      let score = shownScore(context)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Image(systemName: "wind").font(.system(size: 18)).foregroundStyle(.teal)
        }
        DynamicIslandExpandedRegion(.trailing) {
          VStack(alignment: .trailing, spacing: 0) {
            Text(scoreText(score))
              .font(.system(size: 18, weight: .bold, design: .rounded))
              .foregroundStyle(.teal).contentTransition(.numericText())
            Text("Coherence").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
          }
        }
        DynamicIslandExpandedRegion(.center) {
          Text(context.attributes.startedAt, style: .timer)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
        }
        DynamicIslandExpandedRegion(.bottom) {
          if #available(iOSApplicationExtension 17.0, *) {
            Button(intent: EndBreathingIntent()) {
              Label("End session", systemImage: "stop.fill").font(.system(size: 12, weight: .bold))
            }
            .tint(.teal).buttonBorderShape(.capsule)
          }
        }
      } compactLeading: {
        Image(systemName: "wind").font(.system(size: 14)).foregroundStyle(.teal)
      } compactTrailing: {
        Group {
          if let score, score >= 0 {
            Text(scoreText(score))
          } else if score != nil {
            ViewThatFits(in: .horizontal) {
              Text("Calibration").fixedSize()
              Text("Starting").fixedSize()
              Image(systemName: "hourglass")
            }
          } else {
            Image(systemName: "waveform.slash")
          }
        }
          .accessibilityLabel(Text("Coherence"))
          .accessibilityValue(Text(scoreText(score)))
          .font(.caption.bold()).foregroundStyle(.teal)
      } minimal: {
        Image(systemName: score.map { $0 < 0 ? "hourglass" : "wind" } ?? "waveform.slash")
          .font(.caption).foregroundStyle(.teal)
          .accessibilityLabel(Text("Coherence"))
          .accessibilityValue(Text(scoreText(score)))
      }
      .keylineTint(.teal)
    }
  }
}

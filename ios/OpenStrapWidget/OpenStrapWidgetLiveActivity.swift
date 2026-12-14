//
//  OpenStrapWidgetLiveActivity.swift
//  Live workout activity — lock screen + Dynamic Island, claymorphic.
//  Live HR (pulsing heart), the 5 HR zones with the current one lit, strain,
//  active calories, and a live-counting timer. Persists on the lock screen while
//  the session runs (started/updated/ended from the app via ActivityKit).
//
import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

private let kAppGroup = AppGroup.identifier

private func zoneColor(_ zone: Int, island: Bool = false) -> Color {
  let pal = island ? SW.Pal.dark : SW.pal
  switch zone {
  case 1: return island ? SW.c(0x93C5FD) : .secondary
  case 2: return pal.sleep
  case 3: return pal.good
  case 4: return pal.warn
  case 5: return pal.bad
  default: return .secondary
  }
}

// MARK: - Pieces

private struct PulseHeart: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let size: CGFloat
  let live: Bool
  var body: some View {
    if !live {
      Image(systemName: "heart").font(.system(size: size)).foregroundStyle(.secondary)
    } else if #available(iOSApplicationExtension 17.0, *) {
      Image(systemName: "heart.fill").font(.system(size: size))
        .foregroundStyle(Color.red).symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
    } else {
      Image(systemName: "heart.fill").font(.system(size: size)).foregroundStyle(Color.red)
    }
  }
}

private struct ZoneBar: View {
  let zone: Int
  var island = false
  var body: some View {
    HStack(spacing: 5) {
      ForEach(1...5, id: \.self) { z in
        RoundedRectangle(cornerRadius: 4, style: .continuous)
          .fill(z <= zone ? zoneColor(zone, island: island) : Color.secondary.opacity(0.25))
          .frame(height: 8)
          .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
      }
    }
  }
}

private func hrText(_ v: Int) -> String { v > 0 ? "\(v)" : "" }
private func strainText(_ value: Double?) -> String {
  guard let value, value.isFinite, value >= 0 else { return "" }
  return SW.strainText(value)
}

// The frame to draw. The bridge stamps every push with a stale date a minute
// out, and the app stops pushing when the band stops reporting HR or the app
// dies, so a stale frame's bpm and zone are an old reading, not a live one:
// blank them. Strain and kcal are session tallies, still true as of that frame.
private func shownState(
  _ context: ActivityViewContext<OpenStrapWidgetAttributes>
) -> OpenStrapWidgetAttributes.ContentState {
  context.state.displayed(stale: context.isStale)
}

extension OpenStrapWidgetAttributes.ContentState {
  func displayed(stale: Bool) -> Self {
    var state = self
    if stale { state.hr = 0 }
    if state.hr <= 0 || !(1...5).contains(state.zone) { state.zone = 0 }
    return state
  }

  var zoneLabel: Text {
    if hr <= 0 { return Text("No signal") }
    if zone == 0 { return Text("No zone") }
    return Text("Zone \(zone)")
  }
}

// MARK: - Finish (interactive, iOS 17+)

@available(iOSApplicationExtension 17.0, *)
struct EndSessionIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Finish session"
  func perform() async throws -> some IntentResult {
    UserDefaults(suiteName: kAppGroup)?.set(true, forKey: "end_session")
    for activity in Activity<OpenStrapWidgetAttributes>.activities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    return .result()
  }
}

// MARK: - Lock screen

private struct LockScreenView: View {
  let context: ActivityViewContext<OpenStrapWidgetAttributes>
  @Environment(\.dynamicTypeSize) private var typeSize
  var body: some View {
    let s = shownState(context)
    let strain = strainText(s.strain)
    VStack(alignment: .leading, spacing: 8) {
      if typeSize.isAccessibilitySize {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
          if s.hr > 0 {
            Text("\(s.hr) BPM").font(.headline.bold().monospacedDigit())
          } else {
            Text("No signal").font(.headline)
          }
          Spacer(minLength: 0)
          elapsed.font(.caption.monospacedDigit())
        }
        if s.hr > 0 { s.zoneLabel.font(.caption.weight(.semibold)) }
        VStack(alignment: .leading, spacing: 3) {
          if !strain.isEmpty { stat("Workout strain", strain) }
          if let calories = s.calories { stat("kcal", String(calories)) }
        }
      } else {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          PulseHeart(size: 20, live: s.hr > 0).accessibilityHidden(true)
          if s.hr > 0 {
            Text("\(s.hr) BPM").font(.title2.bold().monospacedDigit())
              .contentTransition(.numericText())
          } else {
            Text("No signal").font(.headline)
          }
          Spacer(minLength: 4)
          if !strain.isEmpty {
            stat("Workout strain", strain)
          }
          if let calories = s.calories {
            stat("kcal", String(calories))
          }
        }
        HStack(alignment: .firstTextBaseline) {
          if s.hr > 0 {
            s.zoneLabel.font(.subheadline.weight(.semibold))
          }
          Spacer(minLength: 0)
          elapsed.font(.subheadline.monospacedDigit())
        }
        if s.zone > 0 {
          ZoneBar(zone: s.zone).accessibilityHidden(true)
        }
      }
    }
    .padding(12)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    .padding(6)
  }

  private var elapsed: some View {
    Text(context.attributes.startedAt, style: .timer)
      .multilineTextAlignment(.trailing)
      .accessibilityLabel(Text("Elapsed time"))
      .accessibilityValue(Text(context.attributes.startedAt, style: .timer))
  }

  private func stat(_ label: LocalizedStringKey, _ value: String) -> some View {
    let layout = typeSize.isAccessibilitySize
      ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
      : AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
    return layout {
      Text(value).font(.headline.monospacedDigit()).contentTransition(.numericText())
      Text(label).font(.caption).foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(label))
    .accessibilityValue(Text(value))
  }
}

// MARK: - Widget config

struct OpenStrapWidgetLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: OpenStrapWidgetAttributes.self) { context in
      if let lift = context.state.lift {
        StrengthActivityView(lift: lift).activityBackgroundTint(.black)
      } else {
        LockScreenView(context: context)
          .activitySystemActionForegroundColor(Color.red)
      }
    } dynamicIsland: { context in
      let s = shownState(context)
      let live = s.hr > 0
      // The island is always black whatever the app theme, so it draws with
      // the dark palette; the light one put near-white empty zones on black.
      if let lift = s.lift {
        return DynamicIsland {
          DynamicIslandExpandedRegion(.bottom) {
            StrengthActivityView(lift: lift, island: true)
          }
        } compactLeading: {
          Image(systemName: lift.paused ? "pause.fill" : "dumbbell.fill")
            .foregroundStyle(.orange).accessibilityLabel(Text(verbatim: lift.exercise))
        } compactTrailing: {
          if let end = lift.restEnd, !lift.paused {
            StrengthCountdown(end: end)
          } else {
            Text(verbatim: lift.set).font(.caption.bold().monospacedDigit())
          }
        } minimal: {
          Image(systemName: lift.paused ? "pause.fill" : lift.restEnd == nil ? "dumbbell.fill" : "timer")
            .foregroundStyle(.orange)
        }.keylineTint(.orange)
      }
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          HStack(spacing: 6) {
            PulseHeart(size: 16, live: live)
            Text(hrText(s.hr)).font(.system(size: 22, weight: .bold, design: .rounded))
              .foregroundStyle(.white).contentTransition(.numericText())
          }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(live ? Text("\(s.hr) BPM") : Text("No signal"))
        }
        DynamicIslandExpandedRegion(.trailing) {
          let value = strainText(s.strain)
          if !value.isEmpty {
            VStack(alignment: .trailing, spacing: 0) {
              Text(value)
              .font(.system(size: 20, weight: .bold, design: .rounded))
              .foregroundStyle(SW.Pal.dark.move).contentTransition(.numericText())
              Text("Workout strain").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Workout strain"))
            .accessibilityValue(Text(value))
          }
        }
        DynamicIslandExpandedRegion(.center) {
          Text(context.attributes.startedAt, style: .timer)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .accessibilityLabel(Text("Elapsed time"))
            .accessibilityValue(Text(context.attributes.startedAt, style: .timer))
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(spacing: 4) {
            HStack(spacing: 8) {
              if s.zone > 0 {
                ZoneBar(zone: s.zone, island: true).accessibilityElement(children: .ignore).accessibilityLabel(s.zoneLabel)
              } else {
                s.zoneLabel.font(.caption)
              }
              if let kcal = s.calories {
                Spacer(minLength: 4)
                Text("\(kcal) kcal").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
              }
            }
            if #available(iOSApplicationExtension 17.0, *) {
              Button(intent: EndSessionIntent()) {
                Label("Finish session", systemImage: "stop.fill")
                  .labelStyle(.titleAndIcon).font(.caption.bold())
              }
              .tint(Color.red).buttonBorderShape(.capsule)
            }
          }.padding(.top, 2)
        }
      } compactLeading: {
        HStack(spacing: 3) {
          if live {
            PulseHeart(size: 12, live: true)
            Text(hrText(s.hr)).font(.caption.bold().monospacedDigit())
          } else {
            Image(systemName: "heart.slash").font(.caption.bold())
          }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(live ? Text("\(s.hr) BPM") : Text("No signal"))
      } compactTrailing: {
        if s.zone > 0 {
          Text("Z\(s.zone)").font(.caption.bold()).foregroundStyle(zoneColor(s.zone, island: true))
            .accessibilityLabel(s.zoneLabel)
        } else if live {
          Image(systemName: "minus.circle").accessibilityLabel(s.zoneLabel)
        }
      } minimal: {
        if live {
          Text(hrText(s.hr)).font(.caption.bold().monospacedDigit()).foregroundStyle(Color.red)
            .accessibilityLabel(Text("\(s.hr) BPM"))
        } else {
          Image(systemName: "heart.slash").accessibilityLabel(Text("No signal"))
        }
      }
      .keylineTint(Color.red)
    }
  }
}

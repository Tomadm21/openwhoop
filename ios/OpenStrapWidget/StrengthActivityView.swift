import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

struct StrengthActivityView: View {
  let lift: StrengthFrame
  var island = false
  private var accent: Color { Color(red: 1, green: 0.53, blue: 0.29) }

  var body: some View {
    VStack(alignment: .leading, spacing: island ? 7 : 12) {
      HStack(spacing: 10) {
        Image(systemName: "figure.strengthtraining.traditional")
          .font(.system(size: 28)).foregroundStyle(accent).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: lift.exercise).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
          if !lift.muscle.isEmpty {
            Text(verbatim: lift.muscle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
          }
        }
        Spacer(minLength: 0)
        if lift.paused {
          Image(systemName: "pause.fill").foregroundStyle(accent)
            .accessibilityLabel(lift.german ? "Pausiert" : "Paused")
        } else if let end = lift.restEnd {
          StrengthCountdown(end: end).foregroundStyle(accent)
        }
      }
      HStack(spacing: 6) {
        stat(lift.set, lift.german ? "Satz" : "Set")
        stat(lift.amount, lift.amountLabel)
        stat(lift.load, lift.unit)
        stat(lift.effort, "RPE")
        Button(intent: EditStrengthIntent(lift.token)) {
          Image(systemName: "pencil").frame(width: 44, height: 44)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
        }
        .accessibilityLabel(lift.german ? "Satz öffnen" : "Open set")
        if lift.canLog && !lift.paused {
          Button(intent: ConfirmStrengthIntent(lift.token)) {
            Image(systemName: "checkmark").bold().foregroundStyle(.black)
              .frame(width: 44, height: 44)
              .background(.white, in: RoundedRectangle(cornerRadius: 14))
          }
          .accessibilityLabel(lift.german ? "Satz erfassen" : "Log set")
        }
      }
      .buttonStyle(.plain)
    }
    .foregroundStyle(.white)
    .environment(\.colorScheme, .dark)
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .padding(island ? 2 : 16)
    .background {
      if !island {
        LinearGradient(colors: [.black, Color(red: 0.30, green: 0.11, blue: 0.05)],
                       startPoint: .bottomLeading, endPoint: .topTrailing)
      }
    }
  }

  private func stat(_ value: String, _ label: String) -> some View {
    VStack(spacing: 2) {
      Text(verbatim: value).font(.headline.monospacedDigit()).minimumScaleFactor(0.6)
      Text(verbatim: label).font(.caption).foregroundStyle(.secondary).minimumScaleFactor(0.7)
    }
    .lineLimit(1).frame(maxWidth: .infinity)
    .accessibilityElement(children: .ignore).accessibilityLabel("\(label) \(value)")
  }
}

struct StrengthCountdown: View {
  let end: Date
  var body: some View {
    let now = Date()
    Text(timerInterval: min(now, end)...end, countsDown: true, showsHours: false)
      .font(.caption.bold().monospacedDigit()).multilineTextAlignment(.trailing)
      .frame(width: 46)
  }
}

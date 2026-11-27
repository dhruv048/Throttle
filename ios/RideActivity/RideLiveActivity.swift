import ActivityKit
import SwiftUI
import UIKit
import WidgetKit

private let orange = Color(red: 227 / 255, green: 107 / 255, blue: 36 / 255)

/// The ride on the Lock Screen and in the Dynamic Island: speed big in
/// orange, distance and time beside it, the newest photo from the route.
@available(iOS 16.1, *)
struct RideLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: RideActivityAttributes.self) { context in
      LockScreenView(context: context)
        .activityBackgroundTint(Color.black.opacity(0.88))
        .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { context in
      let s = context.state
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          VStack(alignment: .leading, spacing: 0) {
            Text(s.speed)
              .font(.system(size: 34, weight: .heavy, design: .rounded))
              .foregroundColor(orange)
              .monospacedDigit()
            Text(s.speedUnit.uppercased())
              .font(.system(size: 11, weight: .semibold))
              .foregroundColor(.white.opacity(0.6))
          }
          .padding(.leading, 6)
        }
        DynamicIslandExpandedRegion(.trailing) {
          VStack(alignment: .trailing, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
              Text(s.distance)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .monospacedDigit()
              Text(s.distanceUnit)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white.opacity(0.6))
            }
            ClockText(state: s)
              .font(.system(size: 15, weight: .semibold, design: .rounded))
              .foregroundColor(.white.opacity(0.8))
          }
          .padding(.trailing, 6)
        }
        DynamicIslandExpandedRegion(.bottom) {
          HStack(spacing: 8) {
            VehicleIcon(vehicle: context.attributes.vehicle, size: 18)
            Text(statusLine(context))
              .font(.system(size: 13, weight: .medium))
              .foregroundColor(.white.opacity(0.75))
              .lineLimit(1)
            Spacer()
            PhotoThumb(state: s, size: 30)
          }
          .padding(.horizontal, 6)
        }
      } compactLeading: {
        VehicleIcon(vehicle: context.attributes.vehicle, size: 20)
      } compactTrailing: {
        Text("\(s.speed)")
          .font(.system(size: 15, weight: .bold, design: .rounded))
          .foregroundColor(orange)
          .monospacedDigit()
      } minimal: {
        Image(systemName: s.paused || s.autoPaused ? "pause.fill" : "record.circle")
          .foregroundColor(orange)
      }
    }
  }
}

@available(iOS 16.1, *)
private func statusLine(_ context: ActivityViewContext<RideActivityAttributes>) -> String {
  let s = context.state
  if s.paused { return "Paused" }
  if s.autoPaused { return "Stopped · clock paused" }
  let photos = s.photos == 0 ? "" : " · \(s.photos) photo\(s.photos == 1 ? "" : "s")"
  return context.attributes.vehicleName + photos
}

@available(iOS 16.1, *)
private struct LockScreenView: View {
  let context: ActivityViewContext<RideActivityAttributes>

  var body: some View {
    let s = context.state
    HStack(alignment: .center, spacing: 14) {
      VStack(alignment: .leading, spacing: 0) {
        Text(s.speed)
          .font(.system(size: 46, weight: .heavy, design: .rounded))
          .foregroundColor(orange)
          .monospacedDigit()
        Text(s.speedUnit.uppercased())
          .font(.system(size: 11, weight: .semibold))
          .foregroundColor(.white.opacity(0.6))
      }
      VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
          Text(s.distance)
            .font(.system(size: 24, weight: .bold, design: .rounded))
            .monospacedDigit()
          Text(s.distanceUnit)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.white.opacity(0.6))
          Spacer(minLength: 8)
          ClockText(state: s)
            .font(.system(size: 20, weight: .semibold, design: .rounded))
        }
        Text(statusLine(context))
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(s.autoPaused || s.paused ? orange : .white.opacity(0.7))
          .lineLimit(1)
      }
      PhotoThumb(state: s, size: 54)
    }
    .foregroundColor(.white)
    .padding(16)
  }
}

/// The ride's clock: ticking on its own while riding, still while paused.
@available(iOS 16.1, *)
private struct ClockText: View {
  let state: RideActivityAttributes.ContentState

  var body: some View {
    if let start = state.clockStart, !state.paused, !state.autoPaused {
      Text(timerInterval: start...Date.distantFuture, countsDown: false)
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: 90, alignment: .trailing)
    } else {
      Text(state.elapsed).monospacedDigit()
    }
  }
}

/// The newest photo from the route, if there is one.
@available(iOS 16.1, *)
private struct PhotoThumb: View {
  let state: RideActivityAttributes.ContentState
  let size: CGFloat

  var body: some View {
    if state.photos > 0, let url = RidePhotoStore.url,
      let image = UIImage(contentsOfFile: url.path)
    {
      Image(uiImage: image)
        .resizable()
        .aspectRatio(contentMode: .fill)
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
        .overlay(
          RoundedRectangle(cornerRadius: size * 0.22)
            .stroke(Color.white.opacity(0.9), lineWidth: 1.5))
        .id(state.photoVersion)
    }
  }
}

/// A motorcycle (the app's own glyph) or a car, in orange.
@available(iOS 16.1, *)
private struct VehicleIcon: View {
  let vehicle: String
  let size: CGFloat

  var body: some View {
    Group {
      if vehicle == "car" {
        Image(systemName: "car.fill").resizable()
      } else {
        Image("Motorcycle").renderingMode(.template).resizable()
      }
    }
    .aspectRatio(contentMode: .fit)
    .frame(width: size, height: size)
    .foregroundColor(orange)
  }
}

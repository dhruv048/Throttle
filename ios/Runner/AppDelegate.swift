import ActivityKit
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  // Push notifications are Firebase Cloud Messaging's (firebase_messaging):
  // it configures Firebase from GoogleService-Info.plist, registers with
  // APNs and shows banners while the app is open (see lib/services/push.dart).

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ThrottleNative")
    else { return }
    let messenger = registrar.messenger()

    let live = FlutterMethodChannel(name: "throttle/live_activity", binaryMessenger: messenger)
    live.setMethodCallHandler { call, result in
      if #available(iOS 16.1, *) {
        RideActivityController.shared.handle(call, result: result)
      } else {
        result(false)
      }
    }
  }
}

/// Starts, updates and ends the ride's Live Activity for the Dart side.
@available(iOS 16.1, *)
final class RideActivityController {
  static let shared = RideActivityController()
  private var activity: Activity<RideActivityAttributes>?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "start":
      result(start(args))
    case "update":
      update(args)
      result(nil)
    case "photo":
      if let data = (args["bytes"] as? FlutterStandardTypedData)?.data {
        savePhoto(data)
      }
      result(nil)
    case "end":
      end()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func state(_ a: [String: Any]) -> RideActivityAttributes.ContentState {
    let secs = a["secs"] as? Int ?? 0
    let running = a["running"] as? Bool ?? false
    return RideActivityAttributes.ContentState(
      distance: a["distance"] as? String ?? "0.0",
      distanceUnit: a["distanceUnit"] as? String ?? "km",
      speed: a["speed"] as? String ?? "0",
      speedUnit: a["speedUnit"] as? String ?? "km/h",
      clockStart: running ? Date().addingTimeInterval(-Double(secs)) : nil,
      elapsed: a["elapsed"] as? String ?? "0:00",
      paused: a["paused"] as? Bool ?? false,
      autoPaused: a["autoPaused"] as? Bool ?? false,
      photos: a["photos"] as? Int ?? 0,
      photoVersion: a["photoVersion"] as? Int ?? 0)
  }

  private func start(_ args: [String: Any]) -> Bool {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
    // One ride at a time: end any left over (say, from a crash).
    for old in Activity<RideActivityAttributes>.activities {
      Task { await old.end(dismissalPolicy: .immediate) }
    }
    removePhoto()
    let attributes = RideActivityAttributes(
      vehicleName: args["vehicleName"] as? String ?? "Ride",
      vehicle: args["vehicle"] as? String ?? "bike")
    do {
      activity = try Activity.request(
        attributes: attributes, contentState: state(args), pushType: nil)
      return true
    } catch {
      NSLog("Live Activity didn't start: \(error.localizedDescription)")
      return false
    }
  }

  /// Updates the ride's activity, also one started before the app was
  /// relaunched (or hot-restarted), which this object no longer holds.
  private func update(_ args: [String: Any]) {
    let next = state(args)
    let running = activity.map { [$0] } ?? Activity<RideActivityAttributes>.activities
    for a in running {
      Task { await a.update(using: next) }
    }
  }

  private func end() {
    let all = Activity<RideActivityAttributes>.activities
    activity = nil
    for a in all {
      Task { await a.end(dismissalPolicy: .immediate) }
    }
    removePhoto()
  }

  /// Keeps a small copy (160 px) for the activity: it has little memory.
  private func savePhoto(_ data: Data) {
    guard let url = RidePhotoStore.url, let image = UIImage(data: data) else { return }
    let side: CGFloat = 160
    let scale = side / max(1, min(image.size.width, image.size.height))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let renderer = UIGraphicsImageRenderer(size: size)
    let small = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    try? small.jpegData(compressionQuality: 0.7)?.write(to: url, options: .atomic)
  }

  private func removePhoto() {
    if let url = RidePhotoStore.url { try? FileManager.default.removeItem(at: url) }
  }
}

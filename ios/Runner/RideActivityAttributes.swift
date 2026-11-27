import ActivityKit
import Foundation

/// The ride being recorded, as the Live Activity (Lock Screen and Dynamic
/// Island) shows it. Shared by the app, which starts and updates it, and
/// the RideActivity extension, which draws it.
///
/// Everything arrives already formatted in the rider's units, so the
/// extension only lays it out. Nothing here is stored anywhere but on the
/// phone: the activity is updated locally while the app records.
@available(iOS 16.1, *)
struct RideActivityAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    /// "12.4"
    var distance: String
    /// "km" or "mi"
    var distanceUnit: String
    /// "54"
    var speed: String
    /// "km/h" or "mph"
    var speedUnit: String
    /// When the clock would have started had it never paused; nil while
    /// paused (then [elapsed] is shown as it is).
    var clockStart: Date?
    /// "1:02:15", for when the clock isn't running.
    var elapsed: String
    /// Paused by the rider.
    var paused: Bool
    /// Stopped in traffic: the clock waits for them.
    var autoPaused: Bool
    /// Photos added on the ride so far.
    var photos: Int
    /// Bumped with each new photo, so the newest one is drawn.
    var photoVersion: Int
  }

  /// "Yamaha MT-15"
  var vehicleName: String
  /// "bike" or "car"
  var vehicle: String
}

/// Where the app leaves the newest ride photo for the Live Activity: a small
/// JPEG in the app group both share.
enum RidePhotoStore {
  static let appGroup = "group.com.wheelsclub.app"

  static var url: URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
      .appendingPathComponent("ride_live_photo.jpg")
  }
}

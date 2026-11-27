import SwiftUI
import WidgetKit

@main
struct RideActivityBundle: WidgetBundle {
  var body: some Widget {
    if #available(iOS 16.1, *) {
      RideLiveActivity()
    }
  }
}

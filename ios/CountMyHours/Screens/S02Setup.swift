import SwiftUI

struct SetupScreen: View {
  var done: () -> Void

  var body: some View {
    HoursSetupScreen(done: done)
  }
}

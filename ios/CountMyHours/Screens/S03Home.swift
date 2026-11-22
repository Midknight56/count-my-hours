import SwiftUI

struct HomeScreen: View {
  let workspace: Workspace

  var body: some View {
    HoursDashboard(workspace: workspace)
  }
}

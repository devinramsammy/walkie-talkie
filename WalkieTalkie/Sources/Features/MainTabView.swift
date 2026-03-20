import SwiftUI

struct MainTabView: View {
    @ObservedObject var viewModel: RecorderViewModel

    var body: some View {
        RecorderView(viewModel: viewModel)
        .tint(.green)
        .preferredColorScheme(.dark)
    }
}

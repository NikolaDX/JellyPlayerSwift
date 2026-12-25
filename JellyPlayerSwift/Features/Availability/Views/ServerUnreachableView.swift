import SwiftUI

struct ServerUnreachableView: View {
    @ObservedObject var serverStatusService = ServerStatusService.shared

    var body: some View {
        ContentUnavailableView {
            Label("Can't reach server", systemImage: "server.rack")
        } description: {
            Text("The server didn't respond. Check that it's running, or listen to downloaded music.")
        } actions: {
            VStack(spacing: 12) {
                Button {
                    Task {
                        await serverStatusService.reconnect()
                    }
                } label: {
                    Text("Retry")
                        .padding(15)
                        .padding(.horizontal, 20)
                        .background(.secondary.opacity(0.2))
                        .clipShape(.rect(cornerRadius: 10))
                }
                .accessibilityHint("Try connecting to the server again")

                NavigationLink {
                    DownloadedView()
                } label: {
                    Text("Downloaded")
                        .foregroundStyle(.blue)
                        .padding(15)
                        .padding(.horizontal, 20)
                        .background(.secondary.opacity(0.2))
                        .clipShape(.rect(cornerRadius: 10))
                }
                .accessibilityHint("Head to the downloads page")
                .foregroundStyle(.primary)
            }
        }
    }
}

#Preview {
    ServerUnreachableView()
}

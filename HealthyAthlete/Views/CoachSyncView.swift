import SwiftUI

/// Settings → Coach sync: pair with a one-time code, then see whether data is getting out.
struct CoachSyncView: View {
    @Environment(CoachSync.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var server = ""
    @State private var working = false
    @State private var error: String?
    @State private var confirmDisconnect = false

    var body: some View {
        Form {
            if sync.isPaired {
                pairedSections
            } else {
                pairingSections
            }
        }
        .navigationTitle("Coach sync")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
        .onAppear { server = sync.serverText }
    }

    // MARK: Not paired

    @ViewBuilder private var pairingSections: some View {
        Section {
            TextField("sync.example.com", text: $server)
                .textContentType(.URL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("syncServer")
            TextField("Pairing code", text: $code)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .accessibilityIdentifier("syncCode")
        } header: {
            Text("Connect")
        } footer: {
            Text("Every set, edit and finished workout is sent as you log it, so your coach can follow along. Only workouts started after you connect are sent. The code is single-use and comes from your server.")
        }

        Section {
            Button {
                Task { await connect() }
            } label: {
                HStack {
                    Text("Connect")
                    Spacer()
                    if working { ProgressView() }
                }
            }
            .disabled(working || server.isEmpty || code.count < 8)
            .accessibilityIdentifier("syncConnect")
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.subheadline)
            }
        }
    }

    private func connect() async {
        working = true
        error = nil
        sync.serverText = server
        do {
            try await sync.pair(code: code)
            code = ""
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
        working = false
    }

    // MARK: Paired

    @ViewBuilder private var pairedSections: some View {
        Section {
            LabeledContent("Server", value: URL(string: sync.serverText)?.host ?? sync.serverText)
            if let name = sync.deviceName { LabeledContent("This phone", value: name) }
        } header: {
            Text("Connected")
        }

        Section {
            statusRow
            TimelineView(.periodic(from: .now, by: 1)) { context in
                LabeledContent("Last sent") {
                    if let last = sync.lastSuccess {
                        Text(last.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
                    } else {
                        Text("Not yet")
                    }
                }
                .id(context.date)
            }
            LabeledContent("Waiting to send", value: "\(sync.pending)")
                .accessibilityIdentifier("syncPending")
            Button("Send now") { sync.syncNow() }
        } header: {
            Text("Status")
        } footer: {
            Text("With no signal, changes wait on the phone and go out automatically when you're back online.")
        }

        Section {
            Button("Disconnect", role: .destructive) { confirmDisconnect = true }
        }
        .confirmationDialog("Stop sending workouts to your coach?", isPresented: $confirmDisconnect,
                            titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) { sync.disconnect() }
        } message: {
            Text("Data already sent stays on the server. To reconnect you'll need a new code.")
        }
    }

    @ViewBuilder private var statusRow: some View {
        switch sync.status {
        case .idle, .off:
            Label(sync.pending == 0 ? "Up to date" : "Waiting", systemImage: "checkmark.circle.fill")
                .foregroundStyle(sync.pending == 0 ? Theme.done : .secondary)
        case .sending:
            Label("Sending…", systemImage: "arrow.up.circle")
                .foregroundStyle(Theme.accent)
        case .failed(let message):
            Label("Will retry: \(message)", systemImage: "wifi.exclamationmark")
                .foregroundStyle(.orange)
        case .needsPairing:
            Label("The server no longer accepts this phone. Disconnect and pair again.",
                  systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        }
    }
}

extension CoachSync {
    /// Toolbar glyph on Home: tells at a glance whether sets are getting out.
    var toolbarSymbol: String {
        guard isPaired else { return "person.badge.plus" }
        switch status {
        case .failed, .needsPairing: return "exclamationmark.icloud"
        case .sending: return "arrow.up.circle"
        default: return pending > 0 ? "icloud.and.arrow.up" : "checkmark.icloud"
        }
    }
}

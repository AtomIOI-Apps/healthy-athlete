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
            codeField
        } header: {
            Text("Connect")
        } footer: {
            Text("Every set, edit and finished workout is sent as you log it, so your coach can follow along. Only workouts started after you connect are sent. The code is single-use and comes from your server.")
        }

        Section {
            connectButton("Connect")
        }
    }

    private var codeField: some View {
        TextField("Pairing code", text: $code)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .font(.body.monospaced())
            .accessibilityIdentifier("syncCode")
    }

    @ViewBuilder private func connectButton(_ title: String) -> some View {
        Button {
            Task { await connect() }
        } label: {
            HStack {
                Text(title)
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

    private func connect() async {
        working = true
        error = nil
        if !sync.isPaired { sync.serverText = server }  // remember it even if the code is wrong
        do {
            try await sync.pair(code: code, server: server)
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

        if sync.status == .needsPairing {
            Section {
                codeField
                connectButton("Pair again")
            } header: {
                Text("Pair again")
            } footer: {
                Text("The server no longer accepts this phone. Enter a new code from your server. Unsent workouts and your Coach templates are kept.")
            }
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
            if sync.refused > 0 {
                problemRow("The server refused \(sync.refused) \(sync.refused == 1 ? "change" : "changes"). Everything else still goes out. \(sync.refusedReason ?? "")")
            }
            if sync.readFailed {
                problemRow("Couldn't read your workouts to send them. Will try again.")
            }
            if let error = sync.planError {
                problemRow("Couldn't check for a new Coach plan: \(error)")
            }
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
            Text((sync.pending + sync.refused > 0 ? "Changes that haven't been sent yet won't be. " : "")
                 + "Data already sent stays on the server. To reconnect you'll need a new code.")
        }
    }

    private func problemRow(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
            .font(.subheadline)
    }

    @ViewBuilder private var statusRow: some View {
        switch sync.status {
        case .idle, .off:
            let upToDate = sync.pending == 0 && sync.refused == 0 && !sync.readFailed
            Label(upToDate ? "Up to date" : "Waiting", systemImage: "checkmark.circle.fill")
                .foregroundStyle(upToDate ? Theme.done : .secondary)
        case .sending:
            Label("Sending…", systemImage: "arrow.up.circle")
                .foregroundStyle(Theme.accent)
        case .failed(let message):
            Label("Will retry: \(message)", systemImage: "wifi.exclamationmark")
                .foregroundStyle(.orange)
        case .needsPairing:
            Label("Not sending. Pair again to continue.",
                  systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        }
    }
}

extension CoachSync {
    /// Toolbar glyph on Home: tells at a glance whether sets are getting out.
    var toolbarSymbol: String {
        guard isPaired else { return "person.badge.plus" }
        if refused > 0 || readFailed { return "exclamationmark.icloud" }
        switch status {
        case .failed, .needsPairing: return "exclamationmark.icloud"
        case .sending: return "arrow.up.circle"
        default: return pending > 0 ? "icloud.and.arrow.up" : "checkmark.icloud"
        }
    }
}

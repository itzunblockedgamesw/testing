
import SwiftUI

struct Life360DebugView: View {
    @State private var watchdog = Life360Watchdog.shared
    @State private var tokenInput = ""
    @State private var authMessage: String?

    var body: some View {
        @Bindable var wd = watchdog

        Form {
            Section("Account") {
                SecureField("Life360 authentication token", text: $tokenInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button("Save token") {
                    let token = tokenInput.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )

                    guard !token.isEmpty else {
                        authMessage = "Enter a token first."
                        return
                    }

                    do {
                        try KeychainTokenStore.save(token)
                        tokenInput = token
                        authMessage = "Token saved securely on this device."
                    } catch {
                        authMessage = "Could not save token: \(error.localizedDescription)"
                    }
                }
                .disabled(
                    tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )

                Button("Clear saved token", role: .destructive) {
                    KeychainTokenStore.delete()
                    tokenInput = ""
                    authMessage = "Saved token cleared."
                    wd.stop()
                }

                if let authMessage {
                    Text(authMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Text(
                    "The token is stored in iOS Keychain. Only enter a token for an account you own or are authorized to access."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }

            Section("Account data") {
                Button("Load / refresh circles") {
                    Task {
                        await wd.pollOnce()
                    }
                }

                if !wd.circles.isEmpty {
                    Picker(
                        "Circle",
                        selection: Binding(
                            get: { wd.circleID ?? "" },
                            set: { wd.selectCircle($0) }
                        )
                    ) {
                        Text("Choose a circle").tag("")

                        ForEach(wd.circles) { circle in
                            Text(circle.name)
                                .tag(circle.id)
                        }
                    }
                    .onChange(of: wd.circleID) {
                        Task {
                            await wd.pollOnce()
                        }
                    }
                }

                if !wd.members.isEmpty {
                    Picker(
                        "Member to inspect",
                        selection: Binding(
                            get: { wd.selectedMemberID ?? "" },
                            set: {
                                wd.selectedMemberID = $0.isEmpty ? nil : $0
                            }
                        )
                    ) {
                        Text("Choose a member").tag("")

                        ForEach(wd.members) { member in
                            Text(
                                member.displayName.isEmpty
                                    ? member.id
                                    : member.displayName
                            )
                            .tag(member.id)
                        }
                    }
                } else if !wd.circles.isEmpty {
                    Text("No members loaded for this circle yet.")
                        .foregroundStyle(.secondary)
                }

                Button("Poll now") {
                    Task {
                        await wd.pollOnce()
                    }
                }

                Toggle(
                    "Automatic polling",
                    isOn: Binding(
                        get: { wd.isRunning },
                        set: { $0 ? wd.start() : wd.stop() }
                    )
                )

                Stepper(
                    "Interval: \(Int(wd.pollInterval)) seconds",
                    value: $wd.pollInterval,
                    in: 15...300,
                    step: 5
                )

                if let error = wd.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                if let lastPoll = wd.lastPoll {
                    LabeledContent(
                        "Last successful poll",
                        value: lastPoll.formatted(
                            date: .abbreviated,
                            time: .standard
                        )
                    )
                }
            }

            Section("Selected member") {
                if let member = wd.selectedMember {
                    Row(
                        label: "Name",
                        value: member.displayName.isEmpty
                            ? member.id
                            : member.displayName
                    )

                    Row(label: "Member ID", value: member.id)

                    Row(
                        label: "Latitude",
                        value: member.lat.map {
                            String(format: "%.6f", $0)
                        } ?? "—"
                    )

                    Row(
                        label: "Longitude",
                        value: member.lon.map {
                            String(format: "%.6f", $0)
                        } ?? "—"
                    )

                    Row(
                        label: "Backend speed (raw)",
                        value: member.location?.speed ?? "—"
                    )

                    Row(
                        label: "isDriving",
                        value: member.isDriving ? "true" : "false"
                    )

                    Row(
                        label: "User activity",
                        value: member.activity
                    )

                    Row(
                        label: "Moving status",
                        value: member.movingStatus
                    )

                    Row(
                        label: "Accuracy",
                        value: member.location?.accuracy ?? "—"
                    )

                    Row(
                        label: "Battery",
                        value: member.location?.battery ?? "—"
                    )

                    Row(
                        label: "Timestamp",
                        value: member.location?.timestamp ?? "—"
                    )
                } else {
                    Text(
                        "Choose a member above to view the data Life360 returned for that member."
                    )
                    .foregroundStyle(.secondary)
                }
            }

            Section {
                Text(
                    "This screen is an experimental, read-only diagnostic. It uses an unofficial Life360 endpoint and may stop working if Life360 changes its API or authentication. After you select a member, the map can display Life360's reported location as a green marker. Wayfare's device or simulated location remains blue. Polling is active while the app is in use; iOS does not guarantee continuous background polling."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Life360 Backend")
        .onAppear {
            tokenInput = KeychainTokenStore.load() ?? ""
        }
    }
}

private struct Row: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}

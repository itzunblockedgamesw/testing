import SwiftUI

struct Life360DebugView: View {
    @State private var watchdog = Life360Watchdog.shared
    @State private var diagnostics = Life360DiagnosticsStore.shared

    @State private var tokenInput = ""
    @State private var authMessage: String?

    var body: some View {
        @Bindable var wd = watchdog
        @Bindable var diag = diagnostics

        Form {
            Section("Life360 account") {
                SecureField(
                    "Life360 authentication token",
                    text: $tokenInput
                )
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
                        authMessage = "Token saved securely."
                    } catch {
                        authMessage = error.localizedDescription
                    }
                }
                .disabled(
                    tokenInput.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty
                )

                Button(
                    "Clear saved token",
                    role: .destructive
                ) {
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
            }

            Section("Circle and members") {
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
                        "Member",
                        selection: Binding(
                            get: {
                                wd.selectedMemberID ?? ""
                            },
                            set: {
                                wd.selectedMemberID =
                                    $0.isEmpty ? nil : $0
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
                        set: {
                            $0 ? wd.start() : wd.stop()
                        }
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

                    Row(
                        label: "Member ID",
                        value: member.id
                    )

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
                        label: "Speed",
                        value: member.location?.speed ?? "—"
                    )

                    Row(
                        label: "Driving",
                        value: member.isDriving ? "true" : "false"
                    )

                    Row(
                        label: "Activity",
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
                    Text("Choose a member to inspect.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Diagnostics") {
                HStack {
                    Text("Request log")
                    Spacer()

                    Button("Clear") {
                        diag.clear()
                    }
                    .font(.footnote)
                }

                if let updated = diag.lastUpdated {
                    Text(
                        "Updated: \(updated.formatted(
                            date: .omitted,
                            time: .standard
                        ))"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                if diag.messages.isEmpty {
                    Text("Press Poll now to run the test.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(
                        Array(diag.messages.enumerated()),
                        id: \.offset
                    ) { _, message in
                        Text(message)
                            .font(.system(
                                .footnote,
                                design: .monospaced
                            ))
                            .textSelection(.enabled)
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                    }

                    Button("Copy diagnostics") {
                        #if canImport(UIKit)
                        UIPasteboard.general.string =
                            diag.messages.joined(separator: "\n")
                        #endif
                    }
                }
            }

            Section("About") {
                Text(
                    "Experimental read-only Life360 diagnostics. " +
                    "The app checks member details and displays " +
                    "available location fields. This uses an " +
                    "unofficial endpoint that may change."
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
                .textSelection(.enabled)
        }
    }
}

// Views/Settings/TrustedDevicesSection.swift
// Mirage

import SwiftUI

/// The iPhones and iPads this Mac trusts; forgetting one makes it pair again.
struct TrustedDevicesSection: View {
    @Environment(HostViewModel.self) private var host

    var body: some View {
        Section("Paired devices") {
            if host.trustedDevices.isEmpty {
                Text("No devices yet.").foregroundStyle(Theme.textSecondary)
            }
            ForEach(host.trustedDevices) { device in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.name)
                        Text("Paired \(device.pairedAt.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Button("Forget") { host.forgetDevice(device.id) }
                }
            }
        }
    }
}

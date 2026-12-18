// Domain/Host/HostSystem.swift
// Mirage
//
// The Mac-specific pieces the host server needs: permissions, keeping the display awake, names and addresses.

#if os(macOS)
import AppKit
import ApplicationServices
import IOKit.ps
import IOKit.pwr_mgt
import MirageKit
import UserNotifications

/// Everything a host session uses, built once at launch.
struct HostServices {
    let identity: DeviceIdentity
    let hostName: String
    let macAddresses: [String]
    let displays: any DisplayProviderProtocol
    let clipboard: any ClipboardProtocol
    let permissions: any HostPermissionsProtocol
    let input: InputInjector
    let virtualDisplays: VirtualDisplayManager
    let power: PowerAssertion
    let curtain: Curtain
    let notifier: PairingNotifier
    let usesTestPattern: Bool

    static func live(displays: any DisplayProviderProtocol, permissions: any HostPermissionsProtocol) -> HostServices {
        HostServices(identity: KeychainIdentityStore().identity(), hostName: Host.current().localizedName ?? "Mac",
                     macAddresses: NetworkInterfaces.macAddresses(), displays: displays, clipboard: SystemClipboard(),
                     permissions: permissions, input: InputInjector(isDryRun: LaunchOptions.usesDryRunInput),
                     virtualDisplays: VirtualDisplayManager(), power: PowerAssertion(), curtain: Curtain(), notifier: PairingNotifier(),
                     usesTestPattern: LaunchOptions.usesTestPattern)
    }
}

final class SystemPermissions: HostPermissionsProtocol {
    func current() -> HostPermissions {
        HostPermissions(canCaptureScreen: CGPreflightScreenCaptureAccess(), canControlInput: AXIsProcessTrusted())
    }

    func requestScreenCapture() {
        // Asks once; after that only System Settings can grant it.
        if !CGRequestScreenCaptureAccess() {
            open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        }
    }

    func requestInputControl() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        }
    }

    private func open(_ url: String) {
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }
}

/// Keeps the display awake while a client watches it; an asleep display captures nothing.
final class PowerAssertion {
    private var assertion: IOPMAssertionID?

    func preventDisplaySleep(_ prevent: Bool) {
        if prevent, assertion == nil {
            var id = IOPMAssertionID(0)
            if IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                           "Mirage is streaming this Mac" as CFString, &id) == kIOReturnSuccess {
                assertion = id
            }
        } else if !prevent, let id = assertion {
            IOPMAssertionRelease(id)
            assertion = nil
        }
    }
}

/// Shows the code in a notification too, since the menu bar window may be closed when a device asks to pair.
final class PairingNotifier {
    private let identifier = "dev.houwert.mirage.pairing"

    func showPairing(_ request: PairingRequest) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = "Pair with \(request.deviceName)"
        content.body = "Enter \(request.code.description) on \(request.deviceName)."
        content.interruptionLevel = .timeSensitive
        let identifier = identifier
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
        }
    }

    func clear() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}

enum NetworkInterfaces {
    /// A Mac with an internal battery is a laptop.
    static var deviceKind: HostEndpoint.Kind {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return .desktop }
        let hasBattery = sources.contains { source in
            let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any]
            return description?[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
        }
        return hasBattery ? .laptop : .desktop
    }

    /// Hardware addresses of the Mac's Ethernet and Wi-Fi interfaces, for Wake-on-LAN.
    nonisolated static func macAddresses() -> [String] {
        var addresses: [String] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = pointer.pointee
            let name = String(cString: interface.ifa_name)
            guard name.hasPrefix("en"), let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK) else { continue }
            let bytes: [UInt8] = address.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { link in
                let dl = link.pointee
                guard dl.sdl_alen == 6 else { return [] }
                return withUnsafeBytes(of: link.pointee.sdl_data) { data in
                    Array(data[Int(dl.sdl_nlen)..<Int(dl.sdl_nlen) + 6])
                }
            }
            guard bytes.count == 6, bytes.contains(where: { $0 != 0 }) else { continue }
            addresses.append(bytes.map { String(format: "%02x", $0) }.joined(separator: ":"))
        }
        return Array(Set(addresses)).sorted()
    }
}
#endif

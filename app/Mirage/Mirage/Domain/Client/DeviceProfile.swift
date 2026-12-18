// Domain/Client/DeviceProfile.swift
// Mirage
//
// What the client tells the Mac about its screen, so streams and virtual displays match it exactly.

import Foundation
import MirageKit
import VideoToolbox
#if os(iOS)
import UIKit
#endif

enum DeviceProfile {
    static func current() -> ClientInfo {
        let codecs: [VideoPacket.Codec] = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC) ? [.hevc, .h264] : [.h264]
        #if os(iOS)
        let screen = UIScreen.main
        let size = screen.nativeBounds.size
        // Streams are landscape-first; the client rotates the box when it's held upright.
        return ClientInfo(deviceName: UIDevice.current.name, screenPixelWidth: Int(max(size.width, size.height)),
                          screenPixelHeight: Int(min(size.width, size.height)), screenScale: screen.nativeScale,
                          maxFramesPerSecond: screen.maximumFramesPerSecond, codecs: codecs)
        #else
        return ClientInfo(deviceName: Host.current().localizedName ?? "Mac", screenPixelWidth: 2560, screenPixelHeight: 1600,
                          screenScale: 2, maxFramesPerSecond: 60, codecs: codecs)
        #endif
    }
}

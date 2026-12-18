// Domain/UnimplementedHostConnection.swift
// Mirage

import Foundation
import MirageKit

/// Stands in for the network session until streaming is built; `-MirageMockHost YES` uses `MockHostConnection`.
final class UnimplementedHostConnection: HostConnectionProtocol {
    func pair(with host: HostEndpoint, code: String) async throws {
        throw ClientError.streamingUnavailable
    }

    func connect(to host: HostEndpoint) async throws -> [DisplayInfo] {
        throw ClientError.streamingUnavailable
    }

    func disconnect() {}
}

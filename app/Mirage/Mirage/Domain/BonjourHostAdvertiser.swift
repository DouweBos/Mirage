// Domain/BonjourHostAdvertiser.swift
// Mirage

import Foundation
import MirageKit
import Network

/// Advertises the Mac as `_mirage._tcp` under its computer name.
final class BonjourHostAdvertiser: HostAdvertiserProtocol {
    func advertise() -> AsyncStream<AdvertisingState> {
        AsyncStream { continuation in
            let listener: NWListener
            do {
                listener = try NWListener(using: .tcp)
            } catch {
                continuation.yield(.failed(error.localizedDescription))
                continuation.finish()
                return
            }
            listener.service = NWListener.Service(type: MirageService.bonjourType)
            listener.serviceRegistrationUpdateHandler = { change in
                if case let .add(endpoint) = change, case let .service(name, _, _, _) = endpoint {
                    continuation.yield(.advertising(name: name))
                }
            }
            listener.stateUpdateHandler = { state in
                if case let .failed(error) = state { continuation.yield(.failed(error.localizedDescription)) }
            }
            // Sessions arrive with the streaming work; until then the host only makes itself findable.
            listener.newConnectionHandler = { $0.cancel() }
            continuation.onTermination = { _ in listener.cancel() }
            continuation.yield(.starting)
            listener.start(queue: .main)
        }
    }
}

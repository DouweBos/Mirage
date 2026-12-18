// Domain/ClientError.swift
// Mirage

import Foundation

enum ClientError: LocalizedError {
    case streamingUnavailable

    var errorDescription: String? {
        switch self {
        case .streamingUnavailable:
            "Connecting to a Mac isn't built yet. Run with -MirageMockHost YES to try the flow."
        }
    }
}

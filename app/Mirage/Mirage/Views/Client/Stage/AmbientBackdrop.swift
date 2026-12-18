// Views/Client/Stage/AmbientBackdrop.swift
// Mirage
//
// The Mac's own screen, blurred into a glow behind the stream, so the edges around it aren't black bars.

import SwiftUI

struct AmbientBackdrop: View {
    let channel: UInt8?
    /// Keeps each picture as the Mac's snapshot for the host list; only the display being worked on should.
    var recordsSnapshot = false
    @Environment(ClientViewModel.self) private var client
    @State private var sampler = AmbientSampler()
    @State private var picture: CGImage?

    var body: some View {
        ZStack {
            GlowBackdrop(isAnimated: false)
            // Filling inside an overlay keeps a wide display's glow from widening the stage with it.
            Color.clear.overlay {
                if let picture {
                    Image(decorative: picture, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .scaleEffect(1.3)
                        .blur(radius: 60)
                        .saturation(1.25)
                        .opacity(0.9)
                        .transition(.opacity)
                }
            }
            // Keeps glass and its labels legible over a bright desktop.
            Theme.background.opacity(0.3)
        }
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task(id: channel) {
            let records = recordsSnapshot
            sampler.onFrame = { frame in
                withAnimation(.easeInOut(duration: 1.2)) { picture = frame.glow }
                if records { client.recordSnapshot(frame.snapshot) }
            }
            if let channel { client.attachAmbient(sampler, to: channel) } else { client.detachAmbient(sampler) }
        }
        .onDisappear { client.detachAmbient(sampler) }
    }
}

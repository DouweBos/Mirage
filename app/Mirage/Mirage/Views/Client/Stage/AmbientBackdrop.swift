// Views/Client/Stage/AmbientBackdrop.swift
// Mirage
//
// The Mac's own screen, blurred into a glow behind the stream, so the edges around it aren't black bars.

import SwiftUI

struct AmbientBackdrop: View {
    let channel: UInt8?
    @Environment(ClientViewModel.self) private var client
    @State private var sampler = AmbientSampler()
    @State private var picture: CGImage?

    var body: some View {
        ZStack {
            GlowBackdrop()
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
            // Keeps glass and its labels legible over a bright desktop.
            Theme.background.opacity(0.3)
        }
        .clipped()
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task(id: channel) {
            sampler.onImage = { image in
                withAnimation(.easeInOut(duration: 1.2)) { picture = image }
            }
            if let channel { client.attachAmbient(sampler, to: channel) } else { client.detachAmbient(sampler) }
        }
        .onDisappear { client.detachAmbient(sampler) }
    }
}

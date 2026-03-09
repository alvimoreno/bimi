//
//  AR.swift
//  bimi
//
//  Created by Alvi Moreno on 04/12/2025.
//

import SwiftUI
import ARKit
import SceneKit

/// Simple ARKit-based camera preview that uses DepthManager's ARSession.
struct ARCameraView: UIViewRepresentable {
    @ObservedObject var depthManager: DepthManager

    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView(frame: .zero)
        view.session = depthManager.session
        view.automaticallyUpdatesLighting = true
        view.scene = SCNScene()
        view.delegate = context.coordinator
        view.contentMode = .scaleAspectFill
        return view
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        // Nothing to update yet.
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator: NSObject, ARSCNViewDelegate { }
}

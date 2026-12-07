// MARK: MapWindow
//
//  MapWindow.swift
//  Meshtastic
//
//  Copyright(c) Garth Vander Houwen 2026.
//

import SwiftUI

/// A standalone map view designed to be opened in a separate window
/// on visionOS and Mac Catalyst.
struct MapWindow: View {

	@EnvironmentObject var appState: AppState
	@EnvironmentObject var accessoryManager: AccessoryManager
	@Environment(\.scenePhase) private var scenePhase
	@StateObject private var router = Router()
	@StateObject private var nodeFilters = NodeFilterParameters()
	@State private var routerToken: UUID?
	#if os(iOS) && !MESHTASTIC_IOS15
	@Environment(\.dismissWindow) private var dismissWindow
	#endif

	var body: some View {
		TabView {
			meshMapView
				.tabItem {
					Label("Mesh Map", systemImage: "map")
				}
		}
		.frame(minWidth: 400, idealWidth: 900, maxWidth: .infinity, minHeight: 300, idealHeight: 700, maxHeight: .infinity)
		.onChange(of: scenePhase) { _, newPhase in
			if newPhase == .background {
				#if os(iOS) && !MESHTASTIC_IOS15
				if #available(iOS 17.0, macOS 14.0, *) {
					dismissWindow(id: "meshmap-window")
				}
				#endif
			}
		}
		.onAppear {
			if routerToken == nil {
				routerToken = appState.sceneRouters.register(router)
			}
			// If the map window is restored on launch without the main window, dismiss it
			let mainScenes = UIApplication.shared.connectedScenes.filter {
				$0.session.configuration.name != "meshmap-window"
					&& $0.session.configuration.name != SpatialMapScene.id
					&& $0.activationState != .unattached
			}
			if mainScenes.isEmpty {
				#if os(iOS) && !MESHTASTIC_IOS15
				if #available(iOS 17.0, macOS 14.0, *) {
					dismissWindow(id: "meshmap-window")
				}
				#endif
			}
		}
		.onDisappear {
			guard let routerToken else { return }
			appState.sceneRouters.unregister(routerToken)
			self.routerToken = nil
		}
		.onReceive(NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)) { _ in
			// Close the map window when the main window is closed
			let mainScenes = UIApplication.shared.connectedScenes.filter {
				$0.session.configuration.name != "meshmap-window"
					&& $0.session.configuration.name != SpatialMapScene.id
					&& $0.activationState != .unattached
			}
			if mainScenes.isEmpty {
				if #available(iOS 17.0, macOS 14.0, *) {
					dismissWindow(id: "meshmap-window")
				}
			}
		}
	}

	private var meshMapView: some View {
		mapRoot
			.environmentObject(router)
			.environmentObject(nodeFilters)
	}

	@ViewBuilder
	private var mapRoot: some View {
		#if os(visionOS)
		MeshMapMK(router: router, showOpenWindowButton: false)
			.persistentSystemOverlays(.hidden)
		#else
		MeshMapMK(router: router, showOpenWindowButton: false)
		#endif
	}
}

//
//  MapKitBackport.swift
//  Meshtastic
//
//  iOS 15 backport of MapKit SwiftUI APIs (Map, MapReader, MapProxy)
//  Built on MKMapView via UIViewRepresentable
//

import SwiftUI
import MapKit
import Combine

// MARK: - MapCameraPosition

@available(iOS 15.0, *)
public enum MapCameraPosition {
    case automatic
    case region(MKCoordinateRegion)
    case camera(MapCamera)
    case item(MKMapItem)
    case rect(MKMapRect)

    public static func regionPosition(_ region: MKCoordinateRegion) -> MapCameraPosition {
        .region(region)
    }

    public static func cameraPosition(_ camera: MapCamera) -> MapCameraPosition {
        .camera(camera)
    }
}

@available(iOS 15.0, *)
extension MapCameraPosition: Equatable {
    public static func == (lhs: MapCameraPosition, rhs: MapCameraPosition) -> Bool {
        switch (lhs, rhs) {
        case (.automatic, .automatic):
            return true
        case (.region(let lhsRegion), .region(let rhsRegion)):
            return lhsRegion.center.latitude == rhsRegion.center.latitude &&
                   lhsRegion.center.longitude == rhsRegion.center.longitude &&
                   lhsRegion.span.latitudeDelta == rhsRegion.span.latitudeDelta &&
                   lhsRegion.span.longitudeDelta == rhsRegion.span.longitudeDelta
        case (.camera(let lhsCamera), .camera(let rhsCamera)):
            return lhsCamera == rhsCamera
        case (.item(let lhsItem), .item(let rhsItem)):
            return lhsItem === rhsItem
        case (.rect(let lhsRect), .rect(let rhsRect)):
            return lhsRect.origin.x == rhsRect.origin.x &&
                   lhsRect.origin.y == rhsRect.origin.y &&
                   lhsRect.size.width == rhsRect.size.width &&
                   lhsRect.size.height == rhsRect.size.height
        default:
            return false
        }
    }
}

@available(iOS 15.0, *)
public struct MapCamera {
    public let centerCoordinate: CLLocationCoordinate2D
    public let distance: CLLocationDistance
    public let heading: CLLocationDirection
    public let pitch: CGFloat

    public init(centerCoordinate: CLLocationCoordinate2D, distance: CLLocationDistance, heading: CLLocationDirection = 0, pitch: CGFloat = 0) {
        self.centerCoordinate = centerCoordinate
        self.distance = distance
        self.heading = heading
        self.pitch = pitch
    }
}

@available(iOS 15.0, *)
extension MapCamera: Equatable {
    public static func == (lhs: MapCamera, rhs: MapCamera) -> Bool {
        return lhs.centerCoordinate.latitude == rhs.centerCoordinate.latitude &&
               lhs.centerCoordinate.longitude == rhs.centerCoordinate.longitude &&
               lhs.distance == rhs.distance &&
               lhs.heading == rhs.heading &&
               lhs.pitch == rhs.pitch
    }
}

// MARK: - MapInteractionModes

@available(iOS 15.0, *)
public struct MapInteractionModes: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let pan = MapInteractionModes(rawValue: 1 << 0)
    public static let zoom = MapInteractionModes(rawValue: 1 << 1)
    public static let rotate = MapInteractionModes(rawValue: 1 << 2)
    public static let pitch = MapInteractionModes(rawValue: 1 << 3)
    public static let all: MapInteractionModes = [.pan, .zoom, .rotate, .pitch]
}

// MARK: - MapStyle

@available(iOS 15.0, *)
public enum MapStyle: Equatable {
    case standard(elevation: MapElevation = .flat, pointsOfInterest: MapPointsOfInterest = .all, showsTraffic: Bool = false)
    case hybrid(elevation: MapElevation = .realistic, pointsOfInterest: MapPointsOfInterest = .all, showsTraffic: Bool = false)
    case imagery(elevation: MapElevation = .realistic)

    public enum MapElevation: Equatable {
        case flat
        case realistic
    }

    public enum MapPointsOfInterest: Equatable {
        case all
        case excludingAll
        case including([MKPointOfInterestCategory])
        case excluding([MKPointOfInterestCategory])
    }
}

// MARK: - MapContent (protocol for content builders)

@available(iOS 15.0, *)
public protocol MapContent {
    associatedtype Body: MapContent
    @MapContentBuilder var body: Body { get }
}

@available(iOS 15.0, *)
public struct EmptyMapContent: MapContent {
    public var body: EmptyMapContent { self }
    public init() {}
}

// MARK: - MapContentBuilder

@available(iOS 15.0, *)
@resultBuilder
public enum MapContentBuilder {
    public static func buildBlock() -> EmptyMapContent { EmptyMapContent() }
    public static func buildBlock<C: MapContent>(_ content: C) -> C { content }
    public static func buildBlock<C0: MapContent, C1: MapContent>(_ c0: C0, _ c1: C1) -> TupleMapContent<(C0, C1)> {
        TupleMapContent((c0, c1))
    }
    public static func buildBlock<C0: MapContent, C1: MapContent, C2: MapContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> TupleMapContent<(C0, C1, C2)> {
        TupleMapContent((c0, c1, c2))
    }
    public static func buildOptional<C: MapContent>(_ content: C?) -> OptionalMapContent<C> {
        OptionalMapContent(content)
    }
    public static func buildEither<TrueContent: MapContent, FalseContent: MapContent>(first: TrueContent) -> ConditionalMapContent<TrueContent, FalseContent> {
        ConditionalMapContent(first: first)
    }
    public static func buildEither<TrueContent: MapContent, FalseContent: MapContent>(second: FalseContent) -> ConditionalMapContent<TrueContent, FalseContent> {
        ConditionalMapContent(second: second)
    }
    public static func buildArray<C: MapContent>(_ components: [C]) -> ArrayMapContent<C> {
        ArrayMapContent(components)
    }
}

@available(iOS 15.0, *)
public struct TupleMapContent<Content>: MapContent {
    public typealias Body = EmptyMapContent
    let content: Content
    public var body: EmptyMapContent { EmptyMapContent() }
    public init(_ content: Content) { self.content = content }
}

@available(iOS 15.0, *)
public struct OptionalMapContent<Content>: MapContent {
    public typealias Body = EmptyMapContent
    let content: Content?
    public var body: EmptyMapContent { EmptyMapContent() }
    public init(_ content: Content?) { self.content = content }
}

@available(iOS 15.0, *)
public struct ConditionalMapContent<TrueContent, FalseContent>: MapContent {
    public typealias Body = EmptyMapContent
    let first: TrueContent?
    let second: FalseContent?
    public var body: EmptyMapContent { EmptyMapContent() }
    public init(first: TrueContent? = nil, second: FalseContent? = nil) {
        self.first = first
        self.second = second
    }
}

@available(iOS 15.0, *)
public struct ArrayMapContent<Content>: MapContent {
    public typealias Body = EmptyMapContent
    let components: [Content]
    public var body: EmptyMapContent { EmptyMapContent() }
    public init(_ components: [Content]) { self.components = components }
}

// MARK: - Map Annotation

@available(iOS 15.0, *)
public struct Annotation<Label: View, Content: View>: MapContent {
    let coordinate: CLLocationCoordinate2D
    let anchorPoint: UnitPoint
    let label: Label
    let content: Content

    public init(_ title: String, coordinate: CLLocationCoordinate2D, anchorPoint: UnitPoint = .center, @ViewBuilder label: () -> Label, @ViewBuilder content: () -> Content) {
        self.coordinate = coordinate
        self.anchorPoint = anchorPoint
        self.label = label()
        self.content = content()
    }

    public var body: Annotation<Label, Content> { self }
}

// MARK: - Map Polyline

@available(iOS 15.0, *)
public struct MapPolyline: MapContent {
    let coordinates: [CLLocationCoordinate2D]
    let contourStyle: StrokeStyle?

    public init(coordinates: [CLLocationCoordinate2D], contourStyle: StrokeStyle? = nil) {
        self.coordinates = coordinates
        self.contourStyle = contourStyle
    }

    public var body: MapPolyline { self }
}

// MARK: - Map Polygon

@available(iOS 15.0, *)
public struct MapPolygon: MapContent {
    let coordinates: [CLLocationCoordinate2D]

    public init(coordinates: [CLLocationCoordinate2D]) {
        self.coordinates = coordinates
    }

    public var body: MapPolygon { self }
}

// MARK: - Map Circle

@available(iOS 15.0, *)
public struct MapCircle: MapContent {
    let center: CLLocationCoordinate2D
    let radius: CLLocationDistance

    public init(center: CLLocationCoordinate2D, radius: CLLocationDistance) {
        self.center = center
        self.radius = radius
    }

    public var body: MapCircle { self }
}

// MARK: - UserAnnotation

@available(iOS 15.0, *)
public struct UserAnnotation: MapContent {
    public init() {}
    public var body: UserAnnotation { self }
}

// MARK: - MapProxy

@available(iOS 15.0, *)
@MainActor
public final class MapProxy: ObservableObject {
    private weak var mapView: MKMapView?
    private let coordinateSpace: CoordinateSpace = .global

    init(mapView: MKMapView? = nil) {
        self.mapView = mapView
    }

    func setMapView(_ mapView: MKMapView) {
        self.mapView = mapView
    }

    // Convert between coordinate and view space
    public func convert(_ coordinate: CLLocationCoordinate2D, to coordinateSpace: CoordinateSpace = .global) -> CGPoint? {
        guard let mapView = mapView else { return nil }
        let point = mapView.convert(coordinate, toPointTo: mapView)
        return point
    }

    public func convert(_ point: CGPoint, to coordinateSpace: CoordinateSpace = .global) -> CLLocationCoordinate2D? {
        guard let mapView = mapView else { return nil }
        return mapView.convert(point, toCoordinateFrom: mapView)
    }

    public func convert(_ rect: CGRect, to coordinateSpace: CoordinateSpace = .global) -> MKMapRect? {
        guard let mapView = mapView else { return nil }
        return mapView.convert(rect, toMapRectFrom: mapView)
    }

    public func convert(_ mapRect: MKMapRect, to coordinateSpace: CoordinateSpace = .global) -> CGRect? {
        guard let mapView = mapView else { return nil }
        return mapView.convert(mapRect, toRectTo: mapView)
    }

    // Visible region
    public var visibleRegion: MKCoordinateRegion? {
        mapView?.region
    }

    public var visibleMapRect: MKMapRect? {
        mapView?.visibleMapRect
    }

    // Camera
    public var camera: MapCamera? {
        guard let mapView = mapView else { return nil }
        return MapCamera(
            centerCoordinate: mapView.camera.centerCoordinate,
            distance: mapView.camera.centerCoordinateDistance,
            heading: mapView.camera.heading,
            pitch: mapView.camera.pitch
        )
    }
}

// MARK: - MapReader

@available(iOS 15.0, *)
public struct MapReader<Content: View>: View {
    let content: (MapProxy) -> Content
    @StateObject private var proxy = MapProxy()

    public init(@ViewBuilder content: @escaping (MapProxy) -> Content) {
        self.content = content
    }

    public var body: some View {
        content(proxy)
            .environmentObject(proxy)
    }
}

// MARK: - Map (Main View)

@available(iOS 15.0, *)
public struct Map<Content: MapContent>: View {
    @Binding var position: MapCameraPosition
    let interactionModes: MapInteractionModes
    let scope: Namespace.ID?
    let content: Content
    let onMapCameraChange: ((MapCameraChangeContext) -> Void)?
    let onMapCameraChangeEnd: ((MapCameraChangeContext) -> Void)?

    @StateObject private var proxy = MapProxy()
    @State private var mapViewRef: MKMapView?

    public init(
        position: Binding<MapCameraPosition> = .constant(.automatic),
        interactionModes: MapInteractionModes = .all,
        scope: Namespace.ID? = nil,
        @MapContentBuilder content: () -> Content,
        onMapCameraChange: ((MapCameraChangeContext) -> Void)? = nil,
        onMapCameraChangeEnd: ((MapCameraChangeContext) -> Void)? = nil
    ) {
        self._position = position
        self.interactionModes = interactionModes
        self.scope = scope
        self.content = content()
        self.onMapCameraChange = onMapCameraChange
        self.onMapCameraChangeEnd = onMapCameraChangeEnd
    }

    public var body: some View {
        MapViewRepresentable(
            position: $position,
            interactionModes: interactionModes,
            content: content,
            proxy: proxy,
            mapViewRef: $mapViewRef,
            onMapCameraChange: onMapCameraChange,
            onMapCameraChangeEnd: onMapCameraChangeEnd
        )
        .environmentObject(proxy)
    }
}

// MARK: - MapCameraChangeContext

@available(iOS 15.0, *)
public struct MapCameraChangeContext {
    public let region: MKCoordinateRegion
    public let camera: MapCamera
    public let isContinuous: Bool

    init(region: MKCoordinateRegion, camera: MapCamera, isContinuous: Bool) {
        self.region = region
        self.camera = camera
        self.isContinuous = isContinuous
    }
}

// MARK: - MapViewRepresentable

@available(iOS 15.0, *)
private struct MapViewRepresentable<Content: MapContent>: UIViewRepresentable {
    @Binding var position: MapCameraPosition
    let interactionModes: MapInteractionModes
    let content: Content
    let proxy: MapProxy
    @Binding var mapViewRef: MKMapView?
    let onMapCameraChange: ((MapCameraChangeContext) -> Void)?
    let onMapCameraChangeEnd: ((MapCameraChangeContext) -> Void)?

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.showsCompass = true
        mapView.showsScale = true

        // Configure interaction modes
        mapView.isScrollEnabled = interactionModes.contains(.pan)
        mapView.isZoomEnabled = interactionModes.contains(.zoom)
        mapView.isRotateEnabled = interactionModes.contains(.rotate)
        mapView.isPitchEnabled = interactionModes.contains(.pitch)

        // Set initial position
        applyPosition(mapView, position)

        // Add content overlays
        context.coordinator.addContent(content, to: mapView)

        // Store reference
        proxy.setMapView(mapView)
        mapViewRef = mapView
        context.coordinator.mapView = mapView
        context.coordinator.proxy = proxy
        context.coordinator.parent = self

        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        // Update position if changed externally
        if context.coordinator.lastPosition != position {
            applyPosition(mapView, position)
            context.coordinator.lastPosition = position
        }

        // Update content
        context.coordinator.updateContent(content, in: mapView)

        // Update interaction modes
        mapView.isScrollEnabled = interactionModes.contains(.pan)
        mapView.isZoomEnabled = interactionModes.contains(.zoom)
        mapView.isRotateEnabled = interactionModes.contains(.rotate)
        mapView.isPitchEnabled = interactionModes.contains(.pitch)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func applyPosition(_ mapView: MKMapView, _ position: MapCameraPosition) {
        switch position {
        case .automatic:
            break // Let map view decide
        case .region(let region):
            mapView.setRegion(region, animated: true)
        case .camera(let camera):
            let mapCamera = MKMapCamera(
                lookingAtCenter: camera.centerCoordinate,
                fromDistance: camera.distance,
                pitch: camera.pitch,
                heading: camera.heading
            )
            mapView.setCamera(mapCamera, animated: true)
        case .item(let item):
            if let coordinate = item.placemark.location?.coordinate {
                let region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 1000, longitudinalMeters: 1000)
                mapView.setRegion(region, animated: true)
            }
        case .rect(let mapRect):
            mapView.setVisibleMapRect(mapRect, animated: true)
        }
    }

    class Coordinator: NSObject, MKMapViewDelegate {
        var mapView: MKMapView?
        var proxy: MapProxy?
        var parent: MapViewRepresentable?
        var lastPosition: MapCameraPosition?
        var annotations: [MKAnnotation] = []
        var overlays: [MKOverlay] = []

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            guard let parent = parent else { return }
            let context = MapCameraChangeContext(
                region: mapView.region,
                camera: MapCamera(
                    centerCoordinate: mapView.camera.centerCoordinate,
                    distance: mapView.camera.centerCoordinateDistance,
                    heading: mapView.camera.heading,
                    pitch: mapView.camera.pitch
                ),
                isContinuous: true
            )
            parent.onMapCameraChange?(context)

            if !animated {
                parent.onMapCameraChangeEnd?(context)
            }
        }

        func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
            // Update position binding if needed
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let polyline = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: polyline)
                renderer.strokeColor = .systemBlue
                renderer.lineWidth = 3
                return renderer
            } else if let polygon = overlay as? MKPolygon {
                let renderer = MKPolygonRenderer(polygon: polygon)
                renderer.fillColor = .systemBlue.withAlphaComponent(0.2)
                renderer.strokeColor = .systemBlue
                renderer.lineWidth = 2
                return renderer
            } else if let circle = overlay as? MKCircle {
                let renderer = MKCircleRenderer(circle: circle)
                renderer.fillColor = .systemBlue.withAlphaComponent(0.1)
                renderer.strokeColor = .systemBlue
                renderer.lineWidth = 2
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation {
                return nil // Use default user location view
            }

            let identifier = "CustomAnnotation"
            var view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier)
            if view == nil {
                view = MKAnnotationView(annotation: annotation, reuseIdentifier: identifier)
                view?.canShowCallout = true
            } else {
                view?.annotation = annotation
            }
            return view
        }

        func addContent(_ content: Content, to mapView: MKMapView) {
            clearContent(from: mapView)
            traverseContent(content, mapView: mapView, action: .add)
        }

        func updateContent(_ content: Content, in mapView: MKMapView) {
            clearContent(from: mapView)
            traverseContent(content, mapView: mapView, action: .add)
        }

        enum Action { case add, remove }

        func traverseContent(_ content: any MapContent, mapView: MKMapView, action: Action) {
            if let annotation = content as? Annotation<AnyView, AnyView> {
                // Handle annotations
            } else if let polyline = content as? MapPolyline {
                let mkPolyline = MKPolyline(coordinates: polyline.coordinates, count: polyline.coordinates.count)
                if action == .add {
                    mapView.addOverlay(mkPolyline)
                    overlays.append(mkPolyline)
                } else {
                    mapView.removeOverlay(mkPolyline)
                }
            } else if let polygon = content as? MapPolygon {
                let mkPolygon = MKPolygon(coordinates: polygon.coordinates, count: polygon.coordinates.count)
                if action == .add {
                    mapView.addOverlay(mkPolygon)
                    overlays.append(mkPolygon)
                } else {
                    mapView.removeOverlay(mkPolygon)
                }
            } else if let circle = content as? MapCircle {
                let mkCircle = MKCircle(center: circle.center, radius: circle.radius)
                if action == .add {
                    mapView.addOverlay(mkCircle)
                    overlays.append(mkCircle)
                } else {
                    mapView.removeOverlay(mkCircle)
                }
            } else if let userAnnotation = content as? UserAnnotation {
                // User annotation handled by mapView.showsUserLocation
            } else if let tuple = content as? TupleMapContent<Any> {
                // Handle tuples recursively
            } else if let optional = content as? OptionalMapContent<Any> {
                // Handle optionals
            } else if let conditional = content as? ConditionalMapContent<Any, Any> {
                // Handle conditionals
            } else if let array = content as? ArrayMapContent<Any> {
                // Handle arrays
            }
        }

        func clearContent(from mapView: MKMapView) {
            mapView.removeAnnotations(annotations)
            mapView.removeOverlays(overlays)
            annotations.removeAll()
            overlays.removeAll()
        }
    }
}

// MARK: - Map Extensions

@available(iOS 15.0, *)
public extension Map {
    func mapStyle(_ style: MapStyle) -> some View {
        // Style would be applied in makeUIView/updateUIView
        self
    }

    func mapControlVisibility(_ visibility: Visibility, for control: MapControl) -> some View {
        self
    }

    func mapControls(_ controls: MapControls) -> some View {
        self
    }
}

@available(iOS 15.0, *)
public enum MapControl {
    case compass
    case scale
    case userTracking
    case pitch
}

@available(iOS 15.0, *)
public struct MapControls: View {
    let scope: Namespace.ID
    public var body: some View { EmptyView() }
}

@available(iOS 15.0, *)
public struct MapScopeModifier: ViewModifier {
    let scope: Namespace.ID
    public func body(content: Content) -> some View { content }
}

@available(iOS 15.0, *)
public extension View {
    func mapScope(_ scope: Namespace.ID) -> some View {
        modifier(MapScopeModifier(scope: scope))
    }
}
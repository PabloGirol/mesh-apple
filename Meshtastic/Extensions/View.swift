//
//  View.swift
//  Meshtastic
//
//  Copyright(c) Garth Vander Houwen 8/14/24.
//

import SwiftUI

/// Version tuple for availability checks (iOS, macOS)
public typealias VersionTuple = (iOS: Int, macOS: Int)

#if os(iOS) && !targetEnvironment(macCatalyst) && MESHTASTIC_IOS15
// iOS 15 compatibility shim for the new onChange syntax (iOS 17+)
extension View {
	/// Backports the new `onChange(of:initial:_:)` syntax to iOS 15.
	/// On iOS 17+, uses the native implementation. On iOS 15, wraps the old `onChange(of:perform:)` with old value tracking.
	@ViewBuilder
	func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void) -> some View {
		if #available(iOS 17.0, *) {
			self.onChange(of: value, initial: initial) { old, new in action(old, new) }
		} else {
			// Use a custom modifier to track the old value on iOS 15
			modifier(_OnChangeModifier(value: value, initial: initial, action: action))
		}
	}
}

@available(iOS, introduced: 15.0, deprecated: 17.0, message: "Use native onChange instead")
private struct _OnChangeModifier<V: Equatable>: ViewModifier {
	let value: V
	let initial: Bool
	let action: (V, V) -> Void
	@State private var oldValue: V?

	func body(content: Content) -> some View {
		content
			.onChange(of: value) { newValue in
				let previous = oldValue ?? (initial ? value : newValue)
				action(previous, newValue)
				oldValue = newValue
			}
	}
}
#endif

extension View {
	func onFirstAppear(_ action: @escaping () -> Void) -> some View {
		modifier(FirstAppear(action: action))
	}

	/// A close button in the toolbar's cancel position, on every platform. A sheet can't be swiped
	/// away on Mac or Vision Pro, so each one needs a way out it can show. Apply it to the root view
	/// inside the sheet's `NavigationStack`; `action` replaces the plain dismiss when closing has
	/// to do something first.
	func sheetCloseButton(action: (() -> Void)? = nil) -> some View {
		modifier(SheetCloseButton(action: action))
	}
	
	@ViewBuilder func olderThanOS26( _ contentBuilder: (@escaping (Self) -> some View) ) -> some View {
		if #available(iOS 26.0, macOS 26.0, *) {
			self
		} else {
			contentBuilder(self)
		}
	}
	/// Conditionally applies `defaultScrollAnchor` only on iOS 18+.
	@ViewBuilder
	func defaultScrollAnchorBottomSizeChanges() -> some View {
		if #available(iOS 18, macOS 15, *) {
			self.defaultScrollAnchor(.bottom, for: .sizeChanges)
		} else {
			self
		}
	}

	@ViewBuilder func `if`<Content: View>(_ condition: @autoclosure () -> Bool, transform: (Self) -> Content) -> some View {
		if condition() {
			transform(self)
		} else {
			self
		}
	}

	/// Conditionally applies a modifier only when running on iOS 16+ (or macOS 13+).
	/// Use this instead of #if !MESHTASTIC_IOS15 guards for runtime-available APIs like
	/// presentationDetents, presentationDragIndicator, etc.
	@ViewBuilder
	func ifAvailable(_ version: VersionTuple, transform: (Self) -> some View) -> some View {
		if #available(iOS 16.0, macOS 13.0, *) {
			transform(self)
		} else {
			self
		}
	}
}

	/// Standard capsule-shaped prominent button styling.
	@ViewBuilder
	func capsuleButtonStyle() -> some View {
		self
			.padding(.horizontal)
			.buttonStyle(.borderedProminent)
			.tint(.accentFill)
	}

	@ViewBuilder
	func glassButtonStyle() -> some View {
		if #available(iOS 26.0, macOS 26.0, *) {
			glassButtonStyleOS26()
		} else {
			self
				.tint(Color(UIColor.secondarySystemBackground))
				.foregroundColor(.accentColor)
				.buttonStyle(.borderedProminent)
		}
	}

	@available(iOS 26.0, macOS 26.0, *)
	@ViewBuilder
	private func glassButtonStyleOS26() -> some View {
		#if os(visionOS)
		// Glass behind a label in the text color, like the map's control bar. A bordered button
		// here fills with its tint, so the map's buttons came out as solid pills.
		self.buttonStyle(VisionGlassButtonStyle())
		#else
		self.buttonStyle(.glass)
		#endif
	}

/// How a scroll dismisses the keyboard. Our own type because SwiftUI's `ScrollDismissesKeyboardMode`
/// doesn't exist on visionOS, where there is no on-screen keyboard to dismiss.
enum KeyboardScrollDismissal {
	case immediately, interactively
}

extension View {
	/// `.scrollDismissesKeyboard`, as a no-op on visionOS.
	func dismissesKeyboardOnScroll(_ mode: KeyboardScrollDismissal = .immediately) -> some View {
		#if os(visionOS)
		self
		#else
		self.scrollDismissesKeyboard(mode == .immediately ? .immediately : .interactively)
		#endif
	}
}

private struct FirstAppear: ViewModifier {
	let action: () -> Void

	// Use this to only fire your block one time
	@State private var hasAppeared = false

	func body(content: Content) -> some View {
		// And then, track it here
		content.onAppear {
			guard !hasAppeared else { return }
			hasAppeared = true
			action()
		}
	}
}

private struct SheetCloseButton: ViewModifier {
	@Environment(\.dismiss) private var dismiss
	@Environment(\.presentationHost) private var host
	let action: (() -> Void)?

	func body(content: Content) -> some View {
		// In a panel the "sheet" is a push and already has a back button.
		switch host {
		case .window: closeButton(content)
		case .panel: content
		}
	}

	private func closeButton(_ content: Content) -> some View {
		content.toolbar {
			ToolbarItem(placement: .cancellationAction) {
				Button {
					if let action { action() } else { dismiss() }
				} label: {
					Image(systemName: "xmark")
				}
				.accessibilityLabel(String(localized: "Close", comment: "VoiceOver: dismiss this sheet"))
			}
		}
	}
}

#if os(visionOS)
/// A round glass button for an icon, or a glass capsule around an icon and title.
private struct VisionGlassButtonStyle: ButtonStyle {
	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.font(.system(size: 20, weight: .medium))
			.foregroundStyle(.primary)
			.padding(12)
			.frame(minWidth: 48, minHeight: 48)
			.glassBackgroundEffect(in: Capsule())
			.contentShape(Capsule())
			.hoverEffect()
			.opacity(configuration.isPressed ? 0.5 : 1)
	}
}
#endif

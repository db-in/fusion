//
//  Created by Diney Bomfim on 11/27/26.
//

import Foundation
import Testing
#if os(iOS)
import UIKit
import SwiftUI
#endif
@testable import Fusion

// MARK: - Type -

extension FusionSuite {
	
	@Suite
	struct SwipeBackTests {
		
#if os(iOS)
		@MainActor
		private func makeNavigation(depth: Int) -> UINavigationController {
			let navigation = UINavigationController(rootViewController: UIViewController())
			(1..<max(depth, 1)).forEach { _ in navigation.pushViewController(UIViewController(), animated: false) }
			navigation.enableSwipeBack()
			return navigation
		}
		
		@MainActor
		private func waitUntil(_ condition: () -> Bool) {
			for _ in 0..<100 where !condition() {
				RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
			}
		}
		
		@MainActor
		private func shouldBegin(_ navigation: UINavigationController) -> Bool {
			guard let gesture = navigation.interactivePopGestureRecognizer else { return false }
			return gesture.delegate?.gestureRecognizerShouldBegin?(gesture) ?? false
		}
		
		@Test @MainActor
		func isSwipeBackEnabled_WithoutChanges_ShouldBeEnabled() {
			#expect(UIViewController().isSwipeBackEnabled)
		}
		
		@Test @MainActor
		func swipeBack_WithStackedScreens_ShouldBegin() {
			#expect(shouldBegin(makeNavigation(depth: 2)))
		}
		
		@Test @MainActor
		func swipeBack_WithTopScreenDisabled_ShouldNotBegin() {
			let navigation = makeNavigation(depth: 2)
			navigation.topViewController?.isSwipeBackEnabled = false
			
			#expect(!shouldBegin(navigation))
			
			navigation.topViewController?.isSwipeBackEnabled = true
			#expect(shouldBegin(navigation))
		}
		
		@Test @MainActor
		func swipeBack_WithOnlyCoveredScreenDisabled_ShouldBegin() {
			let navigation = makeNavigation(depth: 3)
			navigation.viewControllers[1].isSwipeBackEnabled = false
			
			#expect(shouldBegin(navigation))
		}
		
		@Test @MainActor
		func swipeBack_WithSingleScreen_ShouldNotBegin() {
			#expect(!shouldBegin(makeNavigation(depth: 1)))
		}
		
		@Test @MainActor
		func disableSwipeBack_OnAPushedSwiftUIScreen_ShouldFollowTheValueAndResetWhenLeaving() {
			let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
			let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow(frame: .init(x: 0, y: 0, width: 320, height: 640))
			let navigation = makeNavigation(depth: 1)
			window.rootViewController = navigation
			window.isHidden = false
			defer { window.isHidden = true }
			
			let host = UIHostingController(rootView: Color.clear.disableSwipeBack())
			navigation.pushViewController(host, animated: false)
			waitUntil { !host.isSwipeBackEnabled }
			#expect(!host.isSwipeBackEnabled)
			#expect(!shouldBegin(navigation))
			
			host.rootView = Color.clear.disableSwipeBack(false)
			waitUntil { host.isSwipeBackEnabled }
			#expect(host.isSwipeBackEnabled)
			#expect(shouldBegin(navigation))
			
			host.rootView = Color.clear.disableSwipeBack(true)
			waitUntil { !host.isSwipeBackEnabled }
			#expect(!host.isSwipeBackEnabled)
			
			navigation.popViewController(animated: false)
			waitUntil { host.isSwipeBackEnabled }
			#expect(host.viewIfLoaded?.window == nil)
			#expect(host.isSwipeBackEnabled)
		}
#endif
	}
}

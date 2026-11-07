//
// SceneDelegate.swift
//

import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

	var window: UIWindow?
	
	func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
		guard let _ = (scene as? UIWindowScene) else { return }
	}

	func sceneDidDisconnect(_ scene: UIScene) {
	}

	func sceneDidBecomeActive(_ scene: UIScene) {
		// フォルダ名が変更等されている場合のためにBookmarkDataを更新
		ShortcutApp.shared.updateBookmarkData()
	}

	func sceneWillResignActive(_ scene: UIScene) {
	}

	func sceneWillEnterForeground(_ scene: UIScene) {
		NotificationCenter.default.post(name: ShortcutApp.WillEnterForegroundNotification, object: self, userInfo: nil)
	}

	func sceneDidEnterBackground(_ scene: UIScene) {
		NotificationCenter.default.post(name: ShortcutApp.DidEnterBackgroundNotification, object: self, userInfo: nil)
	}
	
}


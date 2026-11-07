//
// ShortcutApp.swift
//

import UIKit

enum StartedType: Int {
	case none = 0 // 未実行
	case fromAppUI = 1 // AppのPlayボタンから実行中
	case fromAppIntent = 2 // AppIntentから実行中
}

// MVCのモデル
@MainActor class ShortcutApp {
	static let shared: ShortcutApp = ShortcutApp()
	
	// ユーザーデフォルトキー
	nonisolated static let BookmarkDataKey: String = "bookmarkData" // フォルダのBookmarkData
	
	// 通知
	static let WillEnterForegroundNotification: NSNotification.Name = NSNotification.Name(rawValue: "WillEnterForegroundNotification")
	static let DidEnterBackgroundNotification: NSNotification.Name = NSNotification.Name(rawValue: "DidEnterBackgroundNotification")
	static let UpdateUrlNotification: NSNotification.Name = NSNotification.Name(rawValue: "UpdateUrlNotification")
	static let UpdateContentNotification: NSNotification.Name = NSNotification.Name(rawValue: "UpdateContentNotification")
	
	var files: [URL] = []
	var url: URL! = nil { // updateBookmarkで更新あり
		didSet {
			if self.isStartAccessingSecurityScopedResource {
				oldValue.stopAccessingSecurityScopedResource()
			}
			
			self.isStartAccessingSecurityScopedResource = url.startAccessingSecurityScopedResource()
		}
	}
	var isStartAccessingSecurityScopedResource: Bool = false
	var backgroundTaskIdentifier: UIBackgroundTaskIdentifier = .invalid
	var startedType: StartedType = .none
	var needUpdateContent: Bool = false
	
	// インスタンス生成禁止
	private init() {
		//NSLog("[D]ShortcutApp:init")
		
		if let bookmarkData: Data = UserDefaults.standard.object(forKey: ShortcutApp.BookmarkDataKey) as? Data {
			do {
				var isStale: Bool = false
				
				let url: URL = try URL(resolvingBookmarkData: bookmarkData, options: [.withoutMounting, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
				
				self.url = url // Sandbox対応のurl
				// init内では、didSetは呼ばれないないので、ここでstartAccessingSecurityScopedResourceを実行
				self.isStartAccessingSecurityScopedResource = self.url.startAccessingSecurityScopedResource()
				
				// isStaleがtrueの場合のbookmarkData再作成は、updateBookmarkDataメソッドで行う
				
			} catch let error as NSError {
				NSLog("Error:%@[file=%@, line=%d]", error.localizedDescription, URL(withPath: #file).lastPathComponent, #line)
			}
		}
		
		// フォアーグランド移行、バックグランド移行検知開始
		NotificationCenter.default.addObserver(self, selector: #selector(willEnterForeground), name: ShortcutApp.WillEnterForegroundNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(didEnterBackground), name: ShortcutApp.DidEnterBackgroundNotification, object: nil)
	}
	
	deinit {
		if self.isStartAccessingSecurityScopedResource {
			self.url.stopAccessingSecurityScopedResource()
		}
	}
	
	func files(dir: URL) -> [URL] {
		var files: [URL] = []
		
		if let enumerator: FileManager.DirectoryEnumerator = FileManager.default.enumerator(at: self.url, includingPropertiesForKeys: nil) {
			
			for case let url as URL in enumerator {
				files.append(url)
			}
		}
		
		return files
	}
	
	@concurrent func listFiles(callback: (@Sendable (String, Int, Int) -> Void)) async throws -> [URL] {
		
		// 対象の件数を取得
		callback(String(localized: "Retrieving count…"), -1, -1)
		
		let files: [URL] = await self.files(dir: self.url)
		
		for i: Int in 0..<files.count {
			try Task.checkCancellation()
			
			try? await Task.sleep(nanoseconds: UInt64(3.0 * 1_000_000_000))

			// 処理状況を表示
			callback(String(localized: "Processing… ") + (i + 1).string(isComma: true) + "/" + files.count.string(isComma: true), i, files.count)
		}
		
		return files
	}
	
	func save(bookmarkData: Data) {
		UserDefaults.standard.set(bookmarkData, forKey: ShortcutApp.BookmarkDataKey)
	}
	
	func updateBookmarkData() {
		
		if let bookmarkData: Data = UserDefaults.standard.object(forKey: ShortcutApp.BookmarkDataKey) as? Data {
			do {
				var isStale: Bool = false
				
				let url: URL = try URL(resolvingBookmarkData: bookmarkData, options: [.withoutMounting, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
				//print(url.fullPath())
				
				if isStale {
					// BookmarkData再作成
					let isStartAccessingSecurity: Bool = url.startAccessingSecurityScopedResource()
					
					do {
						let bookmarkData: Data = try url.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil)
						
						self.url = url // Sandbox対応のurlに置き換え
						UserDefaults.standard.set(bookmarkData, forKey: ShortcutApp.BookmarkDataKey)
						
					} catch let error as NSError {
						NSLog("Error:%@[path=%@, file=%@, line=%d]", error.localizedDescription, url.fullPath(), URL(withPath: #file).lastPathComponent, #line)
					}
					
					if isStartAccessingSecurity {
						url.stopAccessingSecurityScopedResource()
					}
				}
				
				// iOSでは、フォルダ名変更等でもisStaleがtrueにならないので必ず通知
				self.url = url // Sandbox対応のurlに置き換え
				NotificationCenter.default.post(name: ShortcutApp.UpdateUrlNotification, object: self, userInfo: nil)
				
			} catch let error as NSError {
				NSLog("Error:%@[file=%@, line=%d]", error.localizedDescription, URL(withPath: #file).lastPathComponent, #line)
			}
		}
	}
	
}

private extension ShortcutApp {

	@objc func willEnterForeground(notification: Notification) {
		//NSLog("[D]ShortcutApp:willEnterForeground")
		
		// サスペンドしないようにマークされたBackgroundTaskを解除(バックグランド30秒以内にフォアグラウンドにした場合)
		// これをしないとendBackgroundTaskを呼べとのワーニングが出る
		if self.backgroundTaskIdentifier != .invalid {
			UIApplication.shared.endBackgroundTask(self.backgroundTaskIdentifier)
			self.backgroundTaskIdentifier = .invalid
		}
		
	}
	
	@objc func didEnterBackground(notification: Notification) {
		//NSLog("[D]ShortcutApp:didEnterBackground")
		
		// アプリがサスペンドをしないように処理継続のマークをする。
		// 30秒以上経過して、ExpirationHandlerが呼ばれなければ強制終了になる。
		self.backgroundTaskIdentifier = UIApplication.shared.beginBackgroundTask(withName: "BackgroundTask") {
			// このハンドラーは、約30秒後に呼び出される。
			NSLog("[I]Called BackgroundTask ExpirationHandler")
			
			if self.backgroundTaskIdentifier != .invalid {
				UIApplication.shared.endBackgroundTask(self.backgroundTaskIdentifier)
				self.backgroundTaskIdentifier = .invalid
			}
		}
		
		// expirationHandlerハンドラーが呼び出されるまでの時間を表示
		NSLog("[D]BackgroundTask time remaining:\(UIApplication.shared.backgroundTimeRemaining)s")
		
	}
	
}

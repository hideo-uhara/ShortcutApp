//
// Intents.swift
//

import AppIntents
import Foundation

@available(iOS 27.0, *)
struct ListFilesIntent: LongRunningIntent, CancellableIntent {
	static let title: LocalizedStringResource = "List files"
	static let description = IntentDescription("List of files.")
	static let supportedModes: IntentModes = .foreground(.dynamic)
	
	@MainActor
	func perform() async throws -> some IntentResult {
		let shortcutApp: ShortcutApp = ShortcutApp.shared
		
		shortcutApp.updateBookmarkData()
		
		do {
			if shortcutApp.url == nil {
				try await requestConfirmation(dialog: IntentDialog("Please select the folder."))
				// アプリをフォアグランドにする
				try await continueInForeground(nil, alwaysConfirm: false)
				return .result()
			}
			
			var isDirectory: ObjCBool = false
			
			if !FileManager.default.fileExists(atPath: shortcutApp.url.fullPath(), isDirectory: &isDirectory) || !isDirectory.boolValue {
				try await requestConfirmation(dialog: IntentDialog("The folder does not exist."))
				// アプリをフォアグランドにする
				try await continueInForeground(nil, alwaysConfirm: false)
				return .result()
			}
			
			if shortcutApp.startedType != .none { // 実行中かチェック
				try await requestConfirmation(dialog: IntentDialog("Already Started."))
				// アプリをフォアグランドにする
				try await continueInForeground(nil, alwaysConfirm: false)
				return .result()
			}
			
		}  catch {
			// requestConfirmationでキャンセルした時
			return .result()
		}
		
		shortcutApp.startedType = .fromAppIntent
		NotificationCenter.default.post(name: ShortcutApp.UpdateContentNotification, object: self, userInfo: nil)
		
		let result = try await performBackgroundTask { @Sendable in
			var files: [URL] = []
			
			do {
				files = try await shortcutApp.listFiles(callback: { (message, count, total) in
					if total != -1 { // totalとcountが有効になった時
						#if DEBUG
						print("\(count + 1)/\(total)")
						#endif
						
						progress.completedUnitCount = Int64(count) + 1
						progress.totalUnitCount = Int64(total)
					}
				})
				
			} catch {
				if Task.isCancelled {
					NSLog("Cancelled")
				} else {
					NSLog("Error:%@[file=%@, line=%d]", error.localizedDescription, URL(withPath: #file).lastPathComponent, #line)
				}
			}
			
			return files
			
		} onCancel: { reason in
			print(reason)
		}
		
		shortcutApp.files = result
		shortcutApp.startedType = .none
		shortcutApp.needUpdateContent = true
		NotificationCenter.default.post(name: ShortcutApp.UpdateContentNotification, object: self, userInfo: nil)
		
		return .result()
	}
	
}

@available(iOS 27.0, *)
struct ListFilesShortcut: AppShortcutsProvider {
	static var appShortcuts: [AppShortcut] {
		AppShortcut(
			intent: ListFilesIntent(),
			phrases: [
				"List of files with \(.applicationName)",
			],
			shortTitle: "List of files",
			systemImageName: "list.bullet")
	}
}


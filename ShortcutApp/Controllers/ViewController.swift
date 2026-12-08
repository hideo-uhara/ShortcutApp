//
// ViewController.swift
//

import UniformTypeIdentifiers
import UIKit

class ViewController: UIViewController {
	
	var UpdateUrlToken: NotificationCenter.ObservationToken! = nil
	var UpdateContentToken: NotificationCenter.ObservationToken! = nil

	@IBOutlet var statusLabel: UILabel!
	@IBOutlet var playButton: UIButton!
	@IBOutlet var folderLabel: UILabel!
	@IBOutlet var folderButton: UIButton!
	@IBOutlet var tableView: UITableView!
	
	override func viewDidLoad() {
		super.viewDidLoad()
		
		let navigationBarAppearance: UINavigationBarAppearance = UINavigationBarAppearance()
		
		navigationBarAppearance.configureWithTransparentBackground()
		self.navigationController?.navigationBar.standardAppearance = navigationBarAppearance
		self.navigationController?.navigationBar.scrollEdgeAppearance = navigationBarAppearance
		self.navigationController?.navigationBar.compactAppearance = navigationBarAppearance
		
		self.navigationController?.setNavigationBarHidden(false, animated: true)
		
		if #available(iOS 26.0, *) {
			self.playButton.configuration = .glass()
			self.playButton.configuration?.buttonSize = .medium
			self.playButton.setImage(UIImage(systemName: "play")?.withRenderingMode(.alwaysTemplate), for: .normal)
			
			self.folderButton.configuration = .glass()
			self.folderButton.configuration?.buttonSize = .medium
			self.folderButton.setImage(UIImage(systemName: "folder")?.withRenderingMode(.alwaysTemplate), for: .normal)
		}
		
		self.statusLabel.text = String(localized: "Waiting")
		self.updateFolderLabel()
		
		// フォルダ変更通知検知開始
		self.UpdateUrlToken = NotificationCenter.default.addObserver(for: UpdateUrlMessage.self) { [weak self] message in
			#if DEBUG
			NSLog("UpdateUrl")
			#endif
			
			guard let self = self else {
				return
			}
			
			self.updateFolderLabel()
		}
		
		// 画面更新通知検知開始
		self.UpdateContentToken = NotificationCenter.default.addObserver(for: UpdateContentMessage.self) { [weak self] message in
			#if DEBUG
			NSLog("UpdateContent")
			#endif
			
			guard let self = self else {
				return
			}
			
			// AppIntentの実行が終了するとneedUpdateContentがtrueになるので、UIのenableと画面更新
			if ShortcutApp.shared.needUpdateContent {
				ShortcutApp.shared.needUpdateContent = false
				
				self.statusLabel.text = String(localized: "Waiting")
				self.statusLabel.textColor = UIColor.label
				self.playButton.isEnabled = true
				self.folderButton.isEnabled = true
				
				// 内容更新
				self.tableView.reloadData()
			}
			
			// AppIntentからの実行中は、操作して欲しくないUIはdisable
			if ShortcutApp.shared.startedType == .fromAppIntent {
				
				self.statusLabel.text = String(localized: "Running from a shortcut")
				self.statusLabel.textColor = UIColor.systemRed
				self.playButton.isEnabled = false
				self.folderButton.isEnabled = false
			}
		}
		
		// 画面を更新(AppIntentで実行されてから画面がロードされる場合があるため)
		NotificationCenter.default.post(UpdateContentMessage(), subject: self)

	}
	
	func updateFolderLabel() {
		
		if ShortcutApp.shared.url != nil {
			self.folderLabel.text = FileManager.default.displayName(atPath: ShortcutApp.shared.url.fullPath())
		} else { // フォルダ未設定
			self.folderLabel.text = String(localized: "Not Set")
		}
	}
	
	@IBAction func playButtonAction(_ sender: Any) {
		
		if ShortcutApp.shared.url == nil {
			let alertController = UIAlertController(title: title, message: String(localized: "Not set folder."), preferredStyle: .alert)
			let defaultAction = UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default) { (action) in }
			
			alertController.addAction(defaultAction)
			self.present(alertController, animated: true, completion: nil)
			
			return
		}
		
		var isDirectory: ObjCBool = false
		
		if !FileManager.default.fileExists(atPath: ShortcutApp.shared.url.fullPath(), isDirectory: &isDirectory) || !isDirectory.boolValue {
			let alertController = UIAlertController(title: title, message: String(localized: "The folder does not exist."), preferredStyle: .alert)
			let defaultAction = UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default) { (action) in }
			
			alertController.addAction(defaultAction)
			self.present(alertController, animated: true, completion: nil)
			
			return
		}
		
		ShortcutApp.shared.startedType = .fromAppUI
		Task {
			self.view.isUserInteractionEnabled = false
			
			do {
				ShortcutApp.shared.files = try await ShortcutApp.shared.listFiles { (message, count, total) in // 非同期
					Task { @MainActor in
						self.statusLabel.text = String(message)
					}
				}
				
			} catch {
				if Task.isCancelled {
					NSLog("Cancelled")
				} else {
					NSLog("Error:%@[file=%@, line=%d]", error.localizedDescription, URL(withPath: #file).lastPathComponent, #line)
				}
			}
			
			self.view.isUserInteractionEnabled = true
			self.statusLabel.text = String(localized: "Waiting")
			self.tableView.reloadData()
			
			ShortcutApp.shared.startedType = .none
		}
	}
	
	@IBAction func folderButtonAction(_ sender: Any) {
		let pickerViewController: UIDocumentPickerViewController = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
		
		pickerViewController.delegate = self
		
		self.present(pickerViewController, animated: true, completion: nil)
	}
	
}

extension ViewController: UIDocumentPickerDelegate {
	
	func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
		
		if let url = urls.first, url.startAccessingSecurityScopedResource() {
			self.folderLabel.text = String(localized: "Folder:") + FileManager.default.displayName(atPath: url.fullPath())
			
			do {
				let bookmarkData: Data = try url.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil)
				
				ShortcutApp.shared.save(bookmarkData: bookmarkData)
				
			} catch let error as NSError {
				NSLog("Error:%@[path=%@, file=%@, line=%d]", error.localizedDescription, url.fullPath(), URL(withPath: #file).lastPathComponent, #line)
			}
			
			url.stopAccessingSecurityScopedResource()
			
			ShortcutApp.shared.url = url
		}
	}
	
}

extension ViewController: UITableViewDataSource {

	func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
		return ShortcutApp.shared.files.count
	}
	
	func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
		let url: URL = ShortcutApp.shared.files[indexPath.row]
		let tableViewcell: UITableViewCell = tableView.dequeueReusableCell(withIdentifier: "TableViewCell", for: indexPath) as UITableViewCell
		let fileNameLabel: UILabel = tableViewcell.viewWithTag(1) as! UILabel
		
		fileNameLabel.text = FileManager.default.displayName(atPath: url.fullPath())
		
		return tableViewcell
	}
}

extension ViewController: UITableViewDelegate {
	
	func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
		return 72.0
	}
	
	func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
	}
}


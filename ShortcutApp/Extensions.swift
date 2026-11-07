//
// Extensions.swift
//

import Foundation

nonisolated extension URL {
	
	init(withPath: String) {
		if #available(iOS 16.0, *) {
			self.init(filePath: withPath)
		} else {
			self.init(fileURLWithPath: withPath)
		}
	}
	
	func fullPath() -> String {
		if #available(iOS 16.0, *) {
			return self.path(percentEncoded: false)
		} else {
			return self.path
		}
	}
	
}

nonisolated extension Int {
	
	static let CommaFormatter: NumberFormatter = {
		let formatter = NumberFormatter()
		
		// カンマ区切り
		formatter.numberStyle = NumberFormatter.Style.decimal
		formatter.groupingSeparator = ","
		formatter.groupingSize = 3
		formatter.minimumFractionDigits = 0
		formatter.maximumFractionDigits = 0

		return formatter
	}()
	
	func string(isComma: Bool = false) -> String {
		
		if isComma {
			return Int.CommaFormatter.string(from: self as NSNumber)!
		} else {
			return String(self)
		}
	}
}

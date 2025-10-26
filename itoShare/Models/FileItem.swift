//
//  FileItem.swift
//  itoShare
//
//  Created by Quoc Vi on 24/10/25.
//

import Foundation
import SwiftUI

struct FileItem: Identifiable, Codable {
    let id = UUID()
    var name: String
    var size: Int64
    var type: String
    var date: Date
    var url: URL?
    
    var sizeString: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
    
    var icon: String {
        switch type.lowercased() {
        case "jpg", "jpeg", "png", "gif", "heic":
            return "photo"
        case "mp4", "mov", "avi":
            return "video"
        case "pdf":
            return "doc.text"
        case "doc", "docx":
            return "doc"
        case "xls", "xlsx":
            return "tablecells"
        case "zip", "rar":
            return "archivebox"
        case "mp3", "wav", "m4a":
            return "music.note"
        default:
            return "doc.fill"
        }
    }
    
    enum CodingKeys: String, CodingKey {
        case name, size, type, date
    }
}

struct ReceivedFile: Identifiable {
    let id = UUID()
    let fileItem: FileItem
    let fromPeer: String
    let data: Data
}

// MARK: - File Transfer Request
struct FileTransferRequest: Identifiable {
    let id = UUID()
    let fileName: String
    let fileSize: Int64
    let fileType: String
    let fromPeer: String
    let fromPeerID: String // Để reply
    
    var sizeString: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
}

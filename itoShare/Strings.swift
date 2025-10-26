//
//  Strings.swift
//  itoShare
//
//  Created by Quoc Vi on 24/10/25.
//

import Foundation

/// Quản lý tất cả các chuỗi văn bản hiển thị trên màn hình
/// Có thể dễ dàng thay đổi hoặc thêm đa ngôn ngữ sau này
struct Strings {
    
    // MARK: - Main View
    struct MainView {
        static let title = "itoShare"
        static let selectFileButton = "Chọn file để gửi cho %d người"
        static let sourceDialogTitle = "Chọn nguồn file"
        static let fromPhotos = "Từ Album Ảnh"
        static let fromFiles = "Từ Files"
        static let cancel = "Hủy"
    }
    
    // MARK: - File Request Alert
    struct FileRequest {
        static let title = "Yêu cầu nhận file"
        static let message = "%@ muốn gửi file:\n\n%@\n%@\n\nBạn có muốn nhận file này không?"
        static let accept = "Chấp nhận"
        static let reject = "Từ chối"
    }
    
    // MARK: - Status Header
    struct StatusHeader {
        static let connecting = "Đang kết nối"
        static let disconnected = "Đã ngắt"
    }
    
    // MARK: - Peers List
    struct PeersList {
        static let searching = "Đang tìm kiếm người dùng xung quanh..."
        static let ensureWifi = "Đảm bảo Bluetooth và WiFi đã bật"
        static let connected = "Đã kết nối"
        static let tabTitle = "Người dùng"
    }
    
    // MARK: - Received Files
    struct ReceivedFiles {
        static let tabTitle = "File nhận"
        static let empty = "Chưa có file nào"
        static let from = "Từ: %@"
        static let select = "Chọn"
        static let cancel = "Hủy"
        static let delete = "Xóa"
        static let deleteAll = "Xóa tất cả"
        static let deleteSelected = "Xóa đã chọn"
        static let deleteConfirmTitle = "Xác nhận xóa"
        static let deleteAllConfirmMessage = "Bạn có chắc chắn muốn xóa tất cả %d file đã nhận không?"
        static let deleteSelectedConfirmMessage = "Bạn có chắc chắn muốn xóa %d file đã chọn không?"
        static let selectedFiles = "Đã chọn %d file"
    }
    
    // MARK: - Helper Methods
    
    /// Format string với 1 tham số
    static func format(_ template: String, _ arg1: CVarArg) -> String {
        return String(format: template, arg1)
    }
    
    /// Format string với 2 tham số
    static func format(_ template: String, _ arg1: CVarArg, _ arg2: CVarArg) -> String {
        return String(format: template, arg1, arg2)
    }
    
    /// Format string với 3 tham số
    static func format(_ template: String, _ arg1: CVarArg, _ arg2: CVarArg, _ arg3: CVarArg) -> String {
        return String(format: template, arg1, arg2, arg3)
    }
}

//
//  SettingsView.swift
//  itoShare
//
//  Created by Quoc Vi on 25/10/25.
//

import SwiftUI

struct SettingsView: View {
    @ObservedObject var multipeerManager: MultipeerManager
    @State private var editingName: String = ""
    @State private var isEditingName = false
    @Environment(\.dismiss) var dismiss
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    private var isIPad: Bool {
        horizontalSizeClass == .regular
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Thông tin thiết bị")) {
                    if isEditingName {
                        HStack {
                            TextField("Tên thiết bị", text: $editingName)
                                .font(isIPad ? .body : .subheadline)
                            
                            Button("Lưu") {
                                if !editingName.trimmingCharacters(in: .whitespaces).isEmpty {
                                    multipeerManager.deviceName = editingName
                                }
                                isEditingName = false
                            }
                            .font(isIPad ? .body : .subheadline)
                            .foregroundColor(.blue)
                        }
                    } else {
                        HStack {
                            Text("Tên thiết bị")
                                .font(isIPad ? .body : .subheadline)
                            Spacer()
                            Text(multipeerManager.deviceName)
                                .foregroundColor(.secondary)
                                .font(isIPad ? .body : .subheadline)
                            Button(action: {
                                editingName = multipeerManager.deviceName
                                isEditingName = true
                            }) {
                                Image(systemName: "pencil")
                                    .foregroundColor(.blue)
                                    .font(isIPad ? .body : .subheadline)
                            }
                        }
                    }
                }
                
                Section(header: Text("Kết nối")) {
                    HStack {
                        Text("Trạng thái")
                            .font(isIPad ? .body : .subheadline)
                        Spacer()
                        HStack(spacing: 6) {
                            Circle()
                                .fill(multipeerManager.isAdvertising ? Color.green : Color.gray)
                                .frame(width: isIPad ? 10 : 8, height: isIPad ? 10 : 8)
                            Text(multipeerManager.isAdvertising ? "Đang kết nối" : "Đã ngắt")
                                .foregroundColor(.secondary)
                                .font(isIPad ? .body : .caption)
                        }
                    }
                    
                    HStack {
                        Text("Thiết bị đã kết nối")
                            .font(isIPad ? .body : .subheadline)
                        Spacer()
                        Text("\(multipeerManager.connectedPeers.count)")
                            .foregroundColor(.secondary)
                            .font(isIPad ? .body : .subheadline)
                    }
                }
                
                Section(header: Text("Hướng dẫn")) {
                    VStack(alignment: .leading, spacing: isIPad ? 12 : 8) {
                        Text("• Bật Bluetooth và WiFi để kết nối với thiết bị khác")
                            .font(isIPad ? .body : .caption)
                            .foregroundColor(.secondary)
                        Text("• Thiết bị khác phải cài đặt itoShare và bật chia sẻ")
                            .font(isIPad ? .body : .caption)
                            .foregroundColor(.secondary)
                        Text("• Chọn thiết bị từ danh sách và gửi file")
                            .font(isIPad ? .body : .caption)
                            .foregroundColor(.secondary)
                        Text("• Tên thiết bị giúp người khác nhận diện bạn dễ dàng hơn")
                            .font(isIPad ? .body : .caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, isIPad ? 8 : 4)
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") {
                        dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

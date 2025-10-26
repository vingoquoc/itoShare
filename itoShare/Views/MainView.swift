//
//  MainView.swift
//  itoShare
//
//  Created by Quoc Vi on 24/10/25.
//

import SwiftUI
import UniformTypeIdentifiers
import PhotosUI

struct MainView: View {
    @StateObject private var multipeerManager = MultipeerManager()
    @State private var showFilePicker = false
    @State private var showPhotoPicker = false
    @State private var showSourceSelector = false
    @State private var selectedPeerIDs: Set<String> = []
    @State private var showReceivedFiles = false
    @State private var selectedTab = 0
    @State private var showFileRequestAlert = false
    @State private var currentFileRequest: FileTransferRequest?
    @State private var showSettings = false
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass
    
    // Xác định xem có phải iPad hay không
    private var isIPad: Bool {
        horizontalSizeClass == .regular && verticalSizeClass == .regular
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                    // Header với trạng thái kết nối
                    StatusHeaderView(
                        isSharing: multipeerManager.isAdvertising,
                        connectedCount: multipeerManager.connectedPeers.count
                    )
                    
                    TabView(selection: $selectedTab) {
                        // Tab 1: Danh sách người dùng xung quanh
                        PeersListView(
                            connectedPeers: multipeerManager.connectedPeers,
                            selectedPeerIDs: $selectedPeerIDs
                        )
                        .tabItem {
                            Label("Người dùng", systemImage: "person.3.fill")
                        }
                        .tag(0)
                        
                        // Tab 2: File đã nhận
                        ReceivedFilesView(receivedFiles: multipeerManager.receivedFiles, multipeerManager: multipeerManager)
                            .tabItem {
                                Label("File nhận", systemImage: "tray.and.arrow.down.fill")
                            }
                            .badge(multipeerManager.receivedFiles.count)
                            .tag(1)
                        
//                        NavigationView {
//                            ReceivedFilesView(receivedFiles: multipeerManager.receivedFiles, multipeerManager: multipeerManager)
//                                .navigationTitle("File nhận")
//                                .navigationBarTitleDisplayMode(.inline)
//                        }
//                        .tabItem {
//                            Label("File nhận", systemImage: "tray.and.arrow.down.fill")
//                        }
//                        .badge(multipeerManager.receivedFiles.count)
//                        .tag(1)
                    }
                    
                    // Nút chọn file để gửi
                    if !selectedPeerIDs.isEmpty {
                        let validSelectedCount = multipeerManager.connectedPeers.filter { selectedPeerIDs.contains($0.id) }.count
                        
                        Button(action: {
                            showSourceSelector = true
                        }) {
                            HStack(spacing: isIPad ? 12 : 8) {
                                Image(systemName: "paperclip")
                                    .font(isIPad ? .title3 : .body)
                                Text(Strings.format(Strings.MainView.selectFileButton, validSelectedCount))
                                    .font(isIPad ? .title3 : .body)
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: isIPad ? 600 : .infinity)
                            .padding(isIPad ? 20 : 16)
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(isIPad ? 16 : 12)
                            .padding(.horizontal, isIPad ? 32 : 16)
                            .padding(.vertical, isIPad ? 20 : 12)
                        }
                        .confirmationDialog(Strings.MainView.sourceDialogTitle, isPresented: $showSourceSelector) {
                            Button(Strings.MainView.fromPhotos) {
                                showPhotoPicker = true
                            }
                            Button(Strings.MainView.fromFiles) {
                                showFilePicker = true
                            }
                            Button(Strings.MainView.cancel, role: .cancel) {}
                        }
                    }
                }
                .navigationTitle(multipeerManager.deviceName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(action: {
                            showSettings = true
                        }) {
                            Image(systemName: "gearshape")
                                .foregroundColor(.blue)
                        }
                    }
                    
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button(action: {
                            // Reset kết nối: ngắt tất cả và kết nối lại
                            multipeerManager.resetConnection()
                        }) {
                            Image(systemName: "arrow.clockwise")
                                .foregroundColor(.blue)
                        }
                    }
                }
                .sheet(isPresented: $showFilePicker) {
                    DocumentPicker(selectedPeerIDs: selectedPeerIDs, multipeerManager: multipeerManager)
                }
                .sheet(isPresented: $showPhotoPicker) {
                    PhotoPicker(selectedPeerIDs: selectedPeerIDs, multipeerManager: multipeerManager)
                }
                .sheet(isPresented: $showSettings) {
                    SettingsView(multipeerManager: multipeerManager)
                }
                .onAppear {
                    multipeerManager.startSharing()
                }
                .onChange(of: multipeerManager.pendingFileRequests.count) { _ in
                    // Khi có file request mới, hiển thị alert
                    if let request = multipeerManager.pendingFileRequests.last {
                        currentFileRequest = request
                        showFileRequestAlert = true
                    }
                }
                .alert(isPresented: $showFileRequestAlert) {
                    Alert(
                        title: Text(Strings.FileRequest.title),
                        message: Text(Strings.format(
                            Strings.FileRequest.message,
                            currentFileRequest?.fromPeer ?? "",
                            currentFileRequest?.fileName ?? "",
                            currentFileRequest?.sizeString ?? ""
                        )),
                        primaryButton: .default(Text(Strings.FileRequest.accept)) {
                            if let request = currentFileRequest {
                                multipeerManager.respondToFileRequest(request, accept: true)
                            }
                        },
                        secondaryButton: .cancel(Text(Strings.FileRequest.reject)) {
                            if let request = currentFileRequest {
                                multipeerManager.respondToFileRequest(request, accept: false)
                            }
                        }
                    )
                }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

// MARK: - Status Header View
struct StatusHeaderView: View {
    let isSharing: Bool
    let connectedCount: Int
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    private var isIPad: Bool {
        horizontalSizeClass == .regular
    }
    
    var body: some View {
        HStack(spacing: isIPad ? 16 : 8) {
            Circle()
                .fill(isSharing ? Color.green : Color.gray)
                .frame(width: isIPad ? 12 : 10, height: isIPad ? 12 : 10)
            
            Text(isSharing ? Strings.StatusHeader.connecting : Strings.StatusHeader.disconnected)
                .font(isIPad ? .body : .subheadline)
            
            Spacer()
            
            HStack(spacing: isIPad ? 8 : 4) {
                Image(systemName: "person.2.fill")
                    .font(isIPad ? .body : .caption)
                Text("\(connectedCount)")
                    .font(isIPad ? .body : .subheadline)
                    .fontWeight(.semibold)
            }
        }
        .padding(.horizontal, isIPad ? 24 : 16)
        .padding(.vertical, isIPad ? 12 : 8)
        .background(Color(.systemGray6))
    }
}

// MARK: - Peers List View
struct PeersListView: View {
    let connectedPeers: [PeerUser]
    @Binding var selectedPeerIDs: Set<String>
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    private var isIPad: Bool {
        horizontalSizeClass == .regular
    }
    
    var body: some View {
        List {
            if connectedPeers.isEmpty {
                VStack(spacing: isIPad ? 24 : 16) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: isIPad ? 80 : 60))
                        .foregroundColor(.gray)
                    Text(Strings.PeersList.searching)
                        .font(isIPad ? .title3 : .headline)
                        .foregroundColor(.gray)
                    Text(Strings.PeersList.ensureWifi)
                        .font(isIPad ? .body : .caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(isIPad ? 40 : 20)
                .listRowBackground(Color.clear)
            } else {
                ForEach(connectedPeers) { peer in
                    PeerRowView(
                        peer: peer,
                        isSelected: selectedPeerIDs.contains(peer.id)
                    )
                    .id("\(peer.id)-\(peer.displayName)")
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if selectedPeerIDs.contains(peer.id) {
                            selectedPeerIDs.remove(peer.id)
                        } else {
                            selectedPeerIDs.insert(peer.id)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
    }
}

// MARK: - Peer Row View
struct PeerRowView: View {
    @ObservedObject var peer: PeerUser
    let isSelected: Bool
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    private var isIPad: Bool {
        horizontalSizeClass == .regular
    }
    
    var body: some View {
        HStack(spacing: isIPad ? 20 : 12) {
            // Avatar
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.2))
                    .frame(width: isIPad ? 64 : 50, height: isIPad ? 64 : 50)
                
                Text(String(peer.displayName.prefix(1)))
                    .font(isIPad ? .title : .title2)
                    .fontWeight(.bold)
                    .foregroundColor(.blue)
            }
            
            VStack(alignment: .leading, spacing: isIPad ? 6 : 4) {
                Text(peer.displayName)
                    .font(isIPad ? .title3 : .headline)
                
                HStack(spacing: isIPad ? 6 : 4) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: isIPad ? 10 : 8, height: isIPad ? 10 : 8)
                    Text(Strings.PeersList.connected)
                        .font(isIPad ? .body : .caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.blue)
                    .font(isIPad ? .title : .title2)
            } else {
                Image(systemName: "circle")
                    .foregroundColor(.gray)
                    .font(isIPad ? .title : .title2)
            }
        }
        .padding(.vertical, isIPad ? 12 : 8)
        .padding(.horizontal, isIPad ? 8 : 0)
    }
}

// MARK: - Received Files View
struct ReceivedFilesView: View {
    let receivedFiles: [ReceivedFile]
    @ObservedObject var multipeerManager: MultipeerManager
    
    // MARK: - Selection Mode (DISABLED)
    // @State private var isSelectionMode = false
    // @State private var selectedFiles: Set<UUID> = []
    // @State private var showDeleteAlert = false
    // @State private var deleteAction: (() -> Void)?
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    private var isIPad: Bool {
        horizontalSizeClass == .regular
    }
    
    private var sortedReceivedFiles: [ReceivedFile] {
        receivedFiles.sorted(by: { $0.fileItem.receivedDate > $1.fileItem.receivedDate })
    }
    
    var body: some View {
        List {
                if receivedFiles.isEmpty {
                    VStack(spacing: isIPad ? 24 : 16) {
                        Image(systemName: "tray")
                            .font(.system(size: isIPad ? 80 : 60))
                            .foregroundColor(.gray)
                        Text(Strings.ReceivedFiles.empty)
                            .font(isIPad ? .title3 : .headline)
                            .foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(isIPad ? 40 : 20)
                    .listRowBackground(Color.clear)
                } else {
                    // MARK: - Selection Mode Banner (DISABLED)
                    /*
                    // Hiển thị thông báo selection mode
                    if isSelectionMode {
                        VStack(spacing: 4) {
                            HStack {
                                Image(systemName: "checkmark.circle")
                                    .foregroundColor(.blue)
                                Text("Chế độ chọn file")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundColor(.blue)
                                Spacer()
                            }
                            
                            if !selectedFiles.isEmpty {
                                HStack {
                                    Text(Strings.format(Strings.ReceivedFiles.selectedFiles, selectedFiles.count))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                            } else {
                                HStack {
                                    Text("Chọn các file bạn muốn xóa")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .background(Color.blue.opacity(0.05))
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                    */
                    
                    // Danh sách file
                    ForEach(sortedReceivedFiles) { receivedFile in
                        ReceivedFileRowView(
                            receivedFile: receivedFile,
                            isSelectionMode: false, // isSelectionMode,
                            isSelected: false, // selectedFiles.contains(receivedFile.id),
                            multipeerManager: multipeerManager,
                            onSelectionChanged: { _ in } // Selection disabled
                            /*
                            onSelectionChanged: { isSelected in
                                if isSelected {
                                    selectedFiles.insert(receivedFile.id)
                                } else {
                                    selectedFiles.remove(receivedFile.id)
                                }
                            }
                            */
                        )
                        // MARK: - Swipe to Delete (Individual File Only)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                multipeerManager.deleteReceivedFiles([receivedFile])
                            } label: {
                                Label("Xóa", systemImage: "trash")
                            }
                        }
                    }
                }
        }
        .listStyle(.plain)
        // MARK: - Toolbar with Selection/Delete Menu (DISABLED)
        /*
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if !receivedFiles.isEmpty {
                    if isSelectionMode {
                        // Nút Cancel và Delete trong selection mode
                        Button(Strings.ReceivedFiles.cancel) {
                            exitSelectionMode()
                        }
                        
                        if !selectedFiles.isEmpty {
                            Button(Strings.ReceivedFiles.deleteSelected) {
                                showDeleteSelectedAlert()
                            }
                            .foregroundColor(.red)
                        }
                    } else {
                        // Menu với các tùy chọn delete
                        Menu {
                            Button {
                                enterSelectionMode()
                            } label: {
                                Label("Chọn file", systemImage: "checkmark.circle")
                            }
                            
                            Divider()
                            
                            Button(role: .destructive) {
                                showDeleteAllAlert()
                            } label: {
                                Label("Xóa tất cả", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle.fill")
                                .font(.title2)
                                .foregroundColor(.blue)
                        }
                    }
                }
            }
        }
        */
        // MARK: - Delete Alert (DISABLED)
        /*
        .alert(isPresented: $showDeleteAlert) {
            Alert(
                title: Text(Strings.ReceivedFiles.deleteConfirmTitle),
                message: Text(getDeleteMessage()),
                primaryButton: .destructive(Text(Strings.ReceivedFiles.delete)) {
                    deleteAction?()
                },
                secondaryButton: .cancel()
            )
        }
        */
        // MARK: - Selection Mode onChange (DISABLED)
        /*
        .onChange(of: receivedFiles.count) { _ in
            // Exit selection mode nếu không còn file nào
            if receivedFiles.isEmpty {
                exitSelectionMode()
            }
        }
        */
    }
    
    // MARK: - Selection Mode Functions (DISABLED)
    /*
    private func enterSelectionMode() {
        isSelectionMode = true
        selectedFiles.removeAll()
    }
    
    private func exitSelectionMode() {
        isSelectionMode = false
        selectedFiles.removeAll()
    }
    
    private func showDeleteSelectedAlert() {
        deleteAction = {
            let filesToDelete = receivedFiles.filter { selectedFiles.contains($0.id) }
            multipeerManager.deleteReceivedFiles(filesToDelete)
            exitSelectionMode()
        }
        showDeleteAlert = true
    }
    
    private func showDeleteAllAlert() {
        deleteAction = {
            multipeerManager.deleteAllReceivedFiles()
        }
        showDeleteAlert = true
    }
    
    private func getDeleteMessage() -> String {
        if selectedFiles.isEmpty {
            return Strings.format(Strings.ReceivedFiles.deleteAllConfirmMessage, receivedFiles.count)
        } else {
            return Strings.format(Strings.ReceivedFiles.deleteSelectedConfirmMessage, selectedFiles.count)
        }
    }
    */
}

// MARK: - Received File Row View
struct ReceivedFileRowView: View {
    let receivedFile: ReceivedFile
    let isSelectionMode: Bool
    let isSelected: Bool
    let multipeerManager: MultipeerManager
    let onSelectionChanged: (Bool) -> Void
    
    @State private var showShareSheet = false
    
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    
    private var isIPad: Bool {
        horizontalSizeClass == .regular
    }
    
    var body: some View {
        HStack(spacing: isIPad ? 20 : 12) {
            // Selection checkbox (chỉ hiển thị khi ở selection mode)
            if isSelectionMode {
                Button(action: {
                    onSelectionChanged(!isSelected)
                }) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(isIPad ? .title2 : .title3)
                        .foregroundColor(isSelected ? .blue : .gray)
                }
                .buttonStyle(PlainButtonStyle())
            }
            
            // Icon
            ZStack {
                RoundedRectangle(cornerRadius: isIPad ? 12 : 8)
                    .fill(Color.blue.opacity(0.1))
                    .frame(width: isIPad ? 64 : 50, height: isIPad ? 64 : 50)
                
                Image(systemName: receivedFile.fileItem.icon)
                    .font(isIPad ? .title : .title2)
                    .foregroundColor(.blue)
            }
            
            VStack(alignment: .leading, spacing: isIPad ? 6 : 4) {
                Text(receivedFile.fileItem.name)
                    .font(isIPad ? .body : .subheadline)
                    .fontWeight(.medium)
                    .lineLimit(2)
                
                Text(Strings.format(Strings.ReceivedFiles.from, receivedFile.fromPeer))
                    .font(isIPad ? .body : .caption)
                    .foregroundColor(.secondary)
                
                HStack(spacing: 8) {
                    Text(receivedFile.fileItem.sizeString)
                        .font(isIPad ? .body : .caption)
                        .foregroundColor(.secondary)
                    
                    Text("•")
                        .font(isIPad ? .body : .caption)
                        .foregroundColor(.secondary)
                    
                    Text(receivedFile.fileItem.receivedTimeString)
                        .font(isIPad ? .body : .caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            // Share button (chỉ hiển thị khi không ở selection mode)
            if !isSelectionMode {
                Button(action: {
                    showShareSheet = true
                }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(isIPad ? .title2 : .body)
                        .foregroundColor(.blue)
                        .padding(isIPad ? 8 : 6)
                }
            }
        }
        .padding(.vertical, isIPad ? 12 : 8)
        .padding(.horizontal, isIPad ? 8 : 0)
        .background(isSelectionMode && isSelected ? Color.blue.opacity(0.1) : Color.clear)
        .onTapGesture {
            if isSelectionMode {
                onSelectionChanged(!isSelected)
            }
            // Khi không ở selection mode, không làm gì - chỉ có thể dùng icon để xóa
        }
        .sheet(isPresented: $showShareSheet) {
            if let url = receivedFile.fileItem.url {
                ShareSheet(items: [url])
            }
        }
    }
}

// MARK: - Document Picker
struct DocumentPicker: UIViewControllerRepresentable {
    let selectedPeerIDs: Set<String>
    let multipeerManager: MultipeerManager
    @Environment(\.dismiss) var dismiss
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [
            .item,
            .content,
            .data
        ], asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: DocumentPicker
        
        init(_ parent: DocumentPicker) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            
            // Tìm các peers được chọn từ IDs
            let selectedPeers = parent.multipeerManager.connectedPeers.filter {
                parent.selectedPeerIDs.contains($0.id)
            }
            
            // Gửi file
            parent.multipeerManager.sendFile(url: url, to: selectedPeers)
            parent.dismiss()
        }
    }
}

// MARK: - Share Sheet
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        return controller
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Photo Picker
struct PhotoPicker: UIViewControllerRepresentable {
    let selectedPeerIDs: Set<String>
    let multipeerManager: MultipeerManager
    @Environment(\.dismiss) var dismiss
    
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .any(of: [.images, .videos]) // Cho phép chọn ảnh và video
        configuration.selectionLimit = 1 // Chọn 1 file mỗi lần
        configuration.preferredAssetRepresentationMode = .current
        
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPicker
        
        init(_ parent: PhotoPicker) {
            self.parent = parent
        }
        
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let result = results.first else {
                parent.dismiss()
                return
            }
            
            // Tìm các peers được chọn từ IDs
            let selectedPeers = parent.multipeerManager.connectedPeers.filter {
                parent.selectedPeerIDs.contains($0.id)
            }
            
            // Lấy file từ PHPickerResult
            if result.itemProvider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                // Xử lý ảnh
                result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, error in
                    guard let url = url, error == nil else {
                        print("Lỗi khi load ảnh: \(error?.localizedDescription ?? "unknown")")
                        DispatchQueue.main.async {
                            self.parent.dismiss()
                        }
                        return
                    }
                    
                    // Copy file vào temp directory
                    let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(url.lastPathComponent)
                    do {
                        if FileManager.default.fileExists(atPath: tempURL.path) {
                            try FileManager.default.removeItem(at: tempURL)
                        }
                        try FileManager.default.copyItem(at: url, to: tempURL)
                        
                        // Gửi file
                        DispatchQueue.main.async {
                            self.parent.multipeerManager.sendFile(url: tempURL, to: selectedPeers)
                            self.parent.dismiss()
                        }
                    } catch {
                        print("Lỗi khi copy file: \(error.localizedDescription)")
                        DispatchQueue.main.async {
                            self.parent.dismiss()
                        }
                    }
                }
            } else if result.itemProvider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                // Xử lý video
                result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, error in
                    guard let url = url, error == nil else {
                        print("Lỗi khi load video: \(error?.localizedDescription ?? "unknown")")
                        DispatchQueue.main.async {
                            self.parent.dismiss()
                        }
                        return
                    }
                    
                    // Copy file vào temp directory
                    let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(url.lastPathComponent)
                    do {
                        if FileManager.default.fileExists(atPath: tempURL.path) {
                            try FileManager.default.removeItem(at: tempURL)
                        }
                        try FileManager.default.copyItem(at: url, to: tempURL)
                        
                        // Gửi file
                        DispatchQueue.main.async {
                            self.parent.multipeerManager.sendFile(url: tempURL, to: selectedPeers)
                            self.parent.dismiss()
                        }
                    } catch {
                        print("Lỗi khi copy file: \(error.localizedDescription)")
                        DispatchQueue.main.async {
                            self.parent.dismiss()
                        }
                    }
                }
            } else {
                parent.dismiss()
            }
        }
    }
}

#Preview {
    MainView()
}

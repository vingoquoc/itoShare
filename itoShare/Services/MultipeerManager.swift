//
//  MultipeerManager.swift
//  itoShare
//
//  Created by Quoc Vi on 24/10/25.
//

import Foundation
import MultipeerConnectivity
import SwiftUI
import Combine

class MultipeerManager: NSObject, ObservableObject {
    private let serviceType = "vshare-files"
    private var peerID: MCPeerID
    private var session: MCSession
    private var advertiser: MCNearbyServiceAdvertiser
    private var browser: MCNearbyServiceBrowser
    
    // Device ID duy nhất cho thiết bị này
    private var deviceID: String
    
    @Published var availablePeers: [PeerUser] = []
    @Published var connectedPeers: [PeerUser] = []
    @Published var receivedFiles: [ReceivedFile] = []
    @Published var pendingFileRequests: [FileTransferRequest] = []
    @Published var isAdvertising = false
    @Published var isBrowsing = false
    @Published var transferProgress: [String: Double] = [:]
    @Published var deviceName: String {
        didSet {
            saveDeviceName()
            // Restart advertising với tên mới
            if isAdvertising {
                restartAdvertising()
            }
        }
    }
    
    // Track peers đã mời để tránh mời lại liên tục
    private var invitedPeers: Set<MCPeerID> = []
    
    // Track pending transfers
    private var pendingTransfers: [String: Data] = [:] // requestID -> data
    
    // Track accepted requests metadata
    private var acceptedRequests: [String: FileTransferRequest] = [:] // requestID -> request
    
    // Track số lượng peers cần nhận cho mỗi request
    private var pendingPeersCount: [String: Int] = [:] // requestID -> số peers còn lại
    
    // Timer để tự động thử kết nối lại
    private var reconnectTimer: Timer?
    
    override init() {
        // Load hoặc tạo device ID duy nhất
        let loadedDeviceID: String
        if let savedID = UserDefaults.standard.string(forKey: "deviceID") {
            loadedDeviceID = savedID
        } else {
            loadedDeviceID = UUID().uuidString
            UserDefaults.standard.set(loadedDeviceID, forKey: "deviceID")
        }
        
        // Load tên thiết bị tùy chỉnh hoặc dùng tên mặc định
        let loadedDeviceName: String
        if let savedName = UserDefaults.standard.string(forKey: "customDeviceName") {
            loadedDeviceName = savedName
        } else {
            loadedDeviceName = UIDevice.current.name  // Dùng tên thiết bị mặc định nếu chưa đặt tên
        }
        
        // Gán giá trị cho các thuộc tính
        self.deviceID = loadedDeviceID
        self.deviceName = loadedDeviceName
        
        // Tạo peer ID với device ID (duy nhất)
        self.peerID = MCPeerID(displayName: loadedDeviceID)
        
        // Khởi tạo session để hỗ trợ nhiều kết nối đồng thời
        self.session = MCSession(
            peer: peerID,
            securityIdentity: nil,
            encryptionPreference: .none
        )
        
        print("Khởi tạo MCSession - Hỗ trợ kết nối không giới hạn thiết bị")
        
        // Khởi tạo advertiser với discovery info chứa tên thiết bị
        let discoveryInfo = ["deviceName": loadedDeviceName, "deviceID": loadedDeviceID]
        self.advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: discoveryInfo, serviceType: serviceType)
        
        // Khởi tạo browser
        self.browser = MCNearbyServiceBrowser(peer: peerID, serviceType: serviceType)
        
        super.init()
        
        session.delegate = self
        advertiser.delegate = self
        browser.delegate = self
        
        // Load danh sách file đã nhận từ lần chạy trước
        loadReceivedFiles()
        
        // Lắng nghe khi app vào background/foreground
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }
    
    @objc private func appDidEnterBackground() {
        print("App vào background - Duy trì kết nối")
        // Không dừng advertiser và browser khi vào background
    }
    
    @objc private func appWillEnterForeground() {
        print("App trở lại foreground")
        // Restart nếu cần
        if !isAdvertising && !isBrowsing {
            startSharing()
        }
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    // MARK: - Device Name Management
    
    /// Lưu tên thiết bị tùy chỉnh
    private func saveDeviceName() {
        UserDefaults.standard.set(deviceName, forKey: "customDeviceName")
    }
    
    private func restartAdvertising() {
        advertiser.stopAdvertisingPeer()
        let discoveryInfo = ["deviceName": self.deviceName, "deviceID": self.deviceID]
        self.advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: discoveryInfo, serviceType: serviceType)
        self.advertiser.delegate = self
        advertiser.startAdvertisingPeer()
    }
    
    private func sendNameToPeer(_ peerID: MCPeerID) {
        guard session.connectedPeers.contains(peerID) else { return }
        
        do {
            let nameMessage: [String: Any] = [
                "type": "name_update",
                "deviceID": self.deviceID,
                "deviceName": self.deviceName
            ]
            let messageData = try JSONSerialization.data(withJSONObject: nameMessage)
            try session.send(messageData, toPeers: [peerID], with: .reliable)
        } catch {
            print("Lỗi gửi tên: \(error.localizedDescription)")
        }
    }
    
    private func requestNameFromPeer(_ peerID: MCPeerID) {
        guard session.connectedPeers.contains(peerID) else { return }
        
        do {
            let requestMessage: [String: Any] = ["type": "name_request"]
            let messageData = try JSONSerialization.data(withJSONObject: requestMessage)
            try session.send(messageData, toPeers: [peerID], with: .reliable)
        } catch {
            print("Lỗi yêu cầu tên: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Persistence Methods
    
    /// Lưu danh sách receivedFiles vào disk
    private func saveReceivedFiles() {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let metadataURL = documentsPath.appendingPathComponent("receivedFiles.json")
        
        do {
            // Tạo array của FileItem để lưu (không lưu data vì đã có file)
            let fileItems = receivedFiles.map { receivedFile in
                return [
                    "name": receivedFile.fileItem.name,
                    "size": receivedFile.fileItem.size,
                    "type": receivedFile.fileItem.type,
                    "date": receivedFile.fileItem.date.timeIntervalSince1970,
                    "receivedDate": receivedFile.fileItem.receivedDate.timeIntervalSince1970,
                    "fromPeer": receivedFile.fromPeer
                ] as [String : Any]
            }
            
            let jsonData = try JSONSerialization.data(withJSONObject: fileItems, options: .prettyPrinted)
            try jsonData.write(to: metadataURL)
            print("Đã lưu metadata của \(receivedFiles.count) file")
        } catch {
            print("Lỗi khi lưu receivedFiles: \(error.localizedDescription)")
        }
    }
    
    /// Load danh sách receivedFiles từ disk khi khởi động
    private func loadReceivedFiles() {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let metadataURL = documentsPath.appendingPathComponent("receivedFiles.json")
        
        guard FileManager.default.fileExists(atPath: metadataURL.path) else {
            print("Chưa có file metadata")
            return
        }
        
        do {
            let jsonData = try Data(contentsOf: metadataURL)
            guard let fileItems = try JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] else {
                return
            }
            
            var loadedFiles: [ReceivedFile] = []
            
            for item in fileItems {
                guard let name = item["name"] as? String,
                      let size = item["size"] as? Int64,
                      let type = item["type"] as? String,
                      let dateInterval = item["date"] as? TimeInterval,
                      let fromPeer = item["fromPeer"] as? String else {
                    continue
                }
                
                // Load receivedDate, nếu không có thì dùng date
                let receivedDateInterval = item["receivedDate"] as? TimeInterval ?? dateInterval
                
                let fileURL = documentsPath.appendingPathComponent(name)
                
                // Kiểm tra xem file có tồn tại không
                guard FileManager.default.fileExists(atPath: fileURL.path) else {
                    print("File không tồn tại: \(name)")
                    continue
                }
                
                let fileItem = FileItem(
                    name: name,
                    size: size,
                    type: type,
                    date: Date(timeIntervalSince1970: dateInterval),
                    url: fileURL,
                    receivedDate: Date(timeIntervalSince1970: receivedDateInterval)
                )
                
                // Load data từ file
                if let data = try? Data(contentsOf: fileURL) {
                    let receivedFile = ReceivedFile(fileItem: fileItem, fromPeer: fromPeer, data: data)
                    loadedFiles.append(receivedFile)
                }
            }
            
            self.receivedFiles = loadedFiles
            print("Đã load \(loadedFiles.count) file từ disk")
        } catch {
            print("Lỗi khi load receivedFiles: \(error.localizedDescription)")
        }
    }
    
    // MARK: - File Deletion Methods
    
    /// Xóa một file đã nhận
    func deleteReceivedFile(_ receivedFile: ReceivedFile) {
        // Xóa file khỏi documents directory
        if let url = receivedFile.fileItem.url {
            do {
                try FileManager.default.removeItem(at: url)
                print("Đã xóa file: \(receivedFile.fileItem.name)")
            } catch {
                print("Lỗi khi xóa file \(receivedFile.fileItem.name): \(error.localizedDescription)")
            }
        }
        
        // Xóa khỏi array
        receivedFiles.removeAll { $0.id == receivedFile.id }
        
        // Lưu lại metadata
        saveReceivedFiles()
    }
    
    /// Xóa nhiều file đã nhận
    func deleteReceivedFiles(_ filesToDelete: [ReceivedFile]) {
        for receivedFile in filesToDelete {
            // Xóa file khỏi documents directory
            if let url = receivedFile.fileItem.url {
                do {
                    try FileManager.default.removeItem(at: url)
                    print("Đã xóa file: \(receivedFile.fileItem.name)")
                } catch {
                    print("Lỗi khi xóa file \(receivedFile.fileItem.name): \(error.localizedDescription)")
                }
            }
        }
        
        // Xóa tất cả khỏi array
        let idsToDelete = Set(filesToDelete.map { $0.id })
        receivedFiles.removeAll { idsToDelete.contains($0.id) }
        
        // Lưu lại metadata
        saveReceivedFiles()
    }
    
    /// Xóa tất cả file đã nhận
    func deleteAllReceivedFiles() {
        // Xóa tất cả file khỏi documents directory
        for receivedFile in receivedFiles {
            if let url = receivedFile.fileItem.url {
                do {
                    try FileManager.default.removeItem(at: url)
                    print("Đã xóa file: \(receivedFile.fileItem.name)")
                } catch {
                    print("Lỗi khi xóa file \(receivedFile.fileItem.name): \(error.localizedDescription)")
                }
            }
        }
        
        // Xóa tất cả khỏi array
        receivedFiles.removeAll()
        
        // Lưu lại metadata
        saveReceivedFiles()
    }
    
    // Bắt đầu quảng bá và tìm kiếm
    func startSharing() {
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
        isAdvertising = true
        isBrowsing = true
        
        // Bắt đầu timer để tự động thử kết nối lại với các peer chưa connected
        startReconnectTimer()
    }
    
    // Dừng quảng bá và tìm kiếm
    func stopSharing() {
        advertiser.stopAdvertisingPeer()
        browser.stopBrowsingForPeers()
        isAdvertising = false
        isBrowsing = false
        
        // Dừng timer
        reconnectTimer?.invalidate()
        reconnectTimer = nil
    }
    
    func resetConnection() {
        stopSharing()
        session.disconnect()
        availablePeers.removeAll()
        connectedPeers.removeAll()
        invitedPeers.removeAll()
        pendingFileRequests.removeAll()
        pendingTransfers.removeAll()
        acceptedRequests.removeAll()
        pendingPeersCount.removeAll()
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.startSharing()
        }
    }
    
    // Timer để tự động thử kết nối lại
    private func startReconnectTimer() {
        reconnectTimer?.invalidate()
        reconnectTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            self?.tryReconnectPeers()
        }
    }
    
    private func tryReconnectPeers() {
        DispatchQueue.main.async {
            for peer in self.availablePeers {
                if !self.session.connectedPeers.contains(peer.peerID) {
                    self.invitedPeers.remove(peer.peerID)
                }
            }
        }
    }
    
    func invitePeer(_ peer: PeerUser) {
        browser.invitePeer(peer.peerID, to: session, withContext: nil, timeout: 30)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 35) {
            if !self.session.connectedPeers.contains(peer.peerID) {
                self.invitedPeers.remove(peer.peerID)
            }
        }
    }
    
    // Gửi file request đến các peer đã chọn
    func sendFile(url: URL, to peers: [PeerUser]) {
        let selectedPeerIDs = peers.map { $0.peerID }
        
        guard !selectedPeerIDs.isEmpty else { return }
        
        do {
            let fileAttributes = try FileManager.default.attributesOfItem(atPath: url.path)
            let fileSize = fileAttributes[.size] as? Int64 ?? 0
            
            let requestID = UUID().uuidString
            
            // Tạo request message với tên thiết bị thực (deviceName) thay vì peerID.displayName (UUID)
            let request: [String: Any] = [
                "type": "file_request",
                "requestID": requestID,
                "fileName": url.lastPathComponent,
                "fileSize": fileSize,
                "fileType": url.pathExtension,
                "fromPeer": self.deviceName  // Sử dụng deviceName thực tế
            ]
            
            // Lưu file data để gửi sau khi được chấp nhận
            let fileData = try Data(contentsOf: url)
            pendingTransfers[requestID] = fileData
            
            // Lưu số lượng peers cần nhận
            pendingPeersCount[requestID] = selectedPeerIDs.count
            
            // Gửi request
            let requestData = try JSONSerialization.data(withJSONObject: request)
            try session.send(requestData, toPeers: selectedPeerIDs, with: .reliable)
            
            print("Đã gửi yêu cầu file: \(url.lastPathComponent) đến \(selectedPeerIDs.count) thiết bị")
            
        } catch {
            print("Lỗi khi gửi yêu cầu file: \(error.localizedDescription)")
        }
    }
    
    // Phản hồi file request (accept/reject)
    func respondToFileRequest(_ request: FileTransferRequest, accept: Bool) {
        // Tìm peer từ connectedPeers - ưu tiên tìm bằng displayName, sau đó deviceID
        guard let peer = connectedPeers.first(where: {
            $0.displayName == request.fromPeer || $0.deviceID == request.fromPeer
        }) else {
            print("Không tìm thấy peer: \(request.fromPeer)")
            print("Available peers: \(availablePeers.map { $0.displayName })")
            print("Connected peers: \(connectedPeers.map { $0.displayName })")
            pendingFileRequests.removeAll { $0.id == request.id }
            return
        }
        
        print("Tìm thấy peer: \(peer.displayName) để phản hồi")
        
        do {
            let response: [String: Any] = [
                "type": "file_response",
                "requestID": request.fromPeerID,
                "accept": accept
            ]
            
            let responseData = try JSONSerialization.data(withJSONObject: response)
            try session.send(responseData, toPeers: [peer.peerID], with: .reliable)
            
            if accept {
                // Lưu metadata của request đã chấp nhận để dùng khi nhận file data
                acceptedRequests[request.fromPeerID] = request
                print("Đã gửi phản hồi chấp nhận file từ: \(request.fromPeer)")
            } else {
                print("Đã gửi phản hồi từ chối file từ: \(request.fromPeer)")
            }
            
            // Xóa request khỏi pending list
            pendingFileRequests.removeAll { $0.id == request.id }
            
        } catch {
            print("Lỗi khi phản hồi: \(error.localizedDescription)")
        }
    }
    
    // Gửi file data sau khi được chấp nhận
    private func sendFileData(requestID: String, to peerID: MCPeerID) {
        guard let fileData = pendingTransfers[requestID] else {
            print("Không tìm thấy file data cho request: \(requestID)")
            return
        }
        
        do {
            // Gửi file data với requestID
            var packageData = Data()
            
            // Thêm requestID length (4 bytes)
            var requestIDLength = UInt32(requestID.count)
            packageData.append(Data(bytes: &requestIDLength, count: 4))
            
            // Thêm requestID
            packageData.append(requestID.data(using: .utf8)!)
            
            // Thêm file data
            packageData.append(fileData)
            
            // Gửi
            try session.send(packageData, toPeers: [peerID], with: .reliable)
            
            print("Đã gửi file data cho: \(peerID.displayName)")
            
            // Giảm số lượng peers còn lại
            if var count = pendingPeersCount[requestID] {
                count -= 1
                pendingPeersCount[requestID] = count
                
                // CHỈ xóa khi TẤT CẢ peers đã nhận xong
                if count <= 0 {
                    pendingTransfers.removeValue(forKey: requestID)
                    pendingPeersCount.removeValue(forKey: requestID)
                    print("Đã xóa pendingTransfer cho request: \(requestID) (tất cả peers đã nhận)")
                } else {
                    print("Còn \(count) peers chưa nhận file cho request: \(requestID)")
                }
            } else {
                // Fallback: nếu không có tracking, xóa luôn
                pendingTransfers.removeValue(forKey: requestID)
            }
            
        } catch {
            print("Lỗi khi gửi file data: \(error.localizedDescription)")
        }
    }
    
    // Ngắt kết nối
    func disconnect() {
        session.disconnect()
        availablePeers.removeAll()
        connectedPeers.removeAll()
    }
}

// MARK: - MCSessionDelegate
extension MultipeerManager: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            // Tìm hoặc tạo peer trong availablePeers
            if let peer = self.availablePeers.first(where: { $0.peerID == peerID }) {
                peer.state = state
            } else if state != .notConnected {
                let newPeer = PeerUser(
                    peerID: peerID,
                    displayName: peerID.displayName,
                    deviceID: peerID.displayName,
                    state: state
                )
                self.availablePeers.append(newPeer)
            }
            
            // Cập nhật connectedPeers sau mỗi lần thay đổi state
            self.updateConnectedPeers()
            
            switch state {
            case .connected:
                self.invitedPeers.remove(peerID)
                
                // LUÔN trao đổi tên khi kết nối (kể cả kết nối lại)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    guard self.session.connectedPeers.contains(peerID) else { return }
                    self.sendNameToPeer(peerID)
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        guard self.session.connectedPeers.contains(peerID) else { return }
                        self.requestNameFromPeer(peerID)
                    }
                }
            case .connecting:
                break
            case .notConnected:
                self.availablePeers.removeAll { $0.peerID == peerID }
                self.invitedPeers.remove(peerID)
            @unknown default:
                break
            }
        }
    }
    
    private func updateConnectedPeers() {
        // Tạo mảng mới hoàn toàn để trigger @Published
        self.connectedPeers = session.connectedPeers.compactMap { peerID in
            if let existingPeer = self.availablePeers.first(where: { $0.peerID == peerID }) {
                return existingPeer
            } else {
                let newPeer = PeerUser(
                    peerID: peerID,
                    displayName: peerID.displayName,
                    deviceID: peerID.displayName,
                    state: .connected
                )
                self.availablePeers.append(newPeer)
                return newPeer
            }
        }
    }
    
    func session(_ session: MCSession, didReceiveCertificate certificate: [Any]?, fromPeer peerID: MCPeerID, certificateHandler: @escaping (Bool) -> Void) {
        // Tự động chấp nhận certificate để duy trì kết nối
        certificateHandler(true)
    }
    
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            do {
                // Thử parse như JSON message trước
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let type = json["type"] as? String {
                    
                    switch type {
                    case "file_request":
                        // Nhận file request
                        guard let requestID = json["requestID"] as? String,
                              let fileName = json["fileName"] as? String,
                              let fileSize = json["fileSize"] as? Int64,
                              let fileType = json["fileType"] as? String,
                              let fromPeer = json["fromPeer"] as? String else {
                            print("Invalid file request")
                            return
                        }
                        
                        let request = FileTransferRequest(
                            fileName: fileName,
                            fileSize: fileSize,
                            fileType: fileType,
                            fromPeer: fromPeer,
                            fromPeerID: requestID
                        )
                        
                        self.pendingFileRequests.append(request)
                        print("Nhận yêu cầu file: \(fileName) từ \(fromPeer)")
                        
                    case "file_response":
                        // Nhận response từ người nhận
                        guard let requestID = json["requestID"] as? String,
                              let accept = json["accept"] as? Bool else {
                            print("Invalid file response")
                            return
                        }
                        
                        if accept {
                            // Gửi file data
                            self.sendFileData(requestID: requestID, to: peerID)
                        } else {
                            // Từ chối - xóa pending transfer
                            self.pendingTransfers.removeValue(forKey: requestID)
                            print("File bị từ chối bởi: \(peerID.displayName)")
                        }
                    
                    case "name_update":
                        guard let deviceID = json["deviceID"] as? String,
                              let deviceName = json["deviceName"] as? String else {
                            return
                        }
                        
                        if let peer = self.availablePeers.first(where: { $0.peerID == peerID }) {
                            print("name_update từ \(peerID.displayName): '\(peer.displayName)' → '\(deviceName)'")
                            
                            // Cập nhật tên - @ObservedObject trong PeerRowView sẽ tự động trigger UI update
                            peer.displayName = deviceName
                            peer.deviceID = deviceID
                            
                            print("Đã cập nhật tên thành '\(deviceName)'")
                        } else {
                            print("Peer chưa tồn tại, tạo mới với tên: \(deviceName)")
                            let newPeer = PeerUser(
                                peerID: peerID,
                                displayName: deviceName,
                                deviceID: deviceID,
                                state: .connected
                            )
                            self.availablePeers.append(newPeer)
                            self.updateConnectedPeers()
                        }
                    
                    case "name_request":
                        self.sendNameToPeer(peerID)
                        
                    default:
                        print("Unknown message type: \(type)")
                    }
                    
                } else {
                    // Không phải JSON - có thể là file data
                    // Đọc requestID (4 bytes length + string)
                    let requestIDLengthData = data.prefix(4)
                    let requestIDLength = requestIDLengthData.withUnsafeBytes { $0.load(as: UInt32.self) }
                    
                    let requestIDStart = 4
                    let requestIDEnd = requestIDStart + Int(requestIDLength)
                    let requestIDData = data.subdata(in: requestIDStart..<requestIDEnd)
                    
                    guard let requestID = String(data: requestIDData, encoding: .utf8) else {
                        print("Invalid requestID")
                        return
                    }
                    
                    // Đọc file data
                    let fileData = data.subdata(in: requestIDEnd..<data.count)
                    
                    print("Nhận file data với requestID: \(requestID), size: \(fileData.count) bytes")
                    
                    // Tìm request từ acceptedRequests (đã chấp nhận trước đó)
                    if let request = self.acceptedRequests[requestID] {
                        // Lưu file vào Documents
                        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        let fileURL = documentsPath.appendingPathComponent(request.fileName)
                        try fileData.write(to: fileURL)
                        
                        let fileItem = FileItem(
                            name: request.fileName,
                            size: request.fileSize,
                            type: request.fileType,
                            date: Date(),
                            url: fileURL,
                            receivedDate: Date()
                        )
                        
                        // Thêm vào danh sách file đã nhận
                        let receivedFile = ReceivedFile(fileItem: fileItem, fromPeer: request.fromPeer, data: fileData)
                        self.receivedFiles.append(receivedFile)
                        
                        // Lưu metadata
                        self.saveReceivedFiles()
                        
                        // Xóa khỏi acceptedRequests
                        self.acceptedRequests.removeValue(forKey: requestID)
                        
                        print("Đã nhận và lưu file: \(request.fileName) từ \(request.fromPeer)")
                    } else {
                        print("Nhận file data nhưng không tìm thấy trong acceptedRequests (requestID: \(requestID))")
                        print("acceptedRequests có \(self.acceptedRequests.count) items: \(self.acceptedRequests.keys)")
                    }
                }
                
            } catch {
                print("Lỗi khi xử lý data: \(error.localizedDescription)")
            }
        }
    }
    
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {
        // Không sử dụng trong phiên bản này
    }
    
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {
        DispatchQueue.main.async {
            self.transferProgress[resourceName] = 0.0
        }
    }
    
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {
        DispatchQueue.main.async {
            self.transferProgress.removeValue(forKey: resourceName)
        }
    }
}

// MARK: - MCNearbyServiceAdvertiserDelegate
extension MultipeerManager: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            if !self.availablePeers.contains(where: { $0.peerID == peerID }) {
                let newPeer = PeerUser(
                    peerID: peerID,
                    displayName: peerID.displayName,
                    deviceID: peerID.displayName,
                    state: .connecting
                )
                self.availablePeers.append(newPeer)
            }
        }
        
        invitationHandler(true, session)
    }
    
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        print("Lỗi khi quảng bá: \(error.localizedDescription)")
        // Thử khởi động lại advertiser
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if self.isAdvertising {
                self.advertiser.startAdvertisingPeer()
            }
        }
    }
}

// MARK: - MCNearbyServiceBrowserDelegate
extension MultipeerManager: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String : String]?) {
        let discoveryName = info?["deviceName"]
        let deviceID = info?["deviceID"] ?? peerID.displayName
        
        // Ưu tiên tên từ discoveryInfo, nếu không có thì dùng deviceID (sẽ được cập nhật sau)
        let displayName = discoveryName ?? peerID.displayName
        
        DispatchQueue.main.async {
            let isConnected = self.session.connectedPeers.contains(peerID)
            
            if let peer = self.availablePeers.first(where: { $0.peerID == peerID }) {
                if !isConnected {
                    peer.updateName(displayName, deviceID: deviceID)
                    self.updateConnectedPeers()
                }
            } else {
                let newPeer = PeerUser(peerID: peerID, displayName: displayName, deviceID: deviceID)
                self.availablePeers.append(newPeer)
            }
            
            if !isConnected && !self.invitedPeers.contains(peerID) {
                self.invitedPeers.insert(peerID)
                if let peer = self.availablePeers.first(where: { $0.peerID == peerID }) {
                    self.invitePeer(peer)
                }
            }
        }
    }
    
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            self.invitedPeers.remove(peerID)
            if !self.session.connectedPeers.contains(peerID) {
                self.availablePeers.removeAll { $0.peerID == peerID }
                self.connectedPeers.removeAll { $0.peerID == peerID }
            }
        }
    }
    
    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        print("Lỗi khi tìm kiếm: \(error.localizedDescription)")
        // Thử khởi động lại browser
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if self.isBrowsing {
                self.browser.startBrowsingForPeers()
            }
        }
    }
}

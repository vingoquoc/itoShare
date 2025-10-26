//
//  PeerUser.swift
//  itoShare
//
//  Created by Quoc Vi on 24/10/25.
//

import Foundation
import MultipeerConnectivity
import Combine

class PeerUser: Identifiable, Hashable, ObservableObject {
    // Sử dụng peerID.displayName (deviceID) làm id duy nhất
    var id: String {
        peerID.displayName
    }
    
    let peerID: MCPeerID
    @Published var displayName: String
    @Published var deviceID: String
    @Published var state: MCSessionState
    
    var hasRealName: Bool {
        return !displayName.isEmpty
    }
    
    init(peerID: MCPeerID, displayName: String? = nil, deviceID: String? = nil, state: MCSessionState = .notConnected) {
        self.peerID = peerID
        self.deviceID = deviceID ?? peerID.displayName
        self.displayName = displayName ?? peerID.displayName
        self.state = state
    }
    
    func updateName(_ newName: String, deviceID newDeviceID: String? = nil) {
        if newName != displayName {
            displayName = newName
            if let newID = newDeviceID {
                deviceID = newID
            }
            objectWillChange.send()
        }
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(peerID)
    }
    
    static func == (lhs: PeerUser, rhs: PeerUser) -> Bool {
        return lhs.peerID == rhs.peerID
    }
}

extension MCSessionState {
    var description: String {
        switch self {
        case .notConnected: return "notConnected"
        case .connecting: return "connecting"
        case .connected: return "connected"
        @unknown default: return "unknown"
        }
    }
}

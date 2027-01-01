import Foundation
import MultipeerConnectivity
import Combine

struct MyCarPacket: Codable {
    enum PacketType: String, Codable {
        case handshake
        case touchEvent
        case command
        case heartbeat
    }
    
    let type: PacketType
    let x: Double?
    let y: Double?
    let phase: String?
    let payload: String?
}

final class MyCarSessionManager: NSObject, ObservableObject {
    static let serviceType = "mycar-link"
    
    @Published var isConnected = false
    @Published var connectedDeviceName = ""
    @Published var statusMessage = "Waiting for connection..."
    @Published var lastReceivedEvent = ""
    
    let sessionCode: String
    private let peerID: MCPeerID
    private let session: MCSession
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private let isHost: Bool
    private var targetCode: String?
    
    init(isHost: Bool) {
        self.isHost = isHost
        let randomCode = String(Int.random(in: 100000...999999))
        self.sessionCode = randomCode
        
        let deviceName = isHost ? "MyCar-iPad-\(randomCode)" : "MyCar-iPhone"
        self.peerID = MCPeerID(displayName: deviceName)
        self.session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        
        super.init()
        self.session.delegate = self
        
        if isHost {
            startAdvertising()
        }
    }
    
    func startAdvertising() {
        let info = ["code": sessionCode]
        advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: info, serviceType: Self.serviceType)
        advertiser?.delegate = self
        advertiser?.startAdvertisingPeer()
        statusMessage = "Waiting for iPhone (Code: \(sessionCode))..."
    }
    
    func connectWithQRCode(_ scannedString: String) {
        guard scannedString.hasPrefix("MYCAR:") else {
            statusMessage = "Invalid QR Code"
            return
        }
        let code = String(scannedString.dropFirst(6))
        self.targetCode = code
        
        browser?.stopBrowsingForPeers()
        browser = MCNearbyServiceBrowser(peer: peerID, serviceType: Self.serviceType)
        browser?.delegate = self
        browser?.startBrowsingForPeers()
        statusMessage = "Searching via Bluetooth & Peer-to-Peer Wi-Fi..."
    }
    
    func sendPacket(_ packet: MyCarPacket) {
        guard !session.connectedPeers.isEmpty,
              let data = try? JSONEncoder().encode(packet) else { return }
        try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
    }
    
    func disconnect() {
        session.disconnect()
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        DispatchQueue.main.async {
            self.isConnected = false
            self.connectedDeviceName = ""
            if self.isHost {
                self.startAdvertising()
            } else {
                self.statusMessage = "Disconnected"
            }
        }
    }
}

extension MyCarSessionManager: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                    didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?,
                    invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, session)
    }
}

extension MyCarSessionManager: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser,
                 foundPeer peerID: MCPeerID,
                 withDiscoveryInfo info: [String: String]?) {
        if let code = info?["code"], code == targetCode {
            browser.invitePeer(peerID, to: session, withContext: nil, timeout: 15)
            DispatchQueue.main.async {
                self.statusMessage = "Pairing with iPad..."
            }
        }
    }
    
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}

extension MyCarSessionManager: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            switch state {
            case .connected:
                self.isConnected = true
                self.connectedDeviceName = peerID.displayName
                self.statusMessage = "Connected to \(peerID.displayName)"
                self.advertiser?.stopAdvertisingPeer()
                self.browser?.stopBrowsingForPeers()
            case .connecting:
                self.statusMessage = "Establishing offline link..."
            case .notConnected:
                self.isConnected = false
                self.connectedDeviceName = ""
                if self.isHost {
                    self.startAdvertising()
                } else {
                    self.statusMessage = "Connection lost. Scan QR again."
                }
            @unknown default:
                break
            }
        }
    }
    
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let packet = try? JSONDecoder().decode(MyCarPacket.self, from: data) else { return }
        DispatchQueue.main.async {
            switch packet.type {
            case .touchEvent:
                let x = String(format: "%.2f", packet.x ?? 0)
                let y = String(format: "%.2f", packet.y ?? 0)
                self.lastReceivedEvent = "Touch [\(packet.phase ?? "")] (\(x), \(y))"
            case .command:
                self.lastReceivedEvent = "Command: \(packet.payload ?? "")"
            default:
                break
            }
        }
    }
    
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

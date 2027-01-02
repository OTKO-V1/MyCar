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
        self.session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .none)
        
        super.init()
        self.session.delegate = self
        
        if isHost {
            startAdvertising()
        }
    }
    
    func startAdvertising() {
        advertiser?.stopAdvertisingPeer()
        let info = ["code": sessionCode]
        advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: info, serviceType: Self.serviceType)
        advertiser?.delegate = self
        advertiser?.startAdvertisingPeer()
        DispatchQueue.main.async {
            self.statusMessage = "Advertising Code: \(self.sessionCode) (Wi-Fi/BT on)"
        }
    }
    
    func connectWithQRCode(_ scannedString: String) {
        let cleaned = scannedString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.hasPrefix("MYCAR:") else {
            DispatchQueue.main.async {
                self.statusMessage = "Invalid QR: \(cleaned)"
            }
            return
        }
        let code = String(cleaned.dropFirst(6))
        self.targetCode = code
        
        browser?.stopBrowsingForPeers()
        browser = MCNearbyServiceBrowser(peer: peerID, serviceType: Self.serviceType)
        browser?.delegate = self
        browser?.startBrowsingForPeers()
        DispatchQueue.main.async {
            self.statusMessage = "Searching for iPad \(code)..."
        }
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
        DispatchQueue.main.async {
            self.statusMessage = "Accepting invite from \(peerID.displayName)..."
        }
        invitationHandler(true, session)
    }
    
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async {
            self.statusMessage = "Advertise Error: \(error.localizedDescription)"
        }
    }
}

extension MyCarSessionManager: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser,
                 foundPeer peerID: MCPeerID,
                 withDiscoveryInfo info: [String: String]?) {
        let foundCode = info?["code"] ?? ""
        if foundCode == targetCode || peerID.displayName.contains(targetCode ?? "NONE") {
            DispatchQueue.main.async {
                self.statusMessage = "Found \(peerID.displayName), inviting..."
            }
            browser.invitePeer(peerID, to: session, withContext: nil, timeout: 20)
        } else {
            DispatchQueue.main.async {
                self.statusMessage = "Saw \(peerID.displayName) (waiting for \(self.targetCode ?? ""))"
            }
        }
    }
    
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
    
    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async {
            self.statusMessage = "Browse Error: \(error.localizedDescription)"
        }
    }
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
                self.statusMessage = "Connecting to \(peerID.displayName)..."
            case .notConnected:
                self.isConnected = false
                self.connectedDeviceName = ""
                if self.isHost {
                    self.startAdvertising()
                } else {
                    self.statusMessage = "Disconnected. Scan QR again."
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

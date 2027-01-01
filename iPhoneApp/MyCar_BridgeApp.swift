import SwiftUI

@main
struct MyCar_BridgeApp: App {
    var body: some Scene {
        WindowGroup {
            iPhoneBridgeView()
                .preferredColorScheme(.dark)
        }
    }
}

struct iPhoneBridgeView: View {
    @StateObject private var manager = MyCarSessionManager(isHost: false)
    @State private var isScanning = false
    @State private var manualCode = ""
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                Image(systemName: manager.isConnected ? "checkmark.circle.fill" : "qrcode.viewfinder")
                    .font(.system(size: 56))
                    .foregroundColor(manager.isConnected ? .green : .blue)
                
                Text(manager.isConnected ? "Linked to iPad" : "MyCar iPhone Bridge")
                    .font(.title.bold())
                
                Text(manager.statusMessage)
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                
                if manager.isConnected {
                    VStack(spacing: 12) {
                        Text("Live iPad Touch Telemetry")
                            .font(.headline)
                        Text(manager.lastReceivedEvent.isEmpty ? "Touch the iPad screen to test..." : manager.lastReceivedEvent)
                            .font(.body.monospaced())
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(Color(white: 0.15))
                            .cornerRadius(12)
                        
                        Button("Disconnect") {
                            manager.disconnect()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }
                    .padding()
                } else {
                    Button {
                        isScanning = true
                    } label: {
                        Label("Scan iPad QR Code", systemImage: "camera.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.horizontal)
                    
                    HStack {
                        TextField("Or enter 6-digit code", text: $manualCode)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                        
                        Button("Pair") {
                            manager.connectWithQRCode("MYCAR:\(manualCode)")
                        }
                        .buttonStyle(.bordered)
                        .disabled(manualCode.count != 6)
                    }
                    .padding(.horizontal)
                }
                
                Spacer()
            }
            .padding(.top, 40)
            .navigationBarHidden(true)
            .sheet(isPresented: $isScanning) {
                QRScannerView { scanned in
                    isScanning = false
                    manager.connectWithQRCode(scanned)
                }
            }
        }
    }
}

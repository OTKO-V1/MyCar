import SwiftUI
import CoreImage.CIFilterBuiltins

@main
struct MyCar_iPadApp: App {
    var body: some Scene {
        WindowGroup {
            iPadReceiverView()
                .preferredColorScheme(.dark)
        }
    }
}

struct iPadReceiverView: View {
    @StateObject private var manager = MyCarSessionManager(isHost: true)
    private let context = CIContext()
    private let filter = CIFilter.qrCodeGenerator()
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if manager.isConnected {
                CarPlayTouchDisplay(manager: manager)
            } else {
                VStack(spacing: 24) {
                    Image(systemName: "car.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.blue)
                    
                    Text("MyCar Display Ready")
                        .font(.largeTitle.bold())
                    
                    Text("Scan this QR code with MyCar Bridge on your iPhone.\nWorks offline via Bluetooth & Peer-to-Peer Wi-Fi.")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                    
                    if let qrImage = generateQRCode(from: "MYCAR:\(manager.sessionCode)") {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 240, height: 240)
                            .padding(16)
                            .background(Color.white)
                            .cornerRadius(20)
                    }
                    
                    Text(manager.statusMessage)
                        .font(.footnote.monospaced())
                        .foregroundColor(.green)
                }
                .padding()
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
    }
    
    private func generateQRCode(from string: String) -> UIImage? {
        filter.message = Data(string.utf8)
        if let outputImage = filter.outputImage,
           let cgimg = context.createCGImage(outputImage, from: outputImage.extent) {
            return UIImage(cgImage: cgimg)
        }
        return nil
    }
}

struct CarPlayTouchDisplay: View {
    @ObservedObject var manager: MyCarSessionManager
    @State private var touchPoint: CGPoint? = nil
    
    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [Color(white: 0.08), Color(white: 0.14)],
                               startPoint: .topLeading,
                               endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                
                VStack(spacing: 16) {
                    HStack {
                        Label(manager.connectedDeviceName, systemImage: "antenna.radiowaves.left.and.right")
                            .font(.headline)
                            .foregroundColor(.green)
                        Spacer()
                        Button("Disconnect") {
                            manager.disconnect()
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)
                    }
                    .padding()
                    
                    Spacer()
                    
                    VStack(spacing: 10) {
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: 44))
                            .foregroundColor(.blue)
                        Text("CarPlay Touch Surface Active")
                            .font(.title2.bold())
                        Text("Tap or drag anywhere on the screen to send real-time touch coordinates to your iPhone.")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        
                        if let pt = touchPoint {
                            Text(String(format: "Normalized Touch: X: %.2f, Y: %.2f",
                                        pt.x / geo.size.width,
                                        pt.y / geo.size.height))
                                .font(.caption.monospaced())
                                .foregroundColor(.cyan)
                        }
                    }
                    
                    Spacer()
                }
                
                if let pt = touchPoint {
                    Circle()
                        .fill(Color.blue.opacity(0.4))
                        .frame(width: 44, height: 44)
                        .position(pt)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        touchPoint = value.location
                        let normX = max(0, min(1, value.location.x / geo.size.width))
                        let normY = max(0, min(1, value.location.y / geo.size.height))
                        manager.sendPacket(MyCarPacket(type: .touchEvent, x: normX, y: normY, phase: "moved", payload: nil))
                    }
                    .onEnded { value in
                        let normX = max(0, min(1, value.location.x / geo.size.width))
                        let normY = max(0, min(1, value.location.y / geo.size.height))
                        manager.sendPacket(MyCarPacket(type: .touchEvent, x: normX, y: normY, phase: "ended", payload: nil))
                        touchPoint = nil
                    }
            )
        }
    }
}

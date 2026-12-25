import SwiftUI
import AVFoundation

struct QRScannerView: View {
    let onScan: (String) -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var permissionDenied = false

    var body: some View {
        NavigationView {
            ZStack {
                if permissionDenied {
                    VStack(spacing: 16) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text("Chưa có quyền truy cập Camera")
                            .font(.headline)
                        Text("Vui lòng bật quyền Camera trong Cài đặt iPhone để quét mã QR trên camera Imou.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                } else {
                    QRCameraPreview { code in
                        onScan(code)
                        presentationMode.wrappedValue.dismiss()
                    } onPermissionDenied: {
                        permissionDenied = true
                    }
                    .ignoresSafeArea()

                    VStack {
                        Spacer()
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.green, lineWidth: 3)
                            .frame(width: 240, height: 240)
                        Spacer()
                        Text("Đưa mã QR trên thân hoặc vỏ hộp camera Imou vào khung hình")
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Color.black.opacity(0.7))
                            .cornerRadius(12)
                            .padding(.bottom, 32)
                    }
                }
            }
            .navigationTitle("Quét mã QR Imou")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
    }
}

private struct QRCameraPreview: UIViewRepresentable {
    let onCodeFound: (String) -> Void
    let onPermissionDenied: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCodeFound: onCodeFound, onPermissionDenied: onPermissionDenied)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        context.coordinator.setupSession(in: view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.previewLayer?.frame = uiView.bounds
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        private let onCodeFound: (String) -> Void
        private let onPermissionDenied: () -> Void
        private let session = AVCaptureSession()
        var previewLayer: AVCaptureVideoPreviewLayer?
        private var didEmit = false

        init(onCodeFound: @escaping (String) -> Void, onPermissionDenied: @escaping () -> Void) {
            self.onCodeFound = onCodeFound
            self.onPermissionDenied = onPermissionDenied
        }

        func setupSession(in container: UIView) {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                configure(in: container)
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                    DispatchQueue.main.async {
                        if granted {
                            self?.configure(in: container)
                        } else {
                            self?.onPermissionDenied()
                        }
                    }
                }
            default:
                DispatchQueue.main.async {
                    self.onPermissionDenied()
                }
            }
        }

        private func configure(in container: UIView) {
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                return
            }
            session.addInput(input)

            let output = AVCaptureMetadataOutput()
            if session.canAddOutput(output) {
                session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
                output.metadataObjectTypes = [.qr]
            }

            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            layer.frame = container.bounds
            container.layer.addSublayer(layer)
            previewLayer = layer

            DispatchQueue.global(qos: .userInitiated).async {
                self.session.startRunning()
            }
        }

        func metadataOutput(
            _ output: AVCaptureMetadataOutput,
            didOutput metadataObjects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            guard !didEmit,
                  let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  let value = obj.stringValue else {
                return
            }
            didEmit = true
            session.stopRunning()
            onCodeFound(value)
        }
    }
}

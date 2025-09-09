import SwiftUI
import Firebase
import FirebaseFirestore
import CoreImage.CIFilterBuiltins
import AVFoundation

struct ContentView: View {
    @State private var isAdmin: Bool = false
    @State private var isPresentingScanner = false
    @State private var scannedCode: String?

    var body: some View {
        NavigationView {
            VStack {
                if let scannedCode = scannedCode {
                    Text("Scanned Code: \(scannedCode)")
                }
                
                Button("Scan QR Code") {
                    isPresentingScanner = true
                }
                .sheet(isPresented: $isPresentingScanner) {
                    QRCodeScannerView { code in
                        self.scannedCode = code
                        self.isPresentingScanner = false
                        if code == "adminQRCode" {
                            self.isAdmin = true
                        }
                    }
                }

                NavigationLink(destination: QRCodeGeneratorView()) {
                    Text("Create Chatroom")
                        .padding()
                        .background(Color.green)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                }

                NavigationLink(destination: isAdmin ? AnyView(AdminView()) : AnyView(ChatView(chatroomID: scannedCode ?? ""))) {
                    Text(isAdmin ? "Admin Panel" : "Enter Chatroom")
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                }
            }
            .navigationBarTitle("Building Connect")
        }
    }
}

// MARK: - QR Code Scanner
struct QRCodeScannerView: UIViewControllerRepresentable {
    class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        var parent: QRCodeScannerView

        init(parent: QRCodeScannerView) {
            self.parent = parent
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
            if let metadataObject = metadataObjects.first as? AVMetadataMachineReadableCodeObject {
                if let code = metadataObject.stringValue {
                    parent.didFindCode(code)
                }
            }
        }
    }

    var didFindCode: (String) -> Void

    func makeCoordinator() -> Coordinator {
        return Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let viewController = UIViewController()
        let captureSession = AVCaptureSession()
        guard let videoCaptureDevice = AVCaptureDevice.default(for: .video) else { return viewController }
        let videoInput = try? AVCaptureDeviceInput(device: videoCaptureDevice)
        
        if let videoInput = videoInput {
            captureSession.addInput(videoInput)
        }

        let metadataOutput = AVCaptureMetadataOutput()
        captureSession.addOutput(metadataOutput)
        metadataOutput.setMetadataObjectsDelegate(context.coordinator, queue: DispatchQueue.main)
        metadataOutput.metadataObjectTypes = [.qr]

        let previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
        previewLayer.frame = viewController.view.layer.bounds
        previewLayer.videoGravity = .resizeAspectFill
        viewController.view.layer.addSublayer(previewLayer)

        DispatchQueue.global(qos: .background).async {
            captureSession.startRunning()
        }

        return viewController
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

// MARK: - QR Code Generator
struct QRCodeGeneratorView: View {
    @State private var chatroomName: String = ""
    @State private var qrCodeImage: UIImage? = nil
    @State private var isChatroomActive = false
    private let db = Firestore.firestore()

    var body: some View {
        VStack {
            TextField("Enter Chatroom Name", text: $chatroomName)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .padding()

            if let qrCodeImage = qrCodeImage {
                Image(uiImage: qrCodeImage)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .frame(width: 200, height: 200)
            }

            NavigationLink(destination: ChatView(chatroomID: chatroomName), isActive: $isChatroomActive) {
                EmptyView()
            }

            Button("Next") {
                if !chatroomName.isEmpty {
                    saveChatroom()
                    qrCodeImage = generateQRCode(from: chatroomName)
                    isChatroomActive = true
                }
            }
            .padding()
            .background(Color.blue)
            .foregroundColor(.white)
            .cornerRadius(8)
            .disabled(chatroomName.isEmpty)
        }
        .padding()
    }

    func generateQRCode(from string: String) -> UIImage {
        let filter = CIFilter.qrCodeGenerator()
        let data = Data(string.utf8)
        filter.setValue(data, forKey: "inputMessage")

        if let outputImage = filter.outputImage {
            let transformedImage = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
            return UIImage(ciImage: transformedImage)
        }
        return UIImage(systemName: "xmark.circle") ?? UIImage()
    }

    private func saveChatroom() {
        db.collection("chatrooms").document(chatroomName).setData(["name": chatroomName]) { error in
            if let error = error {
                print("Error saving chatroom: \(error)")
            } else {
                print("Chatroom saved successfully")
            }
        }
    }
}

// MARK: - Chat View
struct ChatView: View {
    @State private var messages: [String] = []
    @State private var newMessage: String = ""
    private let db = Firestore.firestore()
    let chatroomID: String

    var body: some View {
        VStack {
            List(messages, id: \.self) {
                Text($0)
            }
            HStack {
                TextField("Enter message", text: $newMessage)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                Button("Send") {
                    sendMessage()
                }
            }.padding()
        }
        .onAppear(perform: loadMessages)
    }

    private func loadMessages() {
        db.collection("chatrooms").document(chatroomID).collection("messages").addSnapshotListener { snapshot, error in
            guard let documents = snapshot?.documents else {
                print("No documents")
                return
            }
            self.messages = documents.map { $0["text"] as? String ?? "" }
        }
    }

    private func sendMessage() {
        db.collection("chatrooms").document(chatroomID).collection("messages").addDocument(data: ["text": newMessage])
        newMessage = ""
    }
}

// MARK: - Admin View
struct AdminView: View {
    @State private var users: [String] = []
    @State private var messages: [String] = []
    private let db = Firestore.firestore()

    var body: some View {
        VStack {
            List {
                Section(header: Text("Users")) {
                    ForEach(users, id: \.self) {
                        Text($0)
                    }
                }
                Section(header: Text("Messages")) {
                    ForEach(messages, id: \.self) {
                        Text($0)
                    }
                }
            }
            .onAppear(perform: loadData)
        }
    }

    private func loadData() {
        db.collection("users").getDocuments { snapshot, error in
            guard let documents = snapshot?.documents else {
                print("No users")
                return
            }
            self.users = documents.map { $0["name"] as? String ?? "" }
        }
        db.collection("messages").getDocuments { snapshot, error in
            guard let documents = snapshot?.documents else {
                print("No messages")
                return
            }
            self.messages = documents.map { $0["text"] as? String ?? "" }
        }
    }
}

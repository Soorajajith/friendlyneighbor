import SwiftUI
import Firebase
import QRCodeReader
import AVFoundation
import FirebaseFirestore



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
                NavigationLink(destination: isAdmin ? AnyView(AdminView()) : AnyView(ChatView())) {
                    Text(isAdmin ? "Admin Panel" : "Chat Room")
                }
            }
            .navigationBarTitle("Building Connect")
        }
    }
}

struct QRCodeScannerView: UIViewControllerRepresentable {
    class Coordinator: NSObject, QRCodeReaderViewControllerDelegate {
        var parent: QRCodeScannerView

        init(parent: QRCodeScannerView) {
            self.parent = parent
        }

        func reader(_ reader: QRCodeReaderViewController, didScanResult result: QRCodeReaderResult) {
            reader.stopScanning()
            parent.didFindCode(result.value)
        }

        func readerDidCancel(_ reader: QRCodeReaderViewController) {
            reader.stopScanning()
            parent.presentationMode.wrappedValue.dismiss()
        }
    }

    @Environment(\.presentationMode) var presentationMode
    var didFindCode: (String) -> Void

    func makeCoordinator() -> Coordinator {
        return Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> QRCodeReaderViewController {
        let readerVC = QRCodeReaderViewController(builder: QRCodeReaderViewControllerBuilder {
            $0.reader = QRCodeReader(metadataObjectTypes: [.qr], captureDevicePosition: .back)
        })
        readerVC.delegate = context.coordinator
        return readerVC
    }

    func updateUIViewController(_ uiViewController: QRCodeReaderViewController, context: Context) {}
}

struct ChatView: View {
    @State private var messages: [String] = []
    @State private var newMessage: String = ""
    private let db = Firestore.firestore()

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
        db.collection("messages").addSnapshotListener { snapshot, error in
            guard let documents = snapshot?.documents else {
                print("No documents")
                return
            }
            self.messages = documents.map { $0["text"] as? String ?? "" }
        }
    }

    private func sendMessage() {
        db.collection("messages").addDocument(data: ["text": newMessage])
        newMessage = ""
    }
}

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

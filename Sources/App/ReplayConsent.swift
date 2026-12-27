#if !LAB_PAD && !targetEnvironment(simulator)
import SwiftUI
import ReplayKit

struct ReplayConsent: View {
    @ObservedObject var screen: ScreenFeed

    var body: some View {
        if #unavailable(iOS 27), screen.choosing {
            ZStack {
                Color.black.opacity(0.4).ignoresSafeArea()
                VStack(spacing: 18) {
                    Text("Start a MuseDive broadcast").font(.headline)
                    Text("Tap the button below, then choose Start Broadcast.")
                        .multilineTextAlignment(.center)
                    BroadcastButton().frame(width: 64, height: 64)
                        .background(.white, in: Circle())
                    Button(role: .cancel) {
                        Task { await screen.stop(String(localized: "Screen sharing was cancelled")) }
                    } label: { Text("Stop") }
                }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
                .padding()
                .accessibilityAddTraits(.isModal)
            }
        }
    }
}

private struct BroadcastButton: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 64, height: 64))
        picker.preferredExtension = Bundle.main.bundleIdentifier.map { $0 + ".broadcast" }
        picker.showsMicrophoneButton = false
        return picker
    }
    func updateUIView(_ view: RPSystemBroadcastPickerView, context: Context) {}
}
#endif

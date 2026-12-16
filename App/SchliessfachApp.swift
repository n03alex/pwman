import SwiftUI
import UIKit

@main
struct SchliessfachApp: App {
    @StateObject private var store = VaultStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if store.unlocked { VaultHome(store: store) }
                else { LockScreen(store: store) }
            }
            .tint(Palette.accent)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                PrivacyCover.show()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                PrivacyCover.hide()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
                store.lock()
            }
            .onChange(of: phase) { _, value in
                if value == .background { store.lock() }
            }
            .alert("Schließfach", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
                Button("OK") { store.message = nil }
            } message: { Text(store.message ?? "") }
        }
    }
}

@MainActor
private enum PrivacyCover {
    static var covers: [UIView] = []
    static func show() {
        hide()
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows where window.isKeyWindow {
                let cover = UIView(frame: window.bounds)
                cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                cover.backgroundColor = UIColor(red: 0.06, green: 0.15, blue: 0.13, alpha: 1)
                window.addSubview(cover)
                covers.append(cover)
            }
        }
    }

    static func hide() {
        covers.forEach { $0.removeFromSuperview() }
        covers.removeAll()
    }
}

enum Palette {
    static let pine = Color(red: 0.06, green: 0.15, blue: 0.13)
    static let lime = Color(red: 0.81, green: 0.93, blue: 0.59)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.81, green: 0.93, blue: 0.59, alpha: 1)
            : UIColor(red: 0.13, green: 0.36, blue: 0.25, alpha: 1)
    })
}

struct LockScreen: View {
    @ObservedObject var store: VaultStore
    var body: some View {
        ZStack {
            Palette.pine.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Spacer()
                Image(systemName: "lock.square.stack.fill")
                    .font(.system(size: 66, weight: .light)).foregroundStyle(Palette.lime)
                    .accessibilityHidden(true)
                Text("Schließfach").font(.system(.largeTitle, design: .serif).weight(.medium))
                Text("Deine Passwörter auf diesem iPhone. Öffne den Tresor mit Face ID, Touch ID oder deinem Gerätecode.")
                    .foregroundStyle(.white.opacity(0.82))
                Spacer()
                Button { Task { await store.unlock() } } label: {
                    HStack {
                        Text(store.opening ? "Wird geöffnet …" : "Tresor öffnen").bold()
                        Spacer()
                        Image(systemName: "arrow.right")
                    }.padding()
                }
                .foregroundStyle(Palette.pine)
                .background(Palette.lime, in: RoundedRectangle(cornerRadius: 16))
                .disabled(store.opening)
            }.padding(28)
        }.foregroundStyle(.white)
    }
}

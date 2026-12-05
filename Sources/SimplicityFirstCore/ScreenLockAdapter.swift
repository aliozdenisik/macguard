import Darwin
import Foundation

public enum ScreenLocker {
    private static let loginFrameworkPath = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
    private static let symbolName = "SACLockScreenImmediate"

    public static func isAvailable() -> Bool {
        guard let handle = dlopen(loginFrameworkPath, RTLD_LAZY) else { return false }
        defer { dlclose(handle) }
        return dlsym(handle, symbolName) != nil
    }

    public static func lockScreen() {
        guard let handle = dlopen(loginFrameworkPath, RTLD_LAZY) else { return }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, symbolName) else { return }
        typealias LockFunction = @convention(c) () -> Void
        let lock = unsafeBitCast(symbol, to: LockFunction.self)
        lock()
    }
}

@MainActor
public final class ScreenUnlockObserver {
    public static let screenIsUnlockedNotification = Notification.Name("com.apple.screenIsUnlocked")

    private let center: NotificationCenter
    private nonisolated(unsafe) var observerToken: (any NSObjectProtocol)?

    public init(
        center: NotificationCenter = DistributedNotificationCenter.default(),
        onUnlock: @escaping @MainActor () -> Void
    ) {
        self.center = center
        self.observerToken = center.addObserver(
            forName: Self.screenIsUnlockedNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                onUnlock()
            }
        }
    }

    deinit {
        if let token = observerToken {
            center.removeObserver(token)
        }
    }
}

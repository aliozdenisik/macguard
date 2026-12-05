import Darwin
import Foundation

public enum ScreenLocker {
    private static let loginFrameworkPath = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
    private static let symbolName = "SACLockScreenImmediate"

    public static func isAvailable() -> Bool {
        withLockSymbol { _ in true } ?? false
    }

    public static func lockScreen() {
        withLockSymbol { symbol in
            typealias LockFunction = @convention(c) () -> Void
            unsafeBitCast(symbol, to: LockFunction.self)()
        }
    }

    @discardableResult
    private static func withLockSymbol<T>(_ body: (UnsafeMutableRawPointer) -> T) -> T? {
        guard let handle = dlopen(loginFrameworkPath, RTLD_LAZY) else { return nil }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, symbolName) else { return nil }
        return body(symbol)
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

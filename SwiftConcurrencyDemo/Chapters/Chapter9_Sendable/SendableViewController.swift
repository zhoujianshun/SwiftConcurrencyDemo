import UIKit

// MARK: - 第9章: Sendable 协议
// 知识点:
//   1. Sendable 协议标记一个类型可以安全地跨并发域传递
//   2. 值类型（struct/enum）如果所有存储属性都是 Sendable，自动满足 Sendable
//   3. class 默认不满足 Sendable（引用类型有共享状态风险）
//   4. final class 如果所有属性都是不可变的 let 且是 Sendable 类型，可以手动遵守
//   5. @Sendable 闭包：保证闭包可以安全地跨并发域传递
//   6. @unchecked Sendable：手动声明线程安全（编译器不检查，程序员自己负责）
//   7. Sendable 是 Swift 并发安全的基石，编译器借此在编译期消除数据竞争

class SendableViewController: UIViewController {

    private let logTextView = UITextView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupUI()
    }

    // MARK: - UI

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        let btn1 = makeButton("值类型自动 Sendable", action: #selector(demoValueType))
        let btn2 = makeButton("final class + let = Sendable", action: #selector(demoFinalClass))
        let btn3 = makeButton("@Sendable 闭包", action: #selector(demoSendableClosure))
        let btn4 = makeButton("@unchecked Sendable（谨慎使用）", action: #selector(demoUnchecked))
        let clearBtn = makeButton("清空日志", action: #selector(clearLog))
        clearBtn.setTitleColor(.systemRed, for: .normal)

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        [btn1, btn2, btn3, btn4, clearBtn, logTextView].forEach { stack.addArrangedSubview($0) }

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    // MARK: - Demo 1: 值类型自动 Sendable

    /// struct 所有属性都是 Sendable → 自动满足 Sendable
    struct Coordinate: Sendable {
        let x: Double
        let y: Double
    }

    struct Route: Sendable {
        let name: String
        let points: [Coordinate]  // Array<Sendable> 也是 Sendable
    }

    @objc private func demoValueType() {
        log("📦 值类型 Sendable 演示")
        log("   struct Coordinate: Sendable { let x, y: Double }")
        log("   struct Route: Sendable { let name: String; let points: [Coordinate] }")

        let route = Route(
            name: "环湖路线",
            points: [Coordinate(x: 30.1, y: 120.1), Coordinate(x: 30.2, y: 120.2)]
        )

        // 可以安全跨并发域传递
        Task.detached {
            await self.log("   在 detached Task 中收到: \(route.name), \(route.points.count) 个点")
            await self.log("   ✅ 值类型复制传递，无共享状态风险")
        }
    }

    // MARK: - Demo 2: final class 遵守 Sendable

    /// final class + 所有属性为 let + Sendable 类型 → 可安全遵守 Sendable
    final class ServerConfig: Sendable {
        let host: String
        let port: Int
        let useTLS: Bool

        init(host: String, port: Int, useTLS: Bool) {
            self.host = host
            self.port = port
            self.useTLS = useTLS
        }
    }

    // ❌ 以下写法不行（编译器会警告/报错）:
    // class MutableConfig: Sendable {
    //     var host: String  // ← var 可变属性不安全
    // }

    @objc private func demoFinalClass() {
        log("🔒 final class Sendable 演示")
        log("   final class ServerConfig: Sendable { let host; let port; let useTLS }")

        let config = ServerConfig(host: "api.example.com", port: 443, useTLS: true)

        Task.detached {
            await self.log("   在 detached Task 中: \(config.host):\(config.port), TLS=\(config.useTLS)")
            await self.log("   ✅ 所有属性不可变，安全跨并发域")
        }
    }

    // MARK: - Demo 3: @Sendable 闭包

    @objc private func demoSendableClosure() {
        log("📎 @Sendable 闭包演示")

        var localCounter = 0

        // @Sendable 闭包不能捕获可变的局部变量
        // ❌ 以下会编译报错:
        // let closure: @Sendable () -> Void = {
        //     localCounter += 1  // ← 捕获了 var，不允许
        // }

        // ✅ 只捕获不可变值
        let snapshot = localCounter
        let closure: @Sendable () -> String = {
            "捕获的 snapshot = \(snapshot)"
        }

        localCounter += 1  // 修改不影响闭包里的 snapshot

        Task.detached {
            let result = closure()
            await self.log("   @Sendable 闭包执行: \(result)")
            await self.log("   💡 @Sendable 闭包只能捕获 Sendable 的不可变值")
        }
    }

    // MARK: - Demo 4: @unchecked Sendable

    /// 当你确信线程安全（如内部用锁保护），但编译器无法验证时
    final class ThreadSafeCache<Key: Hashable & Sendable, Value: Sendable>: @unchecked Sendable {
        private var storage: [Key: Value] = [:]
        private let lock = NSLock()

        func set(_ value: Value, for key: Key) {
            lock.lock()
            defer { lock.unlock() }
            storage[key] = value
        }

        func get(_ key: Key) -> Value? {
            lock.lock()
            defer { lock.unlock() }
            return storage[key]
        }

        var count: Int {
            lock.lock()
            defer { lock.unlock() }
            return storage.count
        }
    }

    @objc private func demoUnchecked() {
        log("⚠️ @unchecked Sendable 演示")
        log("   ThreadSafeCache 内部用 NSLock 保护，手动声明线程安全")

        let cache = ThreadSafeCache<String, Int>()

        Task {
            await withTaskGroup(of: Void.self) { group in
                for i in 0..<100 {
                    group.addTask {
                        await cache.set(i, for: "key_\(i)")
                    }
                }
            }
            log("   写入完成，cache.count = \(cache.count)")
            log("   读取 key_42: \(cache.get("key_42") ?? -1)")
            log("   ✅ 锁保证了线程安全，@unchecked 告诉编译器信任我们")
            log("   ⚠️ 推荐优先使用 actor，@unchecked 仅在性能关键路径使用")
        }
    }

    // MARK: - Helpers

    private func log(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logTextView.text += "[\(timestamp)] \(message)\n"
        let bottom = NSRange(location: logTextView.text.count - 1, length: 1)
        logTextView.scrollRangeToVisible(bottom)
    }

    @objc private func clearLog() { logTextView.text = "" }

    private func makeButton(_ title: String, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }
}

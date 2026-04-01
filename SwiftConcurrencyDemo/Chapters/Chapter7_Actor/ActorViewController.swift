import UIKit

// MARK: - 第7章: Actor — 数据隔离
// 知识点:
//   1. actor 是引用类型，内部状态受编译器保护，同一时刻只有一个任务可访问
//   2. 从外部访问 actor 的属性/方法必须用 await（因为可能需要排队等待）
//   3. actor 内部方法之间互相调用不需要 await（同步访问）
//   4. Actor 重入性 (reentrancy)：await 挂起时，其他任务可以进入 actor，状态可能已变
//   5. nonisolated 关键字：标记不需要 actor 隔离的方法/属性（如只读计算属性）
//   6. 对比传统方案：actor 替代了 DispatchQueue + 锁 来保护共享状态

class ActorViewController: UIViewController {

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

        let btn1 = makeButton("不安全的并发计数（class，会出 bug）", action: #selector(demoUnsafeCounter))
        let btn2 = makeButton("Actor 安全计数", action: #selector(demoActorCounter))
        let btn3 = makeButton("Actor 重入性演示", action: #selector(demoReentrancy))
        let btn4 = makeButton("nonisolated 演示", action: #selector(demoNonisolated))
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

    // MARK: - 不安全的 class 计数器

    /// 普通 class 没有隔离保护，并发写入会导致数据竞争
    class UnsafeCounter: @unchecked Sendable {
        var count = 0
        func increment() { count += 1 }
    }

    @objc private func demoUnsafeCounter() {
        log("⚠️ 使用普通 class（无保护），1000 个并发 Task 各 +1")
        let counter = UnsafeCounter()

        Task.detached() {
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<1000 {
                    group.addTask { counter.increment() }
                }
            }
            await MainActor.run {
                // 由于数据竞争，结果通常 < 1000
                self.log("   最终值: \(counter.count)（期望 1000，实际可能不一致）")
            }
        }
    }

    // MARK: - Actor 安全计数器

    /// actor 保证同一时刻只有一个任务可以修改 count
    actor SafeCounter {
        var count = 0

        func increment() {
            count += 1
        }

        func reset() {
            count = 0
        }
    }

    @objc private func demoActorCounter() {
        log("🔒 使用 actor（数据隔离），1000 个并发 Task 各 +1")
        let counter = SafeCounter()

        Task {
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<1000 {
                    group.addTask {
                        // await 是必须的——可能需要排队等待其他任务完成
                        await counter.increment()
                    }
                }
            }
            let finalCount = await counter.count
            log("   最终值: \(finalCount)（始终是 1000 ✅）")
        }
    }

    // MARK: - Actor 重入性

    /// 演示 actor 的重入性问题：await 前后状态可能已被其他任务修改
    actor BankAccount {
        var balance: Int

        init(balance: Int) { self.balance = balance }

        func withdraw(amount: Int) async -> Bool {
            guard balance >= amount else { return false }
            // ⚠️ await 挂起点！此时其他任务可能也在执行 withdraw
            try? await Task.sleep(for: .milliseconds(100))
            // 重入后 balance 可能已被修改，需要再次检查
            guard balance >= amount else { return false }
            balance -= amount
            return true
        }
    }

    @objc private func demoReentrancy() {
        log("🔄 Actor 重入性：余额100，两个任务同时取80")
        let account = BankAccount(balance: 100)

        Task {
            async let w1 = account.withdraw(amount: 80)
            async let w2 = account.withdraw(amount: 80)

            let (r1, r2) = await (w1, w2)
            let finalBalance = await account.balance

            log("   取款1: \(r1 ? "成功" : "失败")")
            log("   取款2: \(r2 ? "成功" : "失败")")
            log("   最终余额: \(finalBalance)")
            log("   💡 因为二次检查，不会透支（只有一个能成功）")
        }
    }

    // MARK: - nonisolated

    actor UserProfile {
        let id: String          // let 属性是不可变的
        var displayName: String

        init(id: String, displayName: String) {
            self.id = id
            self.displayName = displayName
        }

        // nonisolated：不需要隔离保护，因为 id 是 let（不可变）
        // 调用时不需要 await
        nonisolated var profileURL: String {
            "https://example.com/users/\(id)"
        }

        func updateName(_ name: String) {
            displayName = name
        }
    }

    @objc private func demoNonisolated() {
        log("📌 nonisolated 演示")
        let profile = UserProfile(id: "u_42", displayName: "Alice")

        Task {
            // nonisolated 属性不需要 await
            let url = profile.profileURL
            log("   profileURL (nonisolated): \(url)")

            // 普通属性需要 await
            let name = await profile.displayName
            log("   displayName (isolated, 需要 await): \(name)")

            await profile.updateName("Bob")
            log("   更新后 displayName: \(await profile.displayName)")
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

import UIKit

// MARK: - 第8章: MainActor 与全局 Actor
// 知识点:
//   1. @MainActor 确保代码在主线程运行（用于 UI 更新）
//   2. MainActor.run { } —— 从非主线程切回主线程执行闭包
//   3. 全局 Actor (Global Actor) —— 可自定义全局隔离域（如数据库 actor）
//   4. 项目设置 SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor 意味着:
//      所有类/结构体默认被标记为 @MainActor，除非显式标记为 nonisolated
//   5. @MainActor class vs @MainActor func —— 粒度不同的标注方式

class MainActorViewController: UIViewController {

    private let logTextView = UITextView()
    private let statusLabel = UILabel()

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

        let btn1 = makeButton("MainActor.run 演示", action: #selector(demoMainActorRun))
        let btn2 = makeButton("@MainActor 函数演示", action: #selector(demoMainActorFunc))
        let btn3 = makeButton("自定义 GlobalActor 演示", action: #selector(demoGlobalActor))
        let btn4 = makeButton("错误示范: 非主线程更新 UI", action: #selector(demoWrongThread))
        let clearBtn = makeButton("清空日志", action: #selector(clearLog))
        clearBtn.setTitleColor(.systemRed, for: .normal)

        statusLabel.font = .systemFont(ofSize: 16, weight: .medium)
        statusLabel.textAlignment = .center
        statusLabel.text = "状态：等待操作"
        statusLabel.textColor = .systemBlue

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        [btn1, btn2, btn3, btn4, clearBtn, statusLabel, logTextView].forEach { stack.addArrangedSubview($0) }

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    // MARK: - Demo 1: MainActor.run

    @objc private func demoMainActorRun() {
        log("🚀 在 Task.detached 中使用 MainActor.run 更新 UI")
        statusLabel.text = "状态：加载中..."

        Task.detached {
//            await self.log("   detached 任务开始 — \(Thread.current)")
            // 模拟后台工作
            let result = try await NetworkService.fetchPost(id: 5)

            // 切回主线程更新 UI
            await MainActor.run {
                self.statusLabel.text = "状态：加载完成 ✅"
                self.log("   MainActor.run — \(Thread.current)")
                self.log("   结果: \(result.title)")
            }
        }
    }

    // MARK: - Demo 2: @MainActor 标注的函数

    /// @MainActor 函数保证在主线程运行
    @MainActor
    private func updateUI(with text: String) {
        statusLabel.text = text
        log("   @MainActor func — \(Thread.current)")
    }

    @objc private func demoMainActorFunc() {
        log("🚀 从 detached Task 调用 @MainActor 函数")

        Task.detached {
            await self.log("   detached 开始后台工作...")
            try? await Task.sleep(for: .seconds(1))

            // 调用 @MainActor 函数会自动切换到主线程
            await self.updateUI(with: "状态：@MainActor 函数更新 ✅")
            await self.log("   @MainActor 函数调用完成")
        }
    }

    // MARK: - Demo 3: 自定义 GlobalActor

    /// 自定义全局 Actor：所有标记 @DatabaseActor 的代码都在同一个串行队列执行
    @globalActor
    actor DatabaseActor {
        static let shared = DatabaseActor()
        private var storage: [String: String] = [:]

        func save(key: String, value: String) async {
            // 模拟写入延迟
            try? await Task.sleep(for: .milliseconds(200))
            storage[key] = value
        }

        func read(key: String) -> String? {
            storage[key]
        }

        func allKeys() -> [String] {
            Array(storage.keys)
        }
    }

    /// 被 @DatabaseActor 隔离的函数，保证在 DatabaseActor 上执行
    @DatabaseActor
    private func performDatabaseWork() async {
        let db = DatabaseActor.shared
        await db.save(key: "user_name", value: "Alice")
        await db.save(key: "user_age", value: "28")
        let keys = await db.allKeys()
        // 切回主线程打印日志
        await log("   @DatabaseActor 函数中保存了 \(keys.count) 条数据: \(keys)")
    }

    @objc private func demoGlobalActor() {
        log("🗄️ 自定义 @globalActor 演示")
        Task {
            await performDatabaseWork()
            let name = await DatabaseActor.shared.read(key: "user_name")
            log("   读取 user_name: \(name ?? "nil")")
            log("   💡 所有 @DatabaseActor 代码都在同一个隔离域串行执行")
        }
    }

    // MARK: - Demo 4: 错误示范

    @objc private func demoWrongThread() {
        log("⚠️ 对比: 正确 vs 可能出问题的 UI 更新方式")

        // 正确：在 @MainActor 上下文中（ViewController 默认是 MainActor）
        Task {
            try await Task.sleep(for: .seconds(0.5))
            // 这里仍然在 MainActor 上（Task 继承了 actor 上下文）
            statusLabel.text = "状态：Task{} 内更新（安全 ✅）"
//            log("   Task {} 内更新 — \(Thread.current)")
        }

        // 如果用 Task.detached，必须手动回到 MainActor
        Task.detached {
            try? await Task.sleep(for: .seconds(1.0))
            // ❌ 如果直接在这里更新 UI，编译器会报错（Sendable 检查）
            // self.statusLabel.text = "..."  // ← 编译错误

            // ✅ 正确做法：通过 MainActor.run 切回主线程
            await MainActor.run {
                self.statusLabel.text = "状态：detached + MainActor.run（安全 ✅）"
                self.log("   detached + MainActor.run — \(Thread.current)")
            }
        }
    }

    // MARK: - Helpers

    private func log(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logTextView.text += "[\(timestamp)] \(message)\n"
        let bottom = NSRange(location: logTextView.text.count - 1, length: 1)
        logTextView.scrollRangeToVisible(bottom)
    }

    @objc private func clearLog() {
        logTextView.text = ""
        statusLabel.text = "状态：等待操作"
    }

    private func makeButton(_ title: String, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }
}

import UIKit

// MARK: - 第3章: Task 基础
// 知识点:
//   1. Task { }           —— 创建非结构化任务，继承当前 actor 上下文
//   2. Task.detached { }  —— 创建分离任务，不继承 actor 上下文
//   3. TaskPriority       —— .high / .medium / .low / .background 等
//   4. Task 内部可使用 await，外部世界不会被阻塞
//   5. Task {} 在 @MainActor 上下文中创建时，闭包默认也在 MainActor 上执行

/**
await 后底层线程可以变，但必须回到继承的 Actor 上下文里执行；只有 MainActor 会强制固定主线程，其他场景线程都不固定
**/


class TaskBasicViewController: UIViewController {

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

        let btn1 = makeButton("Task { } 演示", action: #selector(demoTask))
        let btn2 = makeButton("Task.detached { } 演示", action: #selector(demoDetached))
        let btn3 = makeButton("TaskPriority 演示", action: #selector(demoPriority))
        let clearBtn = makeButton("清空日志", action: #selector(clearLog))
        clearBtn.setTitleColor(.systemRed, for: .normal)

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        [btn1, btn2, btn3, clearBtn, logTextView].forEach { stack.addArrangedSubview($0) }

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    // MARK: - Demo 1: Task {}

    @objc private func demoTask() {
        log("🚀 创建 Task {} ...")
        // Task {} 继承当前 actor（此处为 MainActor）
        Task {
            log("   Task 开始 — Thread: \(Thread.current)")
            let post = try await NetworkService.fetchPost(id: 3)
            // 因为继承了 MainActor，resume 后仍在主线程
            log("   Task 完成 — Thread: \(Thread.current)")
            log("   结果: \(post.title)")
        }
    }

    // MARK: - Demo 2: Task.detached {}

    @objc private func demoDetached() {
        log("🚀 创建 Task.detached {} ...")
        // Task.detached 不继承 actor，运行在协作线程池上
        Task.detached {
            await self.log("   detached 开始 — Thread: \(Thread.current)")
            let post = try await NetworkService.fetchPost(id: 4)
            // 手动切回主线程更新 UI
            await MainActor.run {
                self.log("   detached 完成 — 切回 MainActor: \(Thread.current)")
                self.log("   结果: \(post.title)")
            }
        }
    }

    // MARK: - Demo 3: TaskPriority

    @objc private func demoPriority() {
        log("🚀 创建不同优先级的 Task ...")

        let priorities: [(name: String, priority: TaskPriority)] = [
            ("background", .background),
            ("low",        .low),
            ("medium",     .medium),
            ("high",       .high),
        ]

        for (name, priority) in priorities {
            Task(priority: priority) {
                // 模拟一点工作
                var sum = 0
                for i in 0..<1_000_000 { sum += i }
                _ = sum
                log("   [\(name)] 完成 — currentPriority: \(Task.currentPriority)")
            }
        }
        log("   （注意：高优先级通常先完成，但不保证严格顺序）")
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

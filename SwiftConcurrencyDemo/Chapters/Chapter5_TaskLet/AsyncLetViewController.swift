import UIKit

// MARK: - 第5章: async let 并发绑定
// 知识点:
//   1. async let 声明会立即开始执行子任务，不会等待
//   2. 在使用变量的地方才需要 await，此时才真正等待结果
//   3. 多个 async let 并行执行，总耗时 ≈ 最慢的那个
//   4. 与串行 await 对比：串行总耗时 = 各任务耗时之和
//   5. async let 适合并发数量固定且编译期已知的场景（对比 TaskGroup）

class AsyncLetViewController: UIViewController {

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

        let btn1 = makeButton("串行 await（逐个等待）", action: #selector(demoSerial))
        let btn2 = makeButton("async let（并行执行）", action: #selector(demoAsyncLet))
        let btn3 = makeButton("async let 实战: 并行请求3个API", action: #selector(demoRealWorld))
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

    // MARK: - Demo 1: 串行 await

    @objc private func demoSerial() {
        log("🐢 串行模式 —— 依次等待3个任务（各1s、2s、1s）")
        Task {
            let start = CFAbsoluteTimeGetCurrent()

            // 串行：上一个完成后才开始下一个
            let r1 = try await NetworkService.simulateWork(seconds: 1, label: "A")
            log("   \(r1)")
            let r2 = try await NetworkService.simulateWork(seconds: 2, label: "B")
            log("   \(r2)")
            let r3 = try await NetworkService.simulateWork(seconds: 1, label: "C")
            log("   \(r3)")

            let total = CFAbsoluteTimeGetCurrent() - start
            log("⏱️ 串行总耗时: \(String(format: "%.2f", total))s（≈4s）")
        }
    }

    // MARK: - Demo 2: async let 并行

    @objc private func demoAsyncLet() {
        log("🚀 并行模式 —— async let 同时启动3个任务")
        Task {
            let start = CFAbsoluteTimeGetCurrent()

            // async let：三个任务同时启动
            async let r1 = NetworkService.simulateWork(seconds: 1, label: "A")
            async let r2 = NetworkService.simulateWork(seconds: 2, label: "B")
            async let r3 = NetworkService.simulateWork(seconds: 1, label: "C")

            // 在使用时 await，等待所有结果
            let results = try await [r1, r2, r3]
            for r in results { log("   \(r)") }

            let total = CFAbsoluteTimeGetCurrent() - start
            log("⏱️ 并行总耗时: \(String(format: "%.2f", total))s（≈2s，取决于最慢的任务）")
        }
    }

    // MARK: - Demo 3: 真实网络请求并行

    @objc private func demoRealWorld() {
        log("🌐 async let 并行请求 Post、Todos、User ...")
        Task {
            let start = CFAbsoluteTimeGetCurrent()

            async let post  = NetworkService.fetchPost(id: 1)
            async let todos = NetworkService.fetchTodos(count: 3)
            async let user  = NetworkService.fetchUser(id: 1)

            do {
                let (p, t, u) = try await (post, todos, user)
                let elapsed = CFAbsoluteTimeGetCurrent() - start
                log("✅ 全部完成，耗时 \(String(format: "%.2f", elapsed))s")
                log("   Post: \(p.title)")
                log("   Todos: \(t.map(\.title).joined(separator: ", "))")
                log("   User: \(u.name) (\(u.email))")
            } catch {
                log("❌ \(error.localizedDescription)")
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

    @objc private func clearLog() { logTextView.text = "" }

    private func makeButton(_ title: String, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }
}

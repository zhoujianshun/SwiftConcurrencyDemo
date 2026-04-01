import UIKit

// MARK: - 第6章: TaskGroup
// 知识点:
//   1. withTaskGroup       —— 创建一组并发子任务，所有子任务完成后才返回
//   2. withThrowingTaskGroup —— 同上，但支持 throws
//   3. group.addTask { }   —— 动态添加子任务（数量可在运行时决定）
//   4. for await result in group —— 按完成顺序迭代子任务结果
//   5. 子任务错误会自动取消其他子任务（throwing 版本）
//   6. async let vs TaskGroup: async let 用于固定数量并发，TaskGroup 用于动态数量

class TaskGroupViewController: UIViewController {

    private let logTextView = UITextView()
    private let progressLabel = UILabel()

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

        let btn1 = makeButton("基础 TaskGroup: 并发获取多个用户", action: #selector(demoBasicGroup))
        let btn2 = makeButton("TaskGroup + 进度追踪", action: #selector(demoGroupWithProgress))
        let btn3 = makeButton("ThrowingTaskGroup 错误处理", action: #selector(demoThrowingGroup))
        let clearBtn = makeButton("清空日志", action: #selector(clearLog))
        clearBtn.setTitleColor(.systemRed, for: .normal)

        progressLabel.font = .monospacedSystemFont(ofSize: 14, weight: .medium)
        progressLabel.textAlignment = .center
        progressLabel.text = "进度: --"

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        [btn1, btn2, btn3, clearBtn, progressLabel, logTextView].forEach { stack.addArrangedSubview($0) }

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    // MARK: - Demo 1: 基础 TaskGroup

    @objc private func demoBasicGroup() {
        log("🚀 withTaskGroup: 并发获取 User #1 ~ #5")
        Task {
            let start = CFAbsoluteTimeGetCurrent()

            // withTaskGroup 的泛型参数是每个子任务的返回类型
            let users = await withTaskGroup(
                of: NetworkService.User?.self,
                returning: [NetworkService.User].self
            ) { group in
                for id in 1...5 {
                    group.addTask {
                        try? await NetworkService.fetchUser(id: id)
                    }
                }
                // 按完成顺序收集结果（不是添加顺序）
                var collected: [NetworkService.User] = []
                for await user in group {
                    if let user { collected.append(user) }
                }
                return collected
            }

            let elapsed = CFAbsoluteTimeGetCurrent() - start
            log("✅ 获取到 \(users.count) 个用户，耗时 \(String(format: "%.2f", elapsed))s")
            for user in users.sorted(by: { $0.id < $1.id }) {
                log("   #\(user.id) \(user.name) — \(user.email)")
            }
        }
    }

    // MARK: - Demo 2: TaskGroup + 进度追踪

    @objc private func demoGroupWithProgress() {
        let total = 8
        log("🚀 TaskGroup + 进度: 并发执行 \(total) 个模拟任务")
        progressLabel.text = "进度: 0/\(total)"

        Task {
            let start = CFAbsoluteTimeGetCurrent()
            var completed = 0

            let results = await withTaskGroup(
                of: String.self,
                returning: [String].self
            ) { group in
                for i in 1...total {
                    group.addTask {
                        let duration = Double.random(in: 0.5...2.0)
                        try? await Task.sleep(for: .seconds(duration))
                        return "任务#\(i) 完成（耗时\(String(format: "%.1f", duration))s）"
                    }
                }

                var collected: [String] = []
                for await result in group {
                    completed += 1
                    collected.append(result)
                    // 实时更新进度
                    progressLabel.text = "进度: \(completed)/\(total)"
                    log("   ✓ \(result)")
                }
                return collected
            }

            let elapsed = CFAbsoluteTimeGetCurrent() - start
            log("✅ 全部 \(results.count) 个任务完成，总耗时 \(String(format: "%.2f", elapsed))s")
            progressLabel.text = "进度: 完成 ✅"
        }
    }

    // MARK: - Demo 3: ThrowingTaskGroup 错误处理

    @objc private func demoThrowingGroup() {
        log("🚀 withThrowingTaskGroup: 演示错误处理")
        Task {
            do {
                let results = try await withThrowingTaskGroup(
                    of: String.self,
                    returning: [String].self
                ) { group in
                    for i in 1...5 {
                        group.addTask {
                            // 模拟第3个任务失败
                            if i == 3 {
                                try await Task.sleep(for: .seconds(0.5))
                                throw DemoError.simulatedFailure(task: i)
                            }
                            let duration = Double.random(in: 0.3...1.0)
                            try await Task.sleep(for: .seconds(duration))
                            return "任务#\(i) OK"
                        }
                    }

                    var collected: [String] = []
                    // 当某个子任务抛错时，group 会自动取消其他还在运行的子任务
                    for try await result in group {
                        collected.append(result)
                        log("   ✓ \(result)")
                    }
                    return collected
                }
                log("✅ 全部完成: \(results)")
            } catch let error as DemoError {
                log("❌ ThrowingTaskGroup 捕获错误: \(error.description)")
                log("   💡 其他未完成的子任务已被自动取消")
            } catch {
                log("❌ \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Helpers

    private enum DemoError: Error {
        case simulatedFailure(task: Int)

        var description: String {
            switch self {
            case .simulatedFailure(let task):
                return "任务#\(task) 模拟失败"
            }
        }
    }

    private func log(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logTextView.text += "[\(timestamp)] \(message)\n"
        let bottom = NSRange(location: logTextView.text.count - 1, length: 1)
        logTextView.scrollRangeToVisible(bottom)
    }

    @objc private func clearLog() {
        logTextView.text = ""
        progressLabel.text = "进度: --"
    }

    private func makeButton(_ title: String, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }
}

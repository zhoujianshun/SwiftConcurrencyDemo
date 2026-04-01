import UIKit

// MARK: - 第4章: Task 取消
// 知识点:
//   1. task.cancel()         —— 从外部取消一个 Task
//   2. Task.isCancelled      —— 在任务内部检查是否被取消（不抛错）
//   3. Task.checkCancellation() —— 如果已取消则抛出 CancellationError
//   4. Swift 的取消是"协作式"的：cancel() 只是设置标记，任务必须主动检查
//   5. Task.sleep 等标准库 API 会自动响应取消

class TaskCancellationViewController: UIViewController {

    private let logTextView = UITextView()
    private let startButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)

    private var runningTask: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupUI()
        updateButtons()
    }

    // MARK: - UI

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        startButton.setTitle("▶️ 启动长时间任务（10步）", for: .normal)
        startButton.addTarget(self, action: #selector(startTask), for: .touchUpInside)

        cancelButton.setTitle("⏹️ 取消任务", for: .normal)
        cancelButton.setTitleColor(.systemRed, for: .normal)
        cancelButton.addTarget(self, action: #selector(cancelTask), for: .touchUpInside)

        let clearBtn = UIButton(type: .system)
        clearBtn.setTitle("清空日志", for: .normal)
        clearBtn.setTitleColor(.systemOrange, for: .normal)
        clearBtn.addTarget(self, action: #selector(clearLog), for: .touchUpInside)

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        let buttonRow = UIStackView(arrangedSubviews: [startButton, cancelButton])
        buttonRow.distribution = .fillEqually
        buttonRow.spacing = 8

        [buttonRow, clearBtn, logTextView].forEach { stack.addArrangedSubview($0) }

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    // MARK: - Demo

    @objc private func startTask() {
        log("🚀 任务开始，共10个步骤，每步耗时1秒")
        runningTask?.cancel()

        runningTask = Task {
            for step in 1...10 {
                // 方式一: 用 checkCancellation() 抛出异常
                // 如果已取消，这里会抛出 CancellationError
                do {
                    try Task.checkCancellation()
                } catch {
                    log("🛑 在第 \(step) 步检测到取消（checkCancellation 抛出异常）")
                    updateButtons()
                    return
                }

                log("   ⏳ 执行第 \(step)/10 步 ...")

                do {
                    // Task.sleep 也会自动响应取消
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    log("🛑 sleep 期间任务被取消（step \(step)）")
                    updateButtons()
                    return
                }

                // 方式二: 用 isCancelled 做非抛出检查
                if Task.isCancelled {
                    log("🛑 在第 \(step) 步检测到取消（isCancelled == true）")
                    updateButtons()
                    return
                }
            }
            log("✅ 全部 10 步完成！")
            updateButtons()
        }
        updateButtons()
    }

    @objc private func cancelTask() {
        log("⚡️ 发送取消信号 ...")
        runningTask?.cancel()
    }

    private func updateButtons() {
        let isRunning = runningTask != nil && !runningTask!.isCancelled
        startButton.isEnabled = !isRunning
        cancelButton.isEnabled = isRunning
    }

    // MARK: - Helpers

    private func log(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logTextView.text += "[\(timestamp)] \(message)\n"
        let bottom = NSRange(location: logTextView.text.count - 1, length: 1)
        logTextView.scrollRangeToVisible(bottom)
    }

    @objc private func clearLog() { logTextView.text = "" }
}

import UIKit

// MARK: - 第10章: AsyncSequence 与 AsyncStream
// 知识点:
//   1. AsyncSequence —— 异步版的 Sequence，元素随时间逐个产出
//   2. for await ... in —— 遍历 AsyncSequence，每次 await 等待下一个元素
//   3. AsyncStream     —— 创建自定义 AsyncSequence 的便捷方式
//   4. AsyncThrowingStream —— 可抛出错误的版本
//   5. continuation.yield(_:) —— 向 stream 中推送元素
//   6. continuation.finish()  —— 标记 stream 结束
//   7. 典型场景: 定时器、WebSocket 消息、传感器数据、进度通知

class AsyncSequenceViewController: UIViewController {

    private let logTextView = UITextView()
    private let progressLabel = UILabel()
    private var currentTask: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupUI()
    }

    deinit {
        currentTask?.cancel()
    }

    // MARK: - UI

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        let btn1 = makeButton("AsyncStream 倒计时", action: #selector(demoCountdown))
        let btn2 = makeButton("AsyncStream 模拟股票行情", action: #selector(demoStockTicker))
        let btn3 = makeButton("URLSession.bytes 逐行读取", action: #selector(demoURLBytes))
        let btn4 = makeButton("AsyncStream 桥接 NotificationCenter", action: #selector(demoNotification))
        let stopBtn = makeButton("停止当前任务", action: #selector(stopTask))
        stopBtn.setTitleColor(.systemOrange, for: .normal)
        let clearBtn = makeButton("清空日志", action: #selector(clearLog))
        clearBtn.setTitleColor(.systemRed, for: .normal)

        progressLabel.font = .monospacedSystemFont(ofSize: 18, weight: .bold)
        progressLabel.textAlignment = .center
        progressLabel.text = "--"
        progressLabel.textColor = .systemBlue

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        let row = UIStackView(arrangedSubviews: [stopBtn, clearBtn])
        row.distribution = .fillEqually
        row.spacing = 8

        [btn1, btn2, btn3, btn4, row, progressLabel, logTextView].forEach { stack.addArrangedSubview($0) }

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    // MARK: - Demo 1: AsyncStream 倒计时

    /// 创建一个倒计时 AsyncStream
    private func countdown(from start: Int) -> AsyncStream<Int> {
        AsyncStream { continuation in
            Task {
                for i in stride(from: start, through: 0, by: -1) {
                    try? await Task.sleep(for: .seconds(1))
                    continuation.yield(i)
                }
                continuation.finish()
            }
        }
    }

    @objc private func demoCountdown() {
        stopCurrentTask()
        log("⏱️ AsyncStream 倒计时 5→0")

        currentTask = Task {
            for await value in countdown(from: 5) {
                progressLabel.text = "\(value)"
                log("   倒计时: \(value)")
            }
            progressLabel.text = "🎉 完成！"
            log("   ✅ Stream 结束 (finish 被调用)")
        }
    }

    // MARK: - Demo 2: 模拟实时股票行情

    struct StockPrice: Sendable {
        let symbol: String
        let price: Double
        let change: Double
    }

    private func stockTicker(symbol: String, basePrice: Double) -> AsyncStream<StockPrice> {
        AsyncStream { continuation in
            // onTermination 在 stream 被取消或结束时调用
            continuation.onTermination = { @Sendable _ in
                print("[StockTicker] \(symbol) stream terminated")
            }

            Task {
                for _ in 0..<20 {
                    guard !Task.isCancelled else { break }
                    let change = Double.random(in: -2.0...2.0)
                    let price = basePrice + change
                    continuation.yield(StockPrice(symbol: symbol, price: price, change: change))
                    try? await Task.sleep(for: .milliseconds(800))
                }
                continuation.finish()
            }
        }
    }

    @objc private func demoStockTicker() {
        stopCurrentTask()
        log("📈 模拟股票行情 (AAPL)，每0.8秒更新")

        currentTask = Task {
            for await tick in stockTicker(symbol: "AAPL", basePrice: 150.0) {
                let arrow = tick.change >= 0 ? "📈" : "📉"
                let priceStr = String(format: "%.2f", tick.price)
                let changeStr = String(format: "%+.2f", tick.change)
                progressLabel.text = "\(tick.symbol) $\(priceStr)"
                log("   \(arrow) \(tick.symbol) $\(priceStr) (\(changeStr))")
            }
            log("   ✅ 行情 stream 结束")
        }
    }

    // MARK: - Demo 3: URLSession.bytes 逐行读取

    @objc private func demoURLBytes() {
        stopCurrentTask()
        log("🌐 URLSession.bytes 逐行读取（前5行）")

        currentTask = Task {
            do {
                let url = URL(string: "https://jsonplaceholder.typicode.com/posts")!
                let (bytes, _) = try await URLSession.shared.bytes(from: url)

                // bytes.lines 是一个 AsyncSequence<String>
                var lineCount = 0
                for try await line in bytes.lines {
                    lineCount += 1
                    let preview = String(line.prefix(60))
                    log("   第\(lineCount)行: \(preview)...")
                    if lineCount >= 5 { break }
                }
                log("   ✅ 读取了 \(lineCount) 行")
                log("   💡 bytes.lines 是系统提供的 AsyncSequence")
            } catch {
                log("   ❌ \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Demo 4: 桥接 NotificationCenter

    /// 将 NotificationCenter 转为 AsyncStream
    private func notifications(named name: Notification.Name) -> AsyncStream<Notification> {
        AsyncStream { continuation in
            let observer = NotificationCenter.default.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { notification in
                continuation.yield(notification)
            }

            continuation.onTermination = { @Sendable _ in
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }

    static let demoNotificationName = Notification.Name("DemoStockUpdate")

    @objc private func demoNotification() {
        stopCurrentTask()
        log("🔔 AsyncStream 桥接 NotificationCenter")
        log("   监听中... 3秒后自动发送3条通知")

        currentTask = Task {
            // 启动一个后台任务发送通知
            Task {
                for i in 1...3 {
                    try? await Task.sleep(for: .seconds(1))
                    NotificationCenter.default.post(
                        name: Self.demoNotificationName,
                        object: nil,
                        userInfo: ["message": "第 \(i) 条通知", "index": i]
                    )
                }
            }

            // for await 监听通知
            for await notification in notifications(named: Self.demoNotificationName) {
                if let msg = notification.userInfo?["message"] as? String,
                   let idx = notification.userInfo?["index"] as? Int {
                    log("   📨 收到: \(msg)")
                    progressLabel.text = "通知 #\(idx)"
                    if idx >= 3 { break }
                }
            }
            log("   ✅ 通知监听结束")
        }
    }

    // MARK: - Helpers

    @objc private func stopTask() {
        stopCurrentTask()
        log("⏹️ 任务已停止")
    }

    private func stopCurrentTask() {
        currentTask?.cancel()
        currentTask = nil
    }

    private func log(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logTextView.text += "[\(timestamp)] \(message)\n"
        let bottom = NSRange(location: logTextView.text.count - 1, length: 1)
        logTextView.scrollRangeToVisible(bottom)
    }

    @objc private func clearLog() {
        logTextView.text = ""
        progressLabel.text = "--"
    }

    private func makeButton(_ title: String, action: Selector) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }
}

import UIKit

// MARK: - 第1章: async / await 入门
// 知识点:
//   1. async 函数的定义 —— 在函数签名后加 async（可同时加 throws）
//   2. 调用 async 函数必须用 await 关键字
//   3. await 是一个"挂起点"，线程会被释放去做其他事，等结果回来后恢复执行
//   4. 对比传统 completion handler，async/await 让异步代码像同步代码一样线性阅读

class AsyncAwaitViewController: UIViewController {

    private let logTextView = UITextView()
    private let callbackButton = UIButton(type: .system)
    private let asyncButton = UIButton(type: .system)
    private let clearButton = UIButton(type: .system)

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

        callbackButton.setTitle("回调方式获取数据", for: .normal)
        callbackButton.addTarget(self, action: #selector(fetchWithCallback), for: .touchUpInside)

        asyncButton.setTitle("async/await 方式获取数据", for: .normal)
        asyncButton.addTarget(self, action: #selector(fetchWithAsync), for: .touchUpInside)

        clearButton.setTitle("清空日志", for: .normal)
        clearButton.setTitleColor(.systemRed, for: .normal)
        clearButton.addTarget(self, action: #selector(clearLog), for: .touchUpInside)

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        let buttonRow = UIStackView(arrangedSubviews: [callbackButton, asyncButton])
        buttonRow.axis = .horizontal
        buttonRow.distribution = .fillEqually
        buttonRow.spacing = 8

        stack.addArrangedSubview(buttonRow)
        stack.addArrangedSubview(clearButton)
        stack.addArrangedSubview(logTextView)

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    // MARK: - 方式一: 传统回调

    @objc private func fetchWithCallback() {
        log("📡 [Callback] 开始请求 post #1 ...")
        let start = CFAbsoluteTimeGetCurrent()

        // 传统回调：嵌套层次深，错误处理分散
        NetworkService.fetchPostWithCallback(id: 1) { [weak self] result in
            DispatchQueue.main.async {
                let elapsed = CFAbsoluteTimeGetCurrent() - start
                switch result {
                case .success(let post):
                    self?.log("✅ [Callback] 耗时 \(String(format: "%.2f", elapsed))s")
                    self?.log("   标题: \(post.title)")
                case .failure(let error):
                    self?.log("❌ [Callback] 错误: \(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - 方式二: async / await

    @objc private func fetchWithAsync() {
        log("📡 [async/await] 开始请求 post #1 ...")
        let start = CFAbsoluteTimeGetCurrent()

        // 在 UIKit 中调用 async 函数，需要用 Task 创建异步上下文
        Task {
            do {
                // await 是挂起点：当前线程被释放，网络请求完成后恢复
                let post = try await NetworkService.fetchPost(id: 1)
                let elapsed = CFAbsoluteTimeGetCurrent() - start
                // 由于 ViewController 默认是 @MainActor，这里自动回到主线程
                log("✅ [async/await] 耗时 \(String(format: "%.2f", elapsed))s")
                log("   标题: \(post.title)")
            } catch {
                log("❌ [async/await] 错误: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Log

    private func log(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logTextView.text += "[\(timestamp)] \(message)\n"
        let bottom = NSRange(location: logTextView.text.count - 1, length: 1)
        logTextView.scrollRangeToVisible(bottom)
    }

    @objc private func clearLog() {
        logTextView.text = ""
    }
}

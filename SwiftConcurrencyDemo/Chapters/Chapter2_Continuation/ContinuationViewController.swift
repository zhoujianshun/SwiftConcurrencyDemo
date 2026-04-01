import UIKit

// MARK: - 第2章: Continuation 桥接
// 知识点:
//   1. withCheckedContinuation        —— 桥接非抛出的回调 API
//   2. withCheckedThrowingContinuation —— 桥接可能失败的回调 API
//   3. continuation.resume(returning:) / resume(throwing:) 必须且只能调用一次
//   4. "Checked" 版本会在运行时检测是否恰好调用了一次 resume，开发阶段推荐使用

class ContinuationViewController: UIViewController {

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

        let btn1 = makeButton("withCheckedThrowingContinuation 桥接", action: #selector(demoBridging))
        let btn2 = makeButton("模拟一个旧 delegate 桥接", action: #selector(demoDelegateBridging))
        let clearBtn = makeButton("清空日志", action: #selector(clearLog))
        clearBtn.setTitleColor(.systemRed, for: .normal)

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        stack.addArrangedSubview(btn1)
        stack.addArrangedSubview(btn2)
        stack.addArrangedSubview(clearBtn)
        stack.addArrangedSubview(logTextView)

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
        ])
    }

    // MARK: - Demo 1: 将 callback API 桥接为 async

    /// 把 NetworkService 的 callback 版本包装成 async/throws
    private func fetchPostAsync(id: Int) async throws -> NetworkService.Post {
        // withCheckedThrowingContinuation 会创建一个 continuation 对象
        // 你必须在回调里调用恰好一次 resume
        try await withCheckedThrowingContinuation { continuation in
            NetworkService.fetchPostWithCallback(id: id) { result in
                switch result {
                case .success(let post):
                    continuation.resume(returning: post)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    @objc private func demoBridging() {
        log("📡 使用 withCheckedThrowingContinuation 桥接回调 API ...")
        Task {
            do {
                let post = try await fetchPostAsync(id: 2)
                log("✅ 桥接成功！标题: \(post.title)")
            } catch {
                log("❌ 桥接失败: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Demo 2: 模拟 delegate 式回调的桥接

    /// 模拟一个"旧式 delegate"风格的异步操作
    private class LegacyImageLoader {
        var onComplete: ((String) -> Void)?

        func loadImage(named name: String) {
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.onComplete?("模拟加载完成: \(name) (200x200 px)")
            }
        }
    }

    /// 用 withCheckedContinuation（非 throwing）桥接
    private func loadImageAsync(named name: String) async -> String {
        await withCheckedContinuation { continuation in
            let loader = LegacyImageLoader()
            loader.onComplete = { result in
                continuation.resume(returning: result)
            }
            loader.loadImage(named: name)
        }
    }

    @objc private func demoDelegateBridging() {
        log("🖼️ 使用 withCheckedContinuation 桥接 delegate 回调 ...")
        Task {
            let result = await loadImageAsync(named: "avatar.png")
            log("✅ \(result)")
        }
    }

    // MARK: - Log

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

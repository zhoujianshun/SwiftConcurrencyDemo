import UIKit

// MARK: - 第13章: nonisolated 深入理解
//
// ━━━ 核心概念 ━━━
//
// 「隔离 (isolated)」意味着：这段代码被某个 actor 保护，同一时刻只有一个任务能访问。
// 「nonisolated」意味着：这段代码不属于任何 actor，可以在任意并发上下文中同步调用。
//
// nonisolated 有两个主要使用场景:
//
// ┌──────────────────────────────────────────────────────────┐
// │ 场景 A: actor 内部                                       │
// │   actor 的成员默认被该 actor 隔离。                        │
// │   nonisolated 让某些成员"退出"隔离 → 外部调用不需要 await   │
// │   前提: 只能访问不可变状态 (let) 或不访问 actor 状态        │
// ├──────────────────────────────────────────────────────────┤
// │ 场景 B: SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor 环境下  │
// │   所有类型默认被 @MainActor 隔离。                         │
// │   nonisolated 让某些函数/属性"退出" MainActor              │
// │   → 可以在后台线程执行，不阻塞主线程                        │
// └──────────────────────────────────────────────────────────┘

class NonisolatedViewController: UIViewController {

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
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false

        let btn1 = makeButton("场景1: Actor 内 — 有无 nonisolated 的区别", action: #selector(demo1))
        let btn2 = makeButton("场景2: Actor 遵守协议必须 nonisolated", action: #selector(demo2))
        let btn3 = makeButton("场景3: MainActor 隔离下用 nonisolated 退出", action: #selector(demo3))
        let btn4 = makeButton("场景4: nonisolated 不能访问可变状态", action: #selector(demo4))
        let btn5 = makeButton("场景5: 实际项目中的典型用法", action: #selector(demo5))
        let clearBtn = makeButton("清空日志", action: #selector(clearLog))
        clearBtn.setTitleColor(.systemRed, for: .normal)

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 12.5, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        [btn1, btn2, btn3, btn4, btn5, clearBtn, logTextView].forEach { stack.addArrangedSubview($0) }

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
        ])
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - 场景 1: Actor 内部 — 有无 nonisolated 的区别
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    actor Temperature {
        let unit: String         // ← let: 不可变，初始化后永远不变
        var currentValue: Double // ← var: 可变，需要 actor 保护

        init(unit: String, value: Double) {
            self.unit = unit
            self.currentValue = value
        }

        // ✅ 普通成员: 被 actor 隔离，外部调用需要 await
        func update(to value: Double) {
            currentValue = value
        }

        // ✅ nonisolated: 只访问 let 属性，不需要 actor 保护
        // 外部调用时不需要 await，可以同步调用
        nonisolated var unitSymbol: String {
            switch unit {
            case "celsius": return "°C"
            case "fahrenheit": return "°F"
            default: return unit
            }
        }

        // ✅ nonisolated func: 同理，只用到 let 属性
        nonisolated func describe() -> String {
            "温度计（单位: \(unitSymbol)）"
        }
    }

    @objc private func demo1() {
        log("═══ 场景1: Actor 内有无 nonisolated 的区别 ═══")

        let temp = Temperature(unit: "celsius", value: 25.0)

        // nonisolated 成员 → 同步调用，不需要 await
        let symbol = temp.unitSymbol
        let desc = temp.describe()
        log("   ✅ temp.unitSymbol = \"\(symbol)\"  ← 不需要 await")
        log("   ✅ temp.describe() = \"\(desc)\" ← 不需要 await")

        Task {
            // isolated 成员 → 必须 await
            let value = await temp.currentValue
            log("   🔒 await temp.currentValue = \(value)  ← 需要 await")

            await temp.update(to: 30.0)
            log("   🔒 await temp.update(to: 30) ← 需要 await")
            log("   更新后: \(await temp.currentValue)\(symbol)")

            log("")
            log("   💡 总结:")
            log("   · nonisolated → 只读不可变数据，同步调用")
            log("   · 默认 isolated → 涉及可变状态，await 排队")
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - 场景 2: Actor 遵守协议需要 nonisolated
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    // 问题: CustomStringConvertible 的 description 是同步属性
    // actor 的成员默认需要 await（异步访问），与协议签名不匹配
    // 解决: 用 nonisolated 标记，让它变成同步的

    actor Student: CustomStringConvertible {
        let id: Int
        let name: String     // ← let，不可变
        var score: Int       // ← var，可变

        init(id: Int, name: String, score: Int) {
            self.id = id
            self.name = name
            self.score = score
        }

        // ❌ 如果不加 nonisolated，编译器报错:
        //    "Actor-isolated property 'description' cannot be used
        //     to satisfy nonisolated protocol requirement"
        //
        // ✅ 加上 nonisolated，只访问 let 属性 → 安全
        nonisolated var description: String {
            "Student(id: \(id), name: \(name))"
            // ⚠️ 注意: 这里不能访问 score，因为 score 是 var（被 actor 隔离）
        }
        
        var customDescription: String {
            "Student(id: \(id), name: \(name), score: \(score)"
            // ⚠️ 注意: 这里不能访问 score，因为 score 是 var（被 actor 隔离）
        }

        func updateScore(_ newScore: Int) {
            score = newScore
        }
    }

    // 同理: Hashable / Equatable 也需要 nonisolated
    actor CacheKey: Hashable {
        let identifier: String

        init(_ identifier: String) {
            self.identifier = identifier
        }

        // Hashable 的 hash(into:) 是同步方法
        nonisolated func hash(into hasher: inout Hasher) {
            hasher.combine(identifier)
        }

        // Equatable 的 == 也是同步方法
        nonisolated static func == (lhs: CacheKey, rhs: CacheKey) -> Bool {
            lhs.identifier == rhs.identifier
        }
    }

    @objc private func demo2() {
        log("═══ 场景2: Actor 遵守协议 ═══")

        let student = Student(id: 1, name: "Alice", score: 95)

        // description 是 nonisolated → 可以同步调用
        log("   ✅ student.description = \"\(student)\"")
        log("   ← 因为 nonisolated，print(student) 可以直接用")

        let key1 = CacheKey("page_1")
        let key2 = CacheKey("page_1")
        log("   ✅ CacheKey 相等性: \(key1 == key2)")
        log("   ← Hashable/Equatable 必须用 nonisolated 实现")

        log("")
        log("   💡 常见需要 nonisolated 的协议:")
        log("   · CustomStringConvertible (description)")
        log("   · Hashable (hash(into:))")
        log("   · Equatable (==)")
        log("   · Codable (encode(to:), init(from:))")
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - 场景 3: MainActor 默认隔离下的 nonisolated
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    // 本项目设置了 SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor
    // 这意味着所有类/结构体的成员默认都是 @MainActor
    // 如果一个纯计算函数不需要在主线程运行 → 用 nonisolated 退出

    // 这个 struct 默认所有成员都是 @MainActor（因为项目设置）
    struct MathHelper {
        // ❌ 默认是 @MainActor，如果在后台线程调用会报错

        // ✅ nonisolated: 纯计算，不涉及 UI，不需要主线程
        nonisolated static func fibonacci(_ n: Int) -> Int {
            guard n > 1 else { return n }
            var a = 0, b = 1
            for _ in 2...n {
                let temp = a + b
                a = b
                b = temp
            }
            return b
        }

        nonisolated static func isPrime(_ n: Int) -> Bool {
            guard n >= 2 else { return false }
            guard n > 3 else { return true }
            for i in 2...Int(Double(n).squareRoot()) {
                if n % i == 0 { return false }
            }
            return true
        }
    }

    @objc private func demo3() {
        log("═══ 场景3: MainActor 默认隔离 + nonisolated ═══")
        log("   项目设置: SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor")
        log("   → 所有类型的成员默认在主线程执行")
        log("")

        // 在 detached（非主线程）中调用 nonisolated 函数
        Task.detached {
            let start = CFAbsoluteTimeGetCurrent()

            // ✅ nonisolated 函数可以在任意线程调用
            let fib30 = MathHelper.fibonacci(30)
            let elapsed = CFAbsoluteTimeGetCurrent() - start

            await self.log("   ✅ 后台线程: fib(30) = \(fib30)")
            await self.log("   Thread: \(Thread.current)")
            await self.log("   耗时: \(String(format: "%.4f", elapsed))s")
            await self.log("")

            // 找 100 以内的素数（在后台线程执行）
            let primes = (2...100).filter { MathHelper.isPrime($0) }
            await self.log("   ✅ 后台线程: 100以内素数 = \(primes)")
            await self.log("")
            await self.log("   💡 如果不加 nonisolated:")
            await self.log("   · 函数默认 @MainActor，必须在主线程运行")
            await self.log("   · 在 Task.detached 中调用需要 await")
            await self.log("   · 耗时计算会卡住主线程/UI")
            await self.log("   加了 nonisolated:")
            await self.log("   · 退出 MainActor，可在任意线程同步调用")
            await self.log("   · 不会阻塞 UI ✅")
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - 场景 4: nonisolated 的限制 — 不能访问可变状态
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    actor ShoppingCart {
        let cartId: String
        var items: [String] = []
        var totalPrice: Double = 0

        init(cartId: String) { self.cartId = cartId }

        // ✅ nonisolated — 只访问 let 属性
        nonisolated var shareLink: String {
            "https://shop.com/cart/\(cartId)"
        }

        // ❌ 以下代码编译不过（已注释）:
        // nonisolated var itemCount: Int {
        //     items.count   // ← 编译错误！items 是 var，被 actor 隔离
        // }
        //
        // nonisolated func summary() -> String {
        //     "共 \(items.count) 件，总价 \(totalPrice)"  // ← 编译错误！
        // }

        // ✅ 需要访问可变状态 → 保持 isolated（不加 nonisolated）
        func itemCount() -> Int {
            items.count
        }

        func addItem(_ item: String, price: Double) {
            items.append(item)
            totalPrice += price
        }
    }

    @objc private func demo4() {
        log("═══ 场景4: nonisolated 的限制 ═══")

        let cart = ShoppingCart(cartId: "cart_001")

        // nonisolated → 同步访问
        log("   ✅ cart.shareLink = \(cart.shareLink)")
        log("   ← nonisolated，只读 let cartId")

        Task {
            await cart.addItem("Swift 编程", price: 59.0)
            await cart.addItem("并发编程", price: 79.0)

            let count = await cart.itemCount()
            log("   🔒 await cart.itemCount() = \(count)")
            log("   ← isolated，需要 await（因为读 var items）")

            log("")
            log("   💡 编译器规则:")
            log("   · nonisolated 只能访问 let 属性和其他 nonisolated 成员")
            log("   · 不能访问 var 属性（被 actor 隔离保护）")
            log("   · 不能调用其他 isolated 方法")
            log("   · 这是编译器帮你防止数据竞争！")
        }
    }

    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    // MARK: - 场景 5: 实际项目中的典型用法
    // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    /// 真实项目中的网络层 actor
    actor APIClient {
        let baseURL: String
        let apiKey: String
        var requestCount: Int = 0

        init(baseURL: String, apiKey: String) {
            self.baseURL = baseURL
            self.apiKey = apiKey
        }

        // nonisolated: 构建 URL 是纯计算，不需要隔离
        nonisolated func buildURL(path: String) -> URL? {
            URL(string: "\(baseURL)\(path)")
        }

        // nonisolated: 构建请求头也是纯计算（只用到 let apiKey）
        nonisolated func authHeaders() -> [String: String] {
            ["Authorization": "Bearer \(apiKey)", "Content-Type": "application/json"]
        }

        // isolated: 涉及修改 requestCount
        func fetch(path: String) async throws -> Data {
            requestCount += 1
            guard let url = buildURL(path: path) else {
                throw URLError(.badURL)
            }
            var request = URLRequest(url: url)
            for (key, value) in authHeaders() {
                request.setValue(value, forHTTPHeaderField: key)
            }
            let (data, _) = try await URLSession.shared.data(for: request)
            return data
        }
    }

    /// ViewModel 示例 (在 MainActor 默认隔离环境下)
    struct UserViewModel {
        let userId: Int
        let displayName: String

        // 默认 @MainActor（因为项目设置）
        func showInUI() {
            print("在主线程显示: \(displayName)")
        }

        // nonisolated: JSON 序列化不需要主线程
        nonisolated func toJSON() -> [String: Any] {
            ["id": userId, "name": displayName]
        }

        // nonisolated: 数据格式化不需要主线程
        nonisolated func formattedName() -> String {
            displayName.uppercased()
        }
    }

    @objc private func demo5() {
        log("═══ 场景5: 实际项目典型用法 ═══")
        log("")
        log("📡 APIClient (actor):")

        let client = APIClient(
            baseURL: "https://jsonplaceholder.typicode.com",
            apiKey: "demo_key_123"
        )

        // nonisolated 方法可以同步调用
        let url = client.buildURL(path: "/posts/1")
        let headers = client.authHeaders()
        log("   ✅ buildURL (nonisolated): \(url?.absoluteString ?? "nil")")
        log("   ✅ authHeaders (nonisolated): \(headers["Authorization"] ?? "")")
        log("   ← 不需要 await，因为只读 let baseURL / apiKey")

        Task {
            // 发请求需要 await（修改了 requestCount）
            if let data = try? await client.fetch(path: "/posts/1") {
                log("   🔒 fetch (isolated): 收到 \(data.count) bytes")
            }
            let count = await client.requestCount
            log("   🔒 requestCount (isolated): \(count)")

            log("")
            log("📱 UserViewModel (MainActor 默认隔离):")
            let vm = UserViewModel(userId: 42, displayName: "Alice")

            // nonisolated 方法可以在后台调用
            Task.detached {
                let json = vm.toJSON()
                let name = vm.formattedName()
                await self.log("   ✅ toJSON (nonisolated, 后台): \(json)")
                await self.log("   ✅ formattedName (nonisolated, 后台): \(name)")
                await self.log("   ← 不阻塞主线程")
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
        btn.titleLabel?.font = .systemFont(ofSize: 14)
        btn.addTarget(self, action: action, for: .touchUpInside)
        return btn
    }
}

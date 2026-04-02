import UIKit

class ViewController: UIViewController {

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)

    private let chapters: [(title: String, subtitle: String, vcType: UIViewController.Type)] = [
        ("1. async / await", "异步函数的定义与调用，对比回调写法", AsyncAwaitViewController.self),
        ("2. Continuation", "将回调 API 桥接为 async 函数", ContinuationViewController.self),
        ("3. Task 基础", "Task 创建、detached、优先级", TaskBasicViewController.self),
        ("4. Task 取消", "协作式取消与 isCancelled / checkCancellation", TaskCancellationViewController.self),
        ("5. async let", "并发绑定，多任务并行执行", AsyncLetViewController.self),
        ("6. TaskGroup", "动态并发任务与结果收集", TaskGroupViewController.self),
        ("7. Actor", "数据隔离、安全计数器、重入性、nonisolated", ActorViewController.self),
        ("8. MainActor", "MainActor.run、@MainActor、自定义 GlobalActor", MainActorViewController.self),
        ("9. Sendable", "Sendable 协议、@Sendable 闭包、@unchecked Sendable", SendableViewController.self),
        ("10. AsyncSequence", "AsyncStream、倒计时、股票行情、通知桥接", AsyncSequenceViewController.self),
        ("11. 综合实战", "图片搜索: 防抖+并发下载+Actor缓存+取消", ImageSearchViewController.self),
        ("12. 综合实战:书城", "书城", BookStoreViewController.self),
        ("13. nonisolated 深入", "5大场景理解 nonisolated 的作用", NonisolatedViewController.self),
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Swift Concurrency"
        setupTableView()
    }

    private func setupTableView() {
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "Cell")
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }
}

extension ViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        chapters.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "Cell", for: indexPath)
        let chapter = chapters[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = chapter.title
        content.secondaryText = chapter.subtitle
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let chapter = chapters[indexPath.row]
        let vc = chapter.vcType.init()
        vc.title = chapter.title
        navigationController?.pushViewController(vc, animated: true)
    }
}

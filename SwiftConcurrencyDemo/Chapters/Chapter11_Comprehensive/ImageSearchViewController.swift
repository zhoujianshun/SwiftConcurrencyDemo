import UIKit

// MARK: - 第11章: 综合实战 — 图片搜索
// 综合运用:
//   - async/await: 网络请求
//   - Task: 管理搜索任务生命周期
//   - Task 取消: 输入变化时取消旧搜索（防抖）
//   - actor: 图片缓存（线程安全）
//   - TaskGroup: 并发下载多张图片
//   - AsyncStream: 搜索建议的实时推送（模拟）
//   - MainActor: UI 更新
//   - Sendable: 跨并发域传递数据

class ImageSearchViewController: UIViewController {

    private let searchBar = UISearchBar()
    private let collectionView: UICollectionView
    private let statusLabel = UILabel()
    private let logTextView = UITextView()

    private var images: [ImageItem] = []
    private var searchTask: Task<Void, Never>?

    private let imageCache = ImageCache()

    // MARK: - Models

    struct ImageItem: Sendable {
        let id: Int
        let url: String
        let title: String
        var image: UIImage?
    }

    // MARK: - Actor 缓存

    /// 用 actor 实现线程安全的图片内存缓存
    actor ImageCache {
        private var cache: [String: UIImage] = [:]
        private var hitCount = 0
        private var missCount = 0

        func get(_ url: String) -> UIImage? {
            if let img = cache[url] {
                hitCount += 1
                return img
            }
            missCount += 1
            return nil
        }

        func set(_ url: String, image: UIImage) {
            cache[url] = image
        }

        func stats() -> String {
            "缓存: \(cache.count)张, 命中:\(hitCount), 未命中:\(missCount)"
        }

        func clear() {
            cache.removeAll()
            hitCount = 0
            missCount = 0
        }
    }

    // MARK: - Init

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 100, height: 130)
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        searchTask?.cancel()
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupUI()
        performSearch("nature")
    }

    // MARK: - UI

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        searchBar.placeholder = "搜索图片（输入后自动防抖搜索）"
        searchBar.delegate = self
        searchBar.searchBarStyle = .minimal

        statusLabel.font = .systemFont(ofSize: 13)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center
        statusLabel.text = "输入关键词搜索"

        collectionView.backgroundColor = .systemGroupedBackground
        collectionView.layer.cornerRadius = 8
        collectionView.dataSource = self
        collectionView.register(ImageCell.self, forCellWithReuseIdentifier: ImageCell.id)

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        let cacheBtn = UIButton(type: .system)
        cacheBtn.setTitle("清除缓存", for: .normal)
        cacheBtn.setTitleColor(.systemOrange, for: .normal)
        cacheBtn.addTarget(self, action: #selector(clearCache), for: .touchUpInside)

        let clearBtn = UIButton(type: .system)
        clearBtn.setTitle("清空日志", for: .normal)
        clearBtn.setTitleColor(.systemRed, for: .normal)
        clearBtn.addTarget(self, action: #selector(clearLog), for: .touchUpInside)

        let btnRow = UIStackView(arrangedSubviews: [cacheBtn, clearBtn])
        btnRow.distribution = .fillEqually

        [searchBar, statusLabel, collectionView, btnRow, logTextView].forEach {
            stack.addArrangedSubview($0)
        }

        // 给 collectionView 和 logTextView 设定比例
        collectionView.heightAnchor.constraint(equalToConstant: 280).isActive = true

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
    }

    // MARK: - 搜索（防抖 + 取消）

    private func performSearch(_ query: String) {
        // 取消旧的搜索任务（体现 Task 取消）
        searchTask?.cancel()

        guard !query.isEmpty else {
            images = []
            collectionView.reloadData()
            statusLabel.text = "请输入搜索关键词"
            return
        }

        log("🔍 搜索: \"\(query)\"")
        statusLabel.text = "搜索中..."

        searchTask = Task {
            // 防抖：等待 0.5 秒，如果期间被取消（用户继续输入），则不执行
            do {
                try await Task.sleep(for: .milliseconds(500))
            } catch {
                log("   ⏹️ 搜索被取消（防抖）")
                return
            }

            let start = CFAbsoluteTimeGetCurrent()

            // 模拟搜索 API 返回图片 URL 列表
            let searchResults = generateMockResults(for: query)
            log("   📋 找到 \(searchResults.count) 个结果，开始并发下载")

            // TaskGroup 并发下载图片
            let downloadedItems = await withTaskGroup(
                of: ImageItem.self,
                returning: [ImageItem].self
            ) { group in
                for item in searchResults {
                    group.addTask { [imageCache] in
                        // 先检查缓存（actor 保证线程安全）
                        if let cached = await imageCache.get(item.url) {
                            return ImageItem(id: item.id, url: item.url, title: item.title, image: cached)
                        }

                        // 下载图片
                        guard !Task.isCancelled else {
                            return item
                        }

                        do {
                            let url = URL(string: item.url)!
                            let (data, _) = try await URLSession.shared.data(from: url)
                            if let img = UIImage(data: data) {
                                await imageCache.set(item.url, image: img)
                                return ImageItem(id: item.id, url: item.url, title: item.title, image: img)
                            }
                        } catch {
                            // 忽略单张下载失败
                        }
                        return item
                    }
                }

                var results: [ImageItem] = []
                for await item in group {
                    results.append(item)
                }
                return results.sorted { $0.id < $1.id }
            }

            guard !Task.isCancelled else { return }

            let elapsed = CFAbsoluteTimeGetCurrent() - start
            images = downloadedItems
            collectionView.reloadData()

            let successCount = downloadedItems.filter { $0.image != nil }.count
            let cacheStats = await imageCache.stats()
            statusLabel.text = "\(successCount)/\(downloadedItems.count) 张加载成功"
            log("   ✅ 搜索完成，耗时 \(String(format: "%.2f", elapsed))s")
            log("   📊 \(cacheStats)")
        }
    }

    // MARK: - Mock Data

    private func generateMockResults(for query: String) -> [ImageItem] {
        // 使用 picsum.photos 生成随机图片
        let seed = abs(query.hashValue) % 1000
        return (0..<6).map { i in
            ImageItem(
                id: i,
                url: "https://picsum.photos/seed/\(seed + i)/200/200",
                title: "\(query) #\(i + 1)"
            )
        }
    }

    // MARK: - Actions

    @objc private func clearCache() {
        Task {
            await imageCache.clear()
            log("🗑️ 缓存已清除")
            statusLabel.text = "缓存已清除"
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
}

// MARK: - UISearchBarDelegate

extension ImageSearchViewController: UISearchBarDelegate {
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        performSearch(searchText)
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }
}

// MARK: - UICollectionView

extension ImageSearchViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        images.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ImageCell.id, for: indexPath) as! ImageCell
        let item = images[indexPath.item]
        cell.configure(with: item)
        return cell
    }
}

// MARK: - ImageCell

private class ImageCell: UICollectionViewCell {
    static let id = "ImageCell"

    private let imageView = UIImageView()
    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupCell()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupCell() {
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 8
        imageView.backgroundColor = .systemGray5
        imageView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 11)
        titleLabel.textAlignment = .center
        titleLabel.textColor = .label
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(imageView)
        contentView.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            imageView.heightAnchor.constraint(equalTo: imageView.widthAnchor),

            titleLabel.topAnchor.constraint(equalTo: imageView.bottomAnchor, constant: 4),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        ])
    }

    func configure(with item: ImageSearchViewController.ImageItem) {
        imageView.image = item.image ?? UIImage(systemName: "photo")
        titleLabel.text = item.title
    }
}

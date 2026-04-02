import UIKit

// MARK: - 第12章: 综合实战 — 书城

// 综合运用:
//   - actor: 书架数据管理（线程安全）
//   - async/await: 异步操作图书数据
//   - Task: 管理异步任务
//   - MainActor: UI 更新
//   - AsyncStream: 模拟下载进度推送

class BookStoreViewController: UIViewController {
    private let collectionView: UICollectionView
    private let logTextView = UITextView()
    private let localBooksManager = LocalBooksManager.shared
    private var shelfBooks: [Book] = []

    // MARK: - Init

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 110, height: 180)
        layout.minimumInteritemSpacing = 10
        layout.minimumLineSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "我的书架"
        setupUI()
        setupDownloadCallbacks()
        log("📚 书架页面已加载")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        Task {
            await loadShelfBooks()
        }
    }

    // MARK: - UI

    private func setupUI() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        collectionView.backgroundColor = .systemGroupedBackground
        collectionView.layer.cornerRadius = 8
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(BookShelfCell.self, forCellWithReuseIdentifier: BookShelfCell.id)

        logTextView.isEditable = false
        logTextView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        logTextView.layer.borderColor = UIColor.separator.cgColor
        logTextView.layer.borderWidth = 0.5
        logTextView.layer.cornerRadius = 8

        let storeBtn = UIButton(type: .system)
        storeBtn.setTitle("进入书城", for: .normal)
        storeBtn.setImage(UIImage(systemName: "books.vertical"), for: .normal)
        storeBtn.addTarget(self, action: #selector(goToStore), for: .touchUpInside)

        let clearLogBtn = UIButton(type: .system)
        clearLogBtn.setTitle("清空日志", for: .normal)
        clearLogBtn.setTitleColor(.systemOrange, for: .normal)
        clearLogBtn.addTarget(self, action: #selector(clearLog), for: .touchUpInside)

        let clearShelfBtn = UIButton(type: .system)
        clearShelfBtn.setTitle("清空书架", for: .normal)
        clearShelfBtn.setTitleColor(.systemRed, for: .normal)
        clearShelfBtn.addTarget(self, action: #selector(clearShelf), for: .touchUpInside)

        let btnRow = UIStackView(arrangedSubviews: [storeBtn, clearLogBtn, clearShelfBtn])
        btnRow.distribution = .fillEqually

        for item in [collectionView, btnRow, logTextView] {
            stack.addArrangedSubview(item)
        }

        collectionView.heightAnchor.constraint(equalToConstant: 380).isActive = true

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
        ])
    }

    // MARK: - Download Callbacks

    private func setupDownloadCallbacks() {
        Task {
            await localBooksManager.setCallbacks(
                onProgress: { [weak self] bookId, progress in
//                    self 捕获问题：@Sendable 闭包中 [weak self] 捕获后在 Task { @MainActor in } 中使用 self? 被视为并发捕获 var。需要在闭包内先绑定 self。
                    guard let self else { return }
                    Task { @MainActor in
                        self.handleProgressUpdate(bookId: bookId, progress: progress)
                    }
                },
                onStateChanged: { [weak self] bookId, state in
                    guard let self else { return }
                    Task { @MainActor in
                        self.handleDownloadStateChanged(bookId: bookId, state: state)
                    }
                }
            )
        }
    }

    private func handleProgressUpdate(bookId: String, progress: Float) {
        guard let index = shelfBooks.firstIndex(where: { $0.id == bookId }) else { return }
        shelfBooks[index].downloadProgress = progress
        let indexPath = IndexPath(item: index, section: 0)
        if let cell = collectionView.cellForItem(at: indexPath) as? BookShelfCell {
            cell.updateProgress(progress)
        }
    }

    private func handleDownloadStateChanged(bookId: String, state: BookDownloadState) {
        guard let index = shelfBooks.firstIndex(where: { $0.id == bookId }) else { return }
        shelfBooks[index].downloadState = state
        if state == .downloaded {
            shelfBooks[index].downloadProgress = 1.0
            log("⬇️ 《\(shelfBooks[index].title)》下载完成")
        }
        let indexPath = IndexPath(item: index, section: 0)
        collectionView.reloadItems(at: [indexPath])
    }

    // MARK: - Data

    private func loadShelfBooks() async {
        shelfBooks = await localBooksManager.getAllBooks()
        collectionView.reloadData()
        log("🔄 书架刷新，共 \(shelfBooks.count) 本书")
    }

    private func deleteBook(at index: Int) {
        guard index < shelfBooks.count && index >= 0 else { return }
        Task {
            if let book = await localBooksManager.removeBook(with: index) {
                log("🗑️ 已删除《\(book.title)》")
                await loadShelfBooks()
            } else {
                log("🗑️ 删除图书失败，index \(index)")
            }
        }
    }

    // MARK: - Actions

    @objc private func goToStore() {
        let storeVC = BookStoreListViewController(localBooksManager: localBooksManager)
        storeVC.onLog = { [weak self] message in
            self?.log(message)
        }
        navigationController?.pushViewController(storeVC, animated: true)
    }

    @objc private func clearShelf() {
        Task {
            await localBooksManager.removeAllBooks()
            log("🗑️ 书架已清空")
            await loadShelfBooks()
        }
    }

    @objc private func clearLog() {
        logTextView.text = ""
    }

    // MARK: - Helpers

    private func log(_ message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logTextView.text += "[\(timestamp)] \(message)\n"
        let bottom = NSRange(location: logTextView.text.count - 1, length: 1)
        logTextView.scrollRangeToVisible(bottom)
    }
}

// MARK: - UICollectionView DataSource & Delegate

extension BookStoreViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        shelfBooks.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: BookShelfCell.id, for: indexPath) as! BookShelfCell
        let book = shelfBooks[indexPath.item]
        cell.configure(with: book)
        cell.onDelete = { [weak self] in
            self?.deleteBook(at: indexPath.item)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let book = shelfBooks[indexPath.item]
        guard book.downloadState == .downloaded else {
            let stateText: String
            switch book.downloadState {
            case .waiting: stateText = "等待下载"
            case .downloading: stateText = "下载中(\(Int(book.downloadProgress * 100))%)"
            case .failed: stateText = "下载失败"
            case .downloaded: stateText = ""
            }
            log("⚠️ 《\(book.title)》\(stateText)，暂时无法阅读")
            let alert = UIAlertController(title: "无法阅读", message: "图书\(stateText)，请等待下载完成", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好的", style: .default))
            present(alert, animated: true)
            return
        }
        log("📖 打开《\(book.title)》")
        let readingVC = BookReadingViewController(book: book, localBooksManager: localBooksManager)
        readingVC.onLog = { [weak self] message in
            self?.log(message)
        }
        navigationController?.pushViewController(readingVC, animated: true)
    }
}

// MARK: - BookShelfCell

private class BookShelfCell: UICollectionViewCell {
    static let id = "BookShelfCell"

    var onDelete: (() -> Void)?

    private let coverImageView = UIImageView()
    private let titleLabel = UILabel()
    private let deleteButton = UIButton(type: .system)
    private let stateLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let overlayView = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupCell()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupCell() {
        coverImageView.contentMode = .scaleAspectFill
        coverImageView.clipsToBounds = true
        coverImageView.layer.cornerRadius = 6
        coverImageView.backgroundColor = .systemGray5
        coverImageView.translatesAutoresizingMaskIntoConstraints = false

        overlayView.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        overlayView.layer.cornerRadius = 6
        overlayView.translatesAutoresizingMaskIntoConstraints = false
        overlayView.isHidden = true

        progressView.progressTintColor = .systemGreen
        progressView.trackTintColor = UIColor.white.withAlphaComponent(0.3)
        progressView.translatesAutoresizingMaskIntoConstraints = false
        progressView.isHidden = true

        titleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        titleLabel.textAlignment = .center
        titleLabel.textColor = .label
        titleLabel.numberOfLines = 2
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        deleteButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        deleteButton.tintColor = .systemRed
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)

        stateLabel.font = .systemFont(ofSize: 10)
        stateLabel.textAlignment = .center
        stateLabel.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(coverImageView)
        contentView.addSubview(overlayView)
        contentView.addSubview(progressView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(deleteButton)
        contentView.addSubview(stateLabel)

        NSLayoutConstraint.activate([
            coverImageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            coverImageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            coverImageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            coverImageView.heightAnchor.constraint(equalToConstant: 120),

            overlayView.topAnchor.constraint(equalTo: coverImageView.topAnchor),
            overlayView.leadingAnchor.constraint(equalTo: coverImageView.leadingAnchor),
            overlayView.trailingAnchor.constraint(equalTo: coverImageView.trailingAnchor),
            overlayView.bottomAnchor.constraint(equalTo: coverImageView.bottomAnchor),

            progressView.leadingAnchor.constraint(equalTo: coverImageView.leadingAnchor, constant: 4),
            progressView.trailingAnchor.constraint(equalTo: coverImageView.trailingAnchor, constant: -4),
            progressView.bottomAnchor.constraint(equalTo: coverImageView.bottomAnchor, constant: -6),

            deleteButton.topAnchor.constraint(equalTo: contentView.topAnchor, constant: -4),
            deleteButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: 4),
            deleteButton.widthAnchor.constraint(equalToConstant: 28),
            deleteButton.heightAnchor.constraint(equalToConstant: 28),

            titleLabel.topAnchor.constraint(equalTo: coverImageView.bottomAnchor, constant: 4),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            stateLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            stateLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stateLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        ])
    }

    @objc private func deleteTapped() {
        onDelete?()
    }

    func configure(with book: Book) {
        titleLabel.text = book.title

        coverImageView.image = nil
        coverImageView.backgroundColor = coverColor(for: book.id)

        let initial = UILabel()
        initial.text = String(book.title.prefix(1))
        initial.font = .systemFont(ofSize: 32, weight: .bold)
        initial.textColor = .white
        initial.textAlignment = .center
        initial.translatesAutoresizingMaskIntoConstraints = false
        initial.tag = 999

        coverImageView.subviews.filter { $0.tag == 999 }.forEach { $0.removeFromSuperview() }
        coverImageView.addSubview(initial)
        NSLayoutConstraint.activate([
            initial.centerXAnchor.constraint(equalTo: coverImageView.centerXAnchor),
            initial.centerYAnchor.constraint(equalTo: coverImageView.centerYAnchor),
        ])

        switch book.downloadState {
        case .waiting:
            overlayView.isHidden = false
            progressView.isHidden = false
            progressView.progress = 0
            stateLabel.text = "等待下载"
            stateLabel.textColor = .secondaryLabel
        case .downloading:
            overlayView.isHidden = false
            progressView.isHidden = false
            progressView.progress = book.downloadProgress
            stateLabel.text = "下载中 \(Int(book.downloadProgress * 100))%"
            stateLabel.textColor = .systemBlue
        case .downloaded:
            overlayView.isHidden = true
            progressView.isHidden = true
            stateLabel.text = book.readState == .readed ? "已读" : "未读"
            stateLabel.textColor = book.readState == .readed ? .systemGreen : .secondaryLabel
        case .failed:
            overlayView.isHidden = false
            progressView.isHidden = true
            stateLabel.text = "下载失败"
            stateLabel.textColor = .systemRed
        }
    }

    /// 仅更新进度条，避免全量刷新 Cell
    func updateProgress(_ progress: Float) {
        progressView.progress = progress
        stateLabel.text = "下载中 \(Int(progress * 100))%"
    }

    private func coverColor(for id: String) -> UIColor {
        let colors: [UIColor] = [
            .systemBlue, .systemIndigo, .systemPurple, .systemPink,
            .systemTeal, .systemOrange, .systemBrown, .systemCyan,
            .systemMint, .systemRed,
        ]
        let hash = abs(id.hashValue)
        return colors[hash % colors.count]
    }
}

import UIKit

// MARK: - 第12章: 综合实战 — 书城

// 综合运用:
//   - actor: 书架数据管理（线程安全）
//   - async/await: 异步操作图书数据
//   - Task: 管理异步任务
//   - MainActor: UI 更新

class BookStoreViewController: UIViewController {
    private let collectionView: UICollectionView
    private let logTextView = UITextView()
    private let localBooksManager = LocalBooksManager.shared
    private var shelfBooks: [Book] = []

    // MARK: - Init

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 110, height: 170)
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
        log("📚 书架页面已加载")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 加载书架图书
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

    // MARK: - Data

    private func loadShelfBooks() async {
        shelfBooks = await localBooksManager.getAllBooks()
        collectionView.reloadData()
        log("🔄 书架刷新，共 \(shelfBooks.count) 本书")
    }

    private func deleteBook(at index: Int) {
        guard index < shelfBooks.count && index >= 0 else { return}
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
        contentView.addSubview(titleLabel)
        contentView.addSubview(deleteButton)
        contentView.addSubview(stateLabel)

        NSLayoutConstraint.activate([
            coverImageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            coverImageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            coverImageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            coverImageView.heightAnchor.constraint(equalToConstant: 120),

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
        stateLabel.text = book.readState == .readed ? "已读" : "未读"
        stateLabel.textColor = book.readState == .readed ? .systemGreen : .secondaryLabel

        // 使用颜色块模拟封面，用首字母作为标识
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

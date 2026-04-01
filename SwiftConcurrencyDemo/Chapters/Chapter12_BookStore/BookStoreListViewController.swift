import UIKit

// MARK: - 书城列表页面

// 展示10本测试图书，点击添加到书架

class BookStoreListViewController: UIViewController {
    private let collectionView: UICollectionView
    private let localBooksManager: LocalBooksManager
    private let allBooks: [Book] = Book.mockBooks()
    var onLog: ((String) -> Void)?

    // MARK: - Init

    init(localBooksManager: LocalBooksManager) {
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 110, height: 190)
        layout.minimumInteritemSpacing = 10
        layout.minimumLineSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        self.localBooksManager = localBooksManager
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = "书城"
        setupUI()
    }

    // MARK: - UI

    private func setupUI() {
        collectionView.backgroundColor = .systemGroupedBackground
        collectionView.dataSource = self
        collectionView.register(BookStoreCell.self, forCellWithReuseIdentifier: BookStoreCell.id)
        collectionView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
    }

    // MARK: - Actions

    private func addBookToShelf(at index: Int) {
        guard index < allBooks.count else { return }
        let book = allBooks[index]
        Task {
            let res = await localBooksManager.addBook(book: book)
            switch res {
            case .added:
                onLog?("➕ 已添加《\(book.title)》到书架")

                let alert = UIAlertController(title: "添加成功", message: "《\(book.title)》已加入书架", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "好的", style: .default))
                present(alert, animated: true)
            case .alreadyExists:
                onLog?("ℹ️ 无需添加：图书已在书架中")
            case .failed(let error):
                onLog?("❌ 添加失败：\(error.localizedDescription)")
            }
         
        }
    }
}

// MARK: - UICollectionView DataSource

extension BookStoreListViewController: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        allBooks.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: BookStoreCell.id, for: indexPath) as! BookStoreCell
        let book = allBooks[indexPath.item]
        cell.configure(with: book)
        cell.onAdd = { [weak self] in
            self?.addBookToShelf(at: indexPath.item)
        }
        return cell
    }
}

// MARK: - BookStoreCell

private class BookStoreCell: UICollectionViewCell {
    static let id = "BookStoreCell"

    var onAdd: (() -> Void)?

    private let coverImageView = UIImageView()
    private let titleLabel = UILabel()
    private let addButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupCell()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupCell() {
        contentView.backgroundColor = .secondarySystemGroupedBackground
        contentView.layer.cornerRadius = 8
        contentView.clipsToBounds = true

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

        addButton.setTitle("加入书架", for: .normal)
        addButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
        addButton.backgroundColor = .systemBlue
        addButton.setTitleColor(.white, for: .normal)
        addButton.layer.cornerRadius = 4
        addButton.translatesAutoresizingMaskIntoConstraints = false
        addButton.addTarget(self, action: #selector(addTapped), for: .touchUpInside)

        contentView.addSubview(coverImageView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(addButton)

        NSLayoutConstraint.activate([
            coverImageView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
            coverImageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 6),
            coverImageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6),
            coverImageView.heightAnchor.constraint(equalToConstant: 110),

            titleLabel.topAnchor.constraint(equalTo: coverImageView.bottomAnchor, constant: 4),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),

            addButton.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
            addButton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            addButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            addButton.heightAnchor.constraint(equalToConstant: 26),
        ])
    }

    @objc private func addTapped() {
        onAdd?()
    }

    func configure(with book: Book) {
        titleLabel.text = book.title

        coverImageView.image = nil
        coverImageView.backgroundColor = coverColor(for: book.id)

        let initial = UILabel()
        initial.text = String(book.title.prefix(1))
        initial.font = .systemFont(ofSize: 28, weight: .bold)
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

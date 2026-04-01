import UIKit

// MARK: - 图书阅读页面
// 展示图书封面，进入时标记为已读

class BookReadingViewController: UIViewController {

    private let book: Book
    private let localBooksManager: LocalBooksManager
    var onLog: ((String) -> Void)?

    private let coverImageView = UIImageView()
    private let titleLabel = UILabel()
    private let stateLabel = UILabel()

    // MARK: - Init

    init(book: Book, localBooksManager: LocalBooksManager) {
        self.book = book
        self.localBooksManager = localBooksManager
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        title = book.title
        setupUI()
        markAsRead()
    }

    // MARK: - UI

    private func setupUI() {
        coverImageView.contentMode = .scaleAspectFill
        coverImageView.clipsToBounds = true
        coverImageView.layer.cornerRadius = 12
        coverImageView.translatesAutoresizingMaskIntoConstraints = false

        coverImageView.backgroundColor = coverColor(for: book.id)
        let initial = UILabel()
        initial.text = String(book.title.prefix(1))
        initial.font = .systemFont(ofSize: 72, weight: .bold)
        initial.textColor = .white
        initial.textAlignment = .center
        initial.translatesAutoresizingMaskIntoConstraints = false
        coverImageView.addSubview(initial)
        NSLayoutConstraint.activate([
            initial.centerXAnchor.constraint(equalTo: coverImageView.centerXAnchor),
            initial.centerYAnchor.constraint(equalTo: coverImageView.centerYAnchor),
        ])

        titleLabel.text = book.title
        titleLabel.font = .systemFont(ofSize: 22, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.textColor = .label
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        stateLabel.font = .systemFont(ofSize: 15)
        stateLabel.textAlignment = .center
        stateLabel.translatesAutoresizingMaskIntoConstraints = false
        updateStateLabel(state: book.readState)

        view.addSubview(coverImageView)
        view.addSubview(titleLabel)
        view.addSubview(stateLabel)

        NSLayoutConstraint.activate([
            coverImageView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            coverImageView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 40),
            coverImageView.widthAnchor.constraint(equalToConstant: 200),
            coverImageView.heightAnchor.constraint(equalToConstant: 280),

            titleLabel.topAnchor.constraint(equalTo: coverImageView.bottomAnchor, constant: 24),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),

            stateLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            stateLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stateLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])
    }

    // MARK: - Mark as Read

    private func markAsRead() {
        Task {
            if let updated = await localBooksManager.updateBook(bookId: book.id, readState: .readed) {
                updateStateLabel(state: updated.readState)
                onLog?("✅ 《\(book.title)》已标记为已读")
            }
        }
    }

    private func updateStateLabel(state: BookReadState) {
        stateLabel.text = state == .readed ? "阅读状态：已读" : "阅读状态：未读"
        stateLabel.textColor = state == .readed ? .systemGreen : .secondaryLabel
    }

    // MARK: - Helpers

    private func coverColor(for id: String) -> UIColor {
        let colors: [UIColor] = [
            .systemBlue, .systemIndigo, .systemPurple, .systemPink,
            .systemTeal, .systemOrange, .systemBrown, .systemCyan,
            .systemMint, .systemRed
        ]
        let hash = abs(id.hashValue)
        return colors[hash % colors.count]
    }
}

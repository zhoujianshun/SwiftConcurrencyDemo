//
//  BookCache.swift
//  SwiftConcurrencyDemo
//
//  Created by 周建顺 on 2026/4/1.
//

enum BookAddResult {
    case added
    case alreadyExists
    case failed(Error) // 携带错误对象
}

actor LocalBooksManager {
    private var cache: [Book] = []
    private let persistence = BookPersistenceManager()
    private var isLoaded = false
    
    // 单例
    static let shared = LocalBooksManager()
    
    private init() {}
    
    /// 确保从磁盘加载过数据，首次调用时从文件读取，之后走内存
    private func ensureLoaded() async {
        guard !isLoaded else { return }
        cache = await persistence.load()
        isLoaded = true
    }
    
    /// 将当前内存数据持久化到磁盘
    private func saveToDisk() async {
        await persistence.save(cache)
    }
    
    func loadShelfBooks() async -> [Book] {
        await ensureLoaded()
        return cache
    }
    
    // MARK: - 查询图书

    ///
    /// 获取书籍
    /// - Parameter index:书籍索引
    ///
    /// - Returns: 书籍
    ///
    func getBook(with index: Int) async -> Book? {
        await ensureLoaded()
        if cache.isEmpty || index >= cache.count || index < 0 {
            return nil
        }
        return cache[index]
    }
    
    /// 获取书籍
    /// - Parameter bookId: 书籍ID
    /// - Returns: 书籍
    ///
    func getBook(with bookId: String) async -> Book? {
        await ensureLoaded()
        return cache.first(where: { $0.id == bookId })
    }
    
    /// 获取书籍索引（内部方法，调用前需确保已 ensureLoaded）
    private func getBookIndex(with bookId: String) -> Int? {
        return cache.firstIndex(where: { $0.id == bookId })
    }
    
    // MARK: - 添加图书

    /// 添加书籍
    /// - Parameter book: 书籍
    ///
    func addBook(book: Book) async -> BookAddResult {
        await ensureLoaded()
        // 如果图书已存在，不需要添加
        if let _ = cache.firstIndex(where: { $0.id == book.id }) {
            return .alreadyExists
        }
        do {
            // 模拟网络请求
            try await NetworkService.simulateWork(seconds: 2, label: "加载接口")
            // 必须要再次检查，await 挂起时，其他任务可以进入 actor，状态可能已变
            if let _ = cache.firstIndex(where: { $0.id == book.id }) {
                return .alreadyExists
            }
            // 如果图书不存在，则添加到缓存
            cache.append(book)
            await saveToDisk()
            return .added
        } catch {
            return .failed(error)
        }
    }

    // MARK: - 删除图书

    /// 删除书籍
    /// - Parameter bookId: 书籍ID
    /// - Returns: 删除的书籍
    ///
    func removeBook(with bookId: String) async -> Book? {
        await ensureLoaded()
        if let index = cache.firstIndex(where: { $0.id == bookId }) {
            let removed = cache.remove(at: index)
            await saveToDisk()
            return removed
        }
        return nil
    }
    
    /// 删除书籍
    /// - Parameter index: 书籍索引
    /// - Returns: 删除的书籍
    ///
    func removeBook(with index: Int) async -> Book? {
        await ensureLoaded()
        if cache.isEmpty || index >= cache.count || index < 0 {
            return nil
        }
        let removed = cache.remove(at: index)
        await saveToDisk()
        return removed
    }
    
    // MARK: - 获取全部图书

    /// 获取所有书籍
    /// - Returns: 所有书籍
    func getAllBooks() async -> [Book] {
        await ensureLoaded()
        return cache
    }
    
    // MARK: - 清空书架

    /// 清空所有书籍
    func removeAllBooks() async {
        await ensureLoaded()
        cache.removeAll()
        await saveToDisk()
    }
    
    // MARK: - 编辑图书

    /// 编辑书籍
    /// - Parameter bookId: 书籍ID
    /// - Parameter readState: 阅读状态
    /// - Returns: 编辑的书籍
    ///
    func updateBook(bookId: String, readState: BookReadState) async -> Book? {
        await ensureLoaded()
        if let bookIndex = getBookIndex(with: bookId) {
            var book = cache[bookIndex]
            book.readState = readState
            cache[bookIndex] = book
            await saveToDisk()
            return book
        }
        return nil
    }
}

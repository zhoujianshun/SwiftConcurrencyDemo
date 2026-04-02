//
//  BookCache.swift
//  SwiftConcurrencyDemo
//
//  Created by 周建顺 on 2026/4/1.
//

enum BookAddResult {
    case added
    case alreadyExists
    case failed(Error)
}

actor LocalBooksManager {
    private var cache: [Book] = []
    private let persistence = BookPersistenceManager()
    private let downloadManager = BookDownloadManager()
    private var isLoaded = false
    private var downloadTasks: [String: Task<Void, Never>] = [:]
    
    /// 进度更新回调 (bookId, progress)
    var onBookProgressUpdated: (@Sendable (String, Float) -> Void)?
    /// 下载状态变更回调 (bookId, state)
    var onBookDownloadStateChanged: (@Sendable (String, BookDownloadState) -> Void)?
    
    // 单例
    static let shared = LocalBooksManager()
    
    private init() {}
    
    /// 设置下载回调（便捷方法）
    func setCallbacks(
        onProgress: (@Sendable (String, Float) -> Void)?,
        onStateChanged: (@Sendable (String, BookDownloadState) -> Void)?
    ) {
        onBookProgressUpdated = onProgress
        onBookDownloadStateChanged = onStateChanged
    }
    
    /// 确保从磁盘加载过数据，首次调用时从文件读取，之后走内存
    private func ensureLoaded() async {
        guard !isLoaded else { return }
        cache = await persistence.load()
        // 将上次中途退出的 .downloading 状态重置为 .waiting
        for i in cache.indices {
           var item = cache[i]
            // 1.使用 下面 模式匹配 的方式. if case
            // 2. 重写 nonisolated static func ==
            // 3. nonisolated 修饰枚举，让它脱离
//           if item.downloadState == .downloading {
//               item.downloadState = .waiting
//               item.downloadProgress = 0
//               cache[i] = item
//           }
            
            // 方式1模式匹配
            if case .downloading = item.downloadState {
                item.downloadState = .waiting
                item.downloadProgress = 0
                cache[i] = item
            }
        }
        isLoaded = true
        // 方式3  重写 nonisolated static func ==
        // 对 .waiting 状态的图书自动重新启动下载
        for book in cache where .waiting == book.downloadState   {
            startDownload(bookId: book.id)
        }
        
//        for book in cache {
//            if case .waiting = book.downloadState {
//                startDownload(bookId: book.id)
//            }
//        }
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

    func getBook(with index: Int) async -> Book? {
        await ensureLoaded()
        if cache.isEmpty || index >= cache.count || index < 0 {
            return nil
        }
        return cache[index]
    }
    
    func getBook(with bookId: String) async -> Book? {
        await ensureLoaded()
        return cache.first(where: { $0.id == bookId })
    }
    
    /// 获取书籍索引（内部方法，调用前需确保已 ensureLoaded）
    private func getBookIndex(with bookId: String) -> Int? {
        return cache.firstIndex(where: { $0.id == bookId })
    }
    
    // MARK: - 添加图书

    func addBook(book: Book) async -> BookAddResult {
        await ensureLoaded()
        if let _ = cache.firstIndex(where: { $0.id == book.id }) {
            return .alreadyExists
        }
        do {
            try await NetworkService.simulateWork(seconds: 2, label: "加载接口")
            // 必须要再次检查，await 挂起时，其他任务可以进入 actor，状态可能已变
            if let _ = cache.firstIndex(where: { $0.id == book.id }) {
                return .alreadyExists
            }
            var newBook = book
            newBook.downloadState = .waiting
            newBook.downloadProgress = 0
            cache.append(newBook)
            await saveToDisk()
            startDownload(bookId: newBook.id)
            return .added
        } catch {
            return .failed(error)
        }
    }

    // MARK: - 删除图书

    func removeBook(with bookId: String) async -> Book? {
        await ensureLoaded()
        cancelDownload(bookId: bookId)
        if let index = cache.firstIndex(where: { $0.id == bookId }) {
            let removed = cache.remove(at: index)
            await saveToDisk()
            return removed
        }
        return nil
    }
    
    func removeBook(with index: Int) async -> Book? {
        await ensureLoaded()
        if cache.isEmpty || index >= cache.count || index < 0 {
            return nil
        }
        let bookId = cache[index].id
        cancelDownload(bookId: bookId)
        let removed = cache.remove(at: index)
        await saveToDisk()
        return removed
    }
    
    // MARK: - 获取全部图书

    func getAllBooks() async -> [Book] {
        await ensureLoaded()
        return cache
    }
    
    // MARK: - 清空书架

    func removeAllBooks() async {
        await ensureLoaded()
        for task in downloadTasks.values {
            task.cancel()
        }
        downloadTasks.removeAll()
        cache.removeAll()
        await saveToDisk()
    }
    
    // MARK: - 编辑图书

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
    
    // MARK: - 下载管理
    
    /// 启动模拟下载，消费 AsyncStream 更新进度
    private func startDownload(bookId: String) {
        guard downloadTasks[bookId] == nil else { return }
        
        let task = Task { [weak self] in
            guard let self else { return }
            let stream = await self.downloadManager.download(bookId: bookId)
            
            // 标记为下载中
            await self.updateDownloadState(bookId: bookId, state: .downloading, progress: 0)
            
            for await progress in stream {
                guard !Task.isCancelled else { break }
                await self.updateDownloadProgress(bookId: bookId, progress: progress)
            }
            
            guard !Task.isCancelled else { return }
            // 下载完成
            await self.updateDownloadState(bookId: bookId, state: .downloaded, progress: 1.0)
            await self.saveToDisk()
            await self.cleanupDownloadTask(bookId: bookId)
        }
        downloadTasks[bookId] = task
    }
    
    /// 取消下载
    private func cancelDownload(bookId: String) {
        downloadTasks[bookId]?.cancel()
        downloadTasks.removeValue(forKey: bookId)
    }
    
    /// 更新下载进度（内存中 + 通知回调）
    private func updateDownloadProgress(bookId: String, progress: Float) {
        if let index = getBookIndex(with: bookId) {
            cache[index].downloadProgress = progress
            onBookProgressUpdated?(bookId, progress)
        }
    }
    
    /// 更新下载状态（内存中 + 通知回调）
    private func updateDownloadState(bookId: String, state: BookDownloadState, progress: Float) {
        if let index = getBookIndex(with: bookId) {
            cache[index].downloadState = state
            cache[index].downloadProgress = progress
            onBookDownloadStateChanged?(bookId, state)
        }
    }
    
    /// 下载完成后清理 task 引用
    private func cleanupDownloadTask(bookId: String) {
        downloadTasks.removeValue(forKey: bookId)
    }
}

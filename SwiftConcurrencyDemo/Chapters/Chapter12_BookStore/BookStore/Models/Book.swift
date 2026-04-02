//
//  Book.swift
//  SwiftConcurrencyDemo
//
//  Created by 周建顺 on 2026/4/1.
//

// 值类型（struct/enum）如果所有存储属性都是 Sendable，自动满足 Sendable
// Codable: 无关联值的 enum 和所有属性都是 Codable 的 struct 会自动合成
enum BookReadState: Codable, Sendable {
    case unread
    case readed
}

nonisolated enum BookDownloadState: Codable, Sendable {
    case waiting
    case downloading
    case downloaded
    case failed
    
    // ✅ Swift6 核心修复：Equatable 脱离 MainActor 隔离
//            nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
//                switch (lhs, rhs) {
//                case (.waiting, .waiting),
//                    (.downloading, .downloading),
//                    (.downloaded, .downloaded),
//                    (.failed, .failed):
//                    return true
//                default:
//                    return false
//                }
//            }
}

struct Book: Sendable, Codable {
    let id: String
    let bookCover: String
    let title: String
    var readState: BookReadState
    var downloadProgress: Float = 0
    var downloadState: BookDownloadState = .waiting
    
    static func mockBooks() -> [Book] {
        let titles = [
            "Swift 编程之道",
            "并发编程实战",
            "iOS 设计模式",
            "算法导论",
            "代码整洁之道",
            "深入理解计算机系统",
            "设计模式精解",
            "人月神话",
            "重构：改善既有代码的设计",
            "编程珠玑"
        ]
        return titles.enumerated().map { index, title in
            Book(
                id: "book_\(index + 1)",
                bookCover: "https://picsum.photos/seed/book\(index + 1)/200/280",
                title: title,
                readState: .unread,
                downloadProgress: 0,
                downloadState: .waiting
            )
        }
    }
}

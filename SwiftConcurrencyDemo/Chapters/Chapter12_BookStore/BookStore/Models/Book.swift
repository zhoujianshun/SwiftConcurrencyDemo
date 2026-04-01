//
//  Book.swift
//  SwiftConcurrencyDemo
//
//  Created by 周建顺 on 2026/4/1.
//

// 值类型（struct/enum）如果所有存储属性都是 Sendable，自动满足 Sendable
// Codable: 无关联值的 enum 和所有属性都是 Codable 的 struct 会自动合成
enum BookReadState: Codable {
    case unread
    case readed
}

struct Book: Sendable, Codable {
    let id: String
    let bookCover: String
    let title: String
    var readState: BookReadState
    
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
                readState: .unread
            )
        }
    }
}

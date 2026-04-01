//
//  BookPersistenceManager.swift
//  SwiftConcurrencyDemo
//
//  Created by AI on 2026/4/1.
//

import Foundation

/// 书架数据持久化管理，专职负责 JSON 文件的读写
/// 使用 actor 保证文件操作的线程安全
actor BookPersistenceManager {
    
    private let fileURL: URL
    
    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        fileURL = documents.appendingPathComponent("bookshelf.json")
    }
    
    /// 将书架数据保存到本地 JSON 文件
    func save(_ books: [Book]) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(books)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("[BookPersistenceManager] save failed: \(error)")
        }
    }
    
    /// 从本地 JSON 文件加载书架数据，文件不存在或解码失败返回空数组
    func load() -> [Book] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        do {
            let data = try Data(contentsOf: fileURL)
            return try JSONDecoder().decode([Book].self, from: data)
        } catch {
            print("[BookPersistenceManager] load failed: \(error)")
            return []
        }
    }
}

//
//  BookDownloadManager.swift
//  SwiftConcurrencyDemo
//
//  Created by AI on 2026/4/1.
//

import Foundation

/// 模拟图书下载，返回 AsyncStream<Float> 推送进度
/// 使用 actor 保证线程安全
actor BookDownloadManager {
    
    /// 模拟下载过程，通过 AsyncStream 流式推送进度 (0.1 → 1.0)
    /// 每步间隔 0.3 秒，共 10 步，总耗时约 3 秒
    /// 支持 Task 取消提前退出
    func download(bookId: String) -> AsyncStream<Float> {
        AsyncStream { continuation in
            let task = Task {
                let totalSteps = 30
                for step in 1...totalSteps {
                    guard !Task.isCancelled else {
                        continuation.finish()
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled else {
                        continuation.finish()
                        return
                    }
                    let progress = Float(step) / Float(totalSteps)
                    continuation.yield(progress)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}

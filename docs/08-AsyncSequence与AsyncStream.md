# AsyncSequence 与 AsyncStream

## 一、AsyncSequence

`AsyncSequence` 是 `Sequence` 的异步版本，元素随时间逐个产出。

### 遍历方式

```swift
for await value in someAsyncSequence {
    print(value)
}
```

### 系统提供的 AsyncSequence

| API | 说明 |
|-----|------|
| `URLSession.bytes(from:)` | 逐字节/逐行读取网络数据 |
| `FileHandle.bytes` | 逐字节读取文件 |
| `NotificationCenter.notifications(named:)` | 异步通知流（iOS 15+） |

```swift
// 逐行读取网络数据
let (bytes, _) = try await URLSession.shared.bytes(from: url)
for try await line in bytes.lines {
    print(line)
}
```

---

## 二、AsyncStream

`AsyncStream` 是创建自定义 `AsyncSequence` 的便捷方式。

### 基本结构

```swift
let stream = AsyncStream<Int> { continuation in
    // 推送元素
    continuation.yield(1)
    continuation.yield(2)
    continuation.yield(3)
    
    // 标记结束
    continuation.finish()
}

for await value in stream {
    print(value) // 1, 2, 3
}
```

### 实例：倒计时

```swift
func countdown(from start: Int) -> AsyncStream<Int> {
    AsyncStream { continuation in
        Task {
            for i in stride(from: start, through: 0, by: -1) {
                try? await Task.sleep(for: .seconds(1))
                continuation.yield(i)
            }
            continuation.finish()
        }
    }
}

for await value in countdown(from: 5) {
    print(value) // 5, 4, 3, 2, 1, 0（每秒一个）
}
```

### 实例：模拟实时股票行情

```swift
func stockTicker(symbol: String, basePrice: Double) -> AsyncStream<StockPrice> {
    AsyncStream { continuation in
        continuation.onTermination = { @Sendable _ in
            print("Stream terminated")
        }
        
        Task {
            for _ in 0..<20 {
                guard !Task.isCancelled else { break }
                let change = Double.random(in: -2.0...2.0)
                continuation.yield(StockPrice(symbol: symbol, price: basePrice + change, change: change))
                try? await Task.sleep(for: .milliseconds(800))
            }
            continuation.finish()
        }
    }
}
```

### 实例：桥接 NotificationCenter

```swift
func notifications(named name: Notification.Name) -> AsyncStream<Notification> {
    AsyncStream { continuation in
        let observer = NotificationCenter.default.addObserver(
            forName: name, object: nil, queue: .main
        ) { notification in
            continuation.yield(notification)
        }
        
        // Stream 结束时移除观察者
        continuation.onTermination = { @Sendable _ in
            NotificationCenter.default.removeObserver(observer)
        }
    }
}

for await notification in notifications(named: .myCustomNotification) {
    // 处理通知
}
```

---

## 三、AsyncThrowingStream

可抛出错误的版本，用于可能失败的数据流：

```swift
let stream = AsyncThrowingStream<Data, Error> { continuation in
    webSocket.onMessage = { data in
        continuation.yield(data)
    }
    webSocket.onError = { error in
        continuation.finish(throwing: error)
    }
    webSocket.onClose = {
        continuation.finish()
    }
}

do {
    for try await data in stream {
        process(data)
    }
} catch {
    handleError(error)
}
```

---

## 四、关键 API 总结

| API | 说明 |
|-----|------|
| `continuation.yield(_:)` | 向 stream 推送一个元素 |
| `continuation.finish()` | 标记 stream 正常结束 |
| `continuation.finish(throwing:)` | 标记 stream 因错误结束（仅 Throwing 版本） |
| `continuation.onTermination` | stream 被取消或结束时的回调，用于清理资源 |

---

## 五、典型使用场景

| 场景 | 方案 |
|------|------|
| 定时器/倒计时 | AsyncStream + Task.sleep |
| WebSocket 消息 | AsyncThrowingStream |
| 传感器数据 | AsyncStream |
| 进度通知 | AsyncStream |
| NotificationCenter | AsyncStream 桥接 |
| Delegate 回调 | AsyncStream 桥接 |

---

## 六、对应 Demo

- **Step 10** (`Chapter10_AsyncSequence/AsyncSequenceViewController.swift`): 倒计时 / 股票行情 / URLSession.bytes / NotificationCenter 桥接

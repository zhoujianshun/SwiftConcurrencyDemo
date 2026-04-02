# async / await 基础

## 一、核心概念

### 什么是 async/await？

- `async` 标记一个函数是**异步函数**，意味着它内部可能会挂起（suspend）
- `await` 标记一个**挂起点**，调用线程会被释放去做其他事，等结果回来后恢复执行
- async/await 让异步代码像同步代码一样**线性阅读**，消除了回调地狱

### 关键规则

1. `async` 函数只能在异步上下文中调用（`Task {}`、另一个 async 函数内、`await`）
2. 调用 `async` 函数必须加 `await`
3. `await` 是挂起点，但**不阻塞线程**，线程可以去执行其他工作

---

## 二、对比：回调 vs async/await

### 传统回调写法

```swift
func fetchPostWithCallback(id: Int, completion: @escaping (Result<Post, Error>) -> Void) {
    let url = URL(string: "https://jsonplaceholder.typicode.com/posts/\(id)")!
    URLSession.shared.dataTask(with: url) { data, _, error in
        if let error {
            completion(.failure(error))
            return
        }
        do {
            let post = try JSONDecoder().decode(Post.self, from: data!)
            completion(.success(post))
        } catch {
            completion(.failure(error))
        }
    }.resume()
}
```

问题：
- 嵌套层次深（回调地狱）
- 错误处理分散在多处
- 容易忘记调用 completion（编译器不检查）

### async/await 写法

```swift
func fetchPost(id: Int) async throws -> Post {
    let url = URL(string: "https://jsonplaceholder.typicode.com/posts/\(id)")!
    let (data, _) = try await URLSession.shared.data(from: url)
    return try JSONDecoder().decode(Post.self, from: data)
}
```

优势：
- 代码线性，像同步代码一样阅读
- 错误处理统一（try/catch）
- 编译器保证返回值

### 在 UIKit 中调用 async 函数

```swift
@objc private func fetchData() {
    // 在 UIKit 中用 Task {} 创建异步上下文
    Task {
        do {
            let post = try await NetworkService.fetchPost(id: 1)
            // 由于 ViewController 默认是 @MainActor，这里自动回到主线程
            label.text = post.title
        } catch {
            label.text = "错误: \(error.localizedDescription)"
        }
    }
}
```

---

## 三、Continuation 桥接

当需要使用尚未提供 async 版本的老 API 时，用 Continuation 将回调桥接为 async 函数。

### withCheckedThrowingContinuation（可抛出错误）

```swift
func fetchPostAsync(id: Int) async throws -> Post {
    try await withCheckedThrowingContinuation { continuation in
        fetchPostWithCallback(id: id) { result in
            switch result {
            case .success(let post):
                continuation.resume(returning: post)
            case .failure(let error):
                continuation.resume(throwing: error)
            }
        }
    }
}
```

### withCheckedContinuation（不抛出错误）

```swift
func loadImageAsync(named name: String) async -> String {
    await withCheckedContinuation { continuation in
        let loader = LegacyImageLoader()
        loader.onComplete = { result in
            continuation.resume(returning: result)
        }
        loader.loadImage(named: name)
    }
}
```

### 关键规则

| 规则 | 说明 |
|------|------|
| 必须调用一次 | `resume` 必须且只能调用**恰好一次** |
| Checked 版本 | 开发阶段推荐，运行时会检测是否恰好调用了一次 |
| Unsafe 版本 | `withUnsafeContinuation` —— 不做检查，性能略好，仅用于确定正确时 |

---

## 四、对应 Demo

- **Step 1** (`Chapter1_AsyncAwait/AsyncAwaitViewController.swift`): 点击按钮对比回调 vs async 两种方式获取数据
- **Step 2** (`Chapter2_Continuation/ContinuationViewController.swift`): 演示 `withCheckedThrowingContinuation` 和模拟 delegate 桥接

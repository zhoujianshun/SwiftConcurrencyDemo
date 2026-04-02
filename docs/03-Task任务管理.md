# Task 任务管理

## 一、Task 基础

### Task { } — 非结构化任务

```swift
Task {
    let post = try await NetworkService.fetchPost(id: 1)
    print(post.title) // 继承当前 actor 上下文
}
```

关键特性：
- **继承当前 actor 上下文**：在 `@MainActor` 上下文中创建的 Task，闭包也在 MainActor 上执行
- 闭包内可以使用 `await`
- 外部世界不会被阻塞

### Task.detached { } — 分离任务

```swift
Task.detached {
    // 不继承任何 actor 上下文，运行在协作线程池上
    let post = try await NetworkService.fetchPost(id: 1)
    
    // 需要手动切回主线程更新 UI
    await MainActor.run {
        self.label.text = post.title
    }
}
```

关键特性：
- **不继承 actor 上下文**：不会自动在 MainActor 上执行
- 需要手动使用 `MainActor.run {}` 切回主线程

### Task vs Task.detached 对比

| 特性 | `Task { }` | `Task.detached { }` |
|------|-----------|---------------------|
| 继承 actor | ✅ 是 | ❌ 否 |
| 继承优先级 | ✅ 是 | ❌ 否 |
| 继承 task-local 值 | ✅ 是 | ❌ 否 |
| 更新 UI | 直接更新（如在 MainActor 上） | 需要 `MainActor.run {}` |
| 使用场景 | 大多数情况 | 明确需要脱离当前 actor 时 |

### TaskPriority

```swift
Task(priority: .high) { ... }
Task(priority: .medium) { ... }
Task(priority: .low) { ... }
Task(priority: .background) { ... }
```

优先级影响调度顺序，但**不保证严格执行顺序**。

---

## 二、Task 取消

Swift 的任务取消是**协作式**的：`cancel()` 只是设置标记，任务内部必须主动检查。

### 取消方式

```swift
let task = Task {
    for step in 1...10 {
        // 方式一：checkCancellation() —— 如果已取消，抛出 CancellationError
        try Task.checkCancellation()
        
        // 方式二：isCancelled —— 返回 Bool，不抛错
        if Task.isCancelled {
            print("任务被取消")
            return
        }
        
        // Task.sleep 会自动响应取消（抛出 CancellationError）
        try await Task.sleep(for: .seconds(1))
    }
}

// 从外部取消
task.cancel()
```

### 两种检查方式对比

| 方式 | 行为 | 适用场景 |
|------|------|----------|
| `Task.checkCancellation()` | 抛出 `CancellationError` | 需要立即中断，配合 try/catch |
| `Task.isCancelled` | 返回 `Bool`，不抛错 | 需要做清理工作后再退出 |

### 自动响应取消的 API

以下标准库 API 会在任务被取消时自动抛出 `CancellationError`：
- `Task.sleep(for:)`
- `URLSession.data(from:)`
- `AsyncSequence` 的迭代
- `TaskGroup` 的子任务

---

## 三、对应 Demo

- **Step 3** (`Chapter3_Task/TaskBasicViewController.swift`): Task / Task.detached / TaskPriority 演示
- **Step 4** (`Chapter4_Cancel/TaskCancellationViewController.swift`): 10步长任务 + 取消按钮，实时观察取消行为

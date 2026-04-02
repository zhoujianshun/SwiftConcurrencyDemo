# MainActor 与 GlobalActor

## 一、@MainActor

### 是什么？

`@MainActor` 是一个特殊的全局 Actor，保证被标记的代码**在主线程上执行**。UIKit/SwiftUI 的 UI 更新必须在主线程，因此 `@MainActor` 是 UI 层的核心。

### 标注方式

```swift
// 标注整个类（UIViewController 通常这样用）
@MainActor
class MyViewController: UIViewController { ... }

// 标注单个函数
@MainActor
func updateUI(with text: String) {
    label.text = text
}

// 标注属性
@MainActor var displayText: String = ""
```

### MainActor.run { }

从非主线程手动切回主线程：

```swift
Task.detached {
    let result = try await NetworkService.fetchPost(id: 1)
    
    // 切回主线程更新 UI
    await MainActor.run {
        self.label.text = result.title
    }
}
```

### Task { } vs Task.detached { } 与 MainActor

```swift
// 在 @MainActor 上下文中：

Task {
    // ✅ 继承 MainActor，仍然在主线程
    label.text = "直接更新"
}

Task.detached {
    // ❌ 不继承 MainActor，在后台线程
    // label.text = "..."  // 编译错误

    // ✅ 需要手动切回
    await MainActor.run {
        self.label.text = "通过 MainActor.run 更新"
    }
}
```

---

## 二、SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor

本项目开启了此编译选项，含义：

> **所有类型的成员默认被 `@MainActor` 隔离**，除非显式标记为 `nonisolated`。

影响：
- 所有 class/struct/enum 的方法默认在主线程执行
- 纯计算函数、数据模型需要手动标 `nonisolated` 退出隔离
- Codable 的自动合成会受影响（详见 [09-nonisolated深入理解.md](09-nonisolated深入理解.md)）

---

## 三、自定义 GlobalActor

你可以定义自己的全局 Actor，将特定类型的操作统一到一个隔离域：

```swift
@globalActor
actor DatabaseActor {
    static let shared = DatabaseActor()
    
    private var storage: [String: String] = [:]
    
    func save(key: String, value: String) async {
        try? await Task.sleep(for: .milliseconds(200))
        storage[key] = value
    }
    
    func read(key: String) -> String? {
        storage[key]
    }
}

// 被 @DatabaseActor 隔离的函数
@DatabaseActor
func performDatabaseWork() async {
    let db = DatabaseActor.shared
    await db.save(key: "user", value: "Alice")
}
```

### GlobalActor 使用场景

| Actor | 用途 |
|-------|------|
| `@MainActor` | UI 更新、UIKit/SwiftUI 操作 |
| `@DatabaseActor` | 数据库读写操作 |
| `@NetworkActor` | 网络请求管理 |
| `@CacheActor` | 缓存访问 |

所有标记同一个 GlobalActor 的代码，都保证在**同一个串行隔离域**中执行。

---

## 四、对应 Demo

- **Step 8** (`Chapter8_MainActor/MainActorViewController.swift`): MainActor.run / @MainActor 函数 / 自定义 GlobalActor / 正确 vs 错误的 UI 更新方式

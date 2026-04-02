# Actor 数据隔离

## 一、为什么需要 Actor？

在并发环境中，多个任务同时访问共享可变状态会导致**数据竞争**（Data Race）。传统方案使用 `DispatchQueue` + 锁来保护，但容易出错且编译器无法检查。

Actor 是 Swift 提供的**编译器级别的并发安全**方案。

---

## 二、Actor 基础

### 定义 Actor

```swift
actor SafeCounter {
    var count = 0
    
    func increment() {
        count += 1  // actor 内部方法间互相调用不需要 await
    }
}
```

### 从外部访问

```swift
let counter = SafeCounter()

Task {
    await counter.increment()       // ← 必须 await
    let value = await counter.count // ← 必须 await
}
```

### 对比：不安全的 class vs 安全的 actor

```swift
// ❌ 不安全：并发写入导致数据竞争
class UnsafeCounter {
    var count = 0
    func increment() { count += 1 }
}

// 1000 个并发 Task 各 +1，结果通常 < 1000
```

```swift
// ✅ 安全：actor 保证同一时刻只有一个任务访问
actor SafeCounter {
    var count = 0
    func increment() { count += 1 }
}

// 1000 个并发 Task 各 +1，结果始终 = 1000
```

---

## 三、Actor 重入性 (Reentrancy)

Actor 是**可重入的**：当一个方法在 `await` 处挂起时，其他任务可以进入 actor 执行。

```swift
actor BankAccount {
    var balance: Int
    
    func withdraw(amount: Int) async -> Bool {
        guard balance >= amount else { return false }
        
        // ⚠️ await 挂起点！此时其他任务可能进入并修改 balance
        try? await Task.sleep(for: .milliseconds(100))
        
        // 重入后 balance 可能已变，必须再次检查
        guard balance >= amount else { return false }
        balance -= amount
        return true
    }
}
```

**关键教训**：每个 `await` 之后，都要假设 actor 的状态可能已经改变。

---

## 四、nonisolated

Actor 的成员默认被隔离保护，外部调用需要 `await`。对于不需要保护的成员（如只读 `let` 属性），可以用 `nonisolated` 退出隔离。

```swift
actor UserProfile {
    let id: String          // let：不可变
    var displayName: String // var：需要保护
    
    // nonisolated：只访问 let 属性，不需要隔离
    nonisolated var profileURL: String {
        "https://example.com/users/\(id)"
    }
}

let profile = UserProfile(id: "u_42", displayName: "Alice")
let url = profile.profileURL            // ← 不需要 await
let name = await profile.displayName    // ← 需要 await
```

> nonisolated 的详细分析见 [09-nonisolated深入理解.md](09-nonisolated深入理解.md)

---

## 五、Actor 关键规则总结

| 规则 | 说明 |
|------|------|
| 引用类型 | actor 和 class 一样是引用类型 |
| 隔离保护 | 外部访问 actor 的属性/方法必须用 `await` |
| 内部同步 | actor 内部方法间互相调用不需要 `await` |
| 可重入 | `await` 挂起时其他任务可以进入，恢复后需重新验证状态 |
| nonisolated | 标记不需要隔离的成员，外部可同步调用 |
| 自动 Sendable | actor 自动满足 `Sendable`，可以安全跨并发域传递引用 |

---

## 六、对应 Demo

- **Step 7** (`Chapter7_Actor/ActorViewController.swift`): 不安全 class vs actor / 重入性 / nonisolated 四个演示

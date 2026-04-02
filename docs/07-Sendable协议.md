# Sendable 协议

## 一、Sendable 是什么？

`Sendable` 协议标记一个类型**可以安全地跨并发域传递**。这是 Swift 并发安全的基石，编译器借此在编译期消除数据竞争。

"跨并发域"的典型场景：
- 传递给 `Task.detached` 的闭包
- actor 方法的参数和返回值
- `@Sendable` 闭包中捕获的值

---

## 二、值类型自动 Sendable

struct/enum 如果所有存储属性都是 Sendable 类型，**自动满足** Sendable：

```swift
struct Coordinate: Sendable {
    let x: Double  // Double 是 Sendable
    let y: Double
}

struct Route: Sendable {
    let name: String               // String 是 Sendable
    let points: [Coordinate]       // Array<Sendable> 也是 Sendable
}
```

值类型是**拷贝语义**，传递时会复制一份，不存在共享状态，天然安全。

---

## 三、引用类型（class）的 Sendable

class 默认不满足 Sendable，因为引用类型有共享状态风险。

### final class + 全部 let → 可以 Sendable

```swift
final class ServerConfig: Sendable {
    let host: String    // 全部 let，不可变
    let port: Int
    let useTLS: Bool
}
```

### 普通 class + var → 不行

```swift
// ❌ 编译错误
class MutableConfig: Sendable {
    var host: String  // var 可变属性不安全
}
```

---

## 四、@Sendable 闭包

`@Sendable` 标记闭包可以安全地跨并发域传递。编译器会检查捕获的值：

```swift
var localCounter = 0

// ❌ 编译错误：@Sendable 闭包不能捕获可变局部变量
let closure: @Sendable () -> Void = {
    localCounter += 1
}

// ✅ 只捕获不可变值
let snapshot = localCounter
let closure: @Sendable () -> String = {
    "snapshot = \(snapshot)"
}
```

### 哪些地方隐含 @Sendable？

- `Task { }` 和 `Task.detached { }` 的闭包
- `TaskGroup.addTask { }` 的闭包
- actor 方法参数中的闭包

---

## 五、@unchecked Sendable

当你确信类型是线程安全的（例如内部用锁保护），但编译器无法验证时：

```swift
final class ThreadSafeCache<Key: Hashable & Sendable, Value: Sendable>: @unchecked Sendable {
    private var storage: [Key: Value] = [:]
    private let lock = NSLock()
    
    func set(_ value: Value, for key: Key) {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = value
    }
    
    func get(_ key: Key) -> Value? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key]
    }
}
```

> ⚠️ `@unchecked Sendable` 是对编译器说"信任我"。如果实际不安全，编译器不会报错，但运行时会出 bug。**优先使用 actor，仅在性能关键路径使用 @unchecked Sendable。**

---

## 六、Sendable 合规总结

| 类型 | 是否自动 Sendable | 条件 |
|------|:-:|------|
| Int, String, Bool 等基础类型 | ✅ | 值类型，不可变 |
| struct（所有属性 Sendable） | ✅ | 值类型 + Sendable 属性 |
| enum（所有关联值 Sendable） | ✅ | 值类型 + Sendable 关联值 |
| final class（全部 let + Sendable） | 手动声明 | 需要显式 `: Sendable` |
| 普通 class | ❌ | 引用类型，有共享风险 |
| actor | ✅ | 内建隔离保护 |
| 闭包 | 需要 @Sendable | 只能捕获 Sendable 不可变值 |

---

## 七、对应 Demo

- **Step 9** (`Chapter9_Sendable/SendableViewController.swift`): 值类型 Sendable / final class / @Sendable 闭包 / @unchecked Sendable 四个演示

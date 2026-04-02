# nonisolated 深入理解

## 一、核心概念

- **隔离 (isolated)**：代码被某个 actor 保护，同一时刻只有一个任务能访问
- **nonisolated**：代码不属于任何 actor，可以在任意并发上下文中同步调用

```
nonisolated = "退出隔离保护，允许同步访问"
```

---

## 二、两大使用场景

```
┌──────────────────────────────────────────────────────────┐
│ 场景 A: actor 内部                                       │
│   actor 的成员默认被该 actor 隔离                          │
│   nonisolated 让某些成员"退出"隔离 → 外部调用不需要 await   │
│   前提: 只能访问不可变状态 (let) 或不访问 actor 状态        │
├──────────────────────────────────────────────────────────┤
│ 场景 B: SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor 环境下  │
│   所有类型默认被 @MainActor 隔离                           │
│   nonisolated 让函数/属性"退出" MainActor                  │
│   → 可以在后台线程执行，不阻塞主线程                        │
└──────────────────────────────────────────────────────────┘
```

---

## 三、场景详解

### 场景 1: Actor 内 — 有 vs 无 nonisolated

```swift
actor Temperature {
    let unit: String         // let: 不可变
    var currentValue: Double // var: 需要保护

    // ✅ nonisolated: 只访问 let，不需要保护
    nonisolated var unitSymbol: String {
        switch unit {
        case "celsius": return "°C"
        default: return unit
        }
    }

    // 🔒 默认 isolated: 修改 var，需要 await
    func update(to value: Double) {
        currentValue = value
    }
}

let temp = Temperature(unit: "celsius", value: 25.0)
temp.unitSymbol           // ← 同步调用，不需要 await
await temp.currentValue   // ← 必须 await
```

### 场景 2: Actor 遵守协议必须 nonisolated

`CustomStringConvertible` 的 `description` 是同步属性，而 actor 成员默认需要 `await`（异步）。签名不匹配 → 编译错误。

```swift
actor Student: CustomStringConvertible {
    let id: Int
    let name: String
    var score: Int

    // ❌ 不加 nonisolated → 编译错误
    // ✅ 加上 nonisolated → 编译通过
    nonisolated var description: String {
        "Student(id: \(id), name: \(name))"
        // ⚠️ 不能访问 score（var，被隔离）
    }
}
```

常见需要 nonisolated 的协议：
- `CustomStringConvertible` (description)
- `Hashable` (hash(into:))
- `Equatable` (==)
- `Codable` (encode(to:) / init(from:))

### 场景 3: MainActor 默认隔离下退出

项目设置 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` 后，所有类型成员默认在主线程执行。纯计算函数应该用 nonisolated 退出：

```swift
struct MathHelper {
    // 不加 nonisolated → 默认 @MainActor → 只能在主线程
    // 加上 nonisolated → 可以在任意线程同步调用
    nonisolated static func fibonacci(_ n: Int) -> Int {
        guard n > 1 else { return n }
        var a = 0, b = 1
        for _ in 2...n { let t = a + b; a = b; b = t }
        return b
    }
}

Task.detached {
    let result = MathHelper.fibonacci(30) // ✅ 后台线程执行，不卡 UI
}
```

### 场景 4: nonisolated 的限制

**编译器强制**：nonisolated 成员不能访问 `var` 属性。

```swift
actor ShoppingCart {
    let cartId: String
    var items: [String] = []

    // ✅ 只读 let → 可以 nonisolated
    nonisolated var shareLink: String {
        "https://shop.com/cart/\(cartId)"
    }

    // ❌ 编译错误：不能在 nonisolated 中访问 var items
    // nonisolated var itemCount: Int { items.count }
}
```

### 场景 5: 实际项目典型用法

```swift
actor APIClient {
    let baseURL: String
    let apiKey: String
    var requestCount: Int = 0

    // ✅ nonisolated: 构建 URL 是纯计算，只读 let
    nonisolated func buildURL(path: String) -> URL? {
        URL(string: "\(baseURL)\(path)")
    }

    // ✅ nonisolated: 构建请求头是纯计算
    nonisolated func authHeaders() -> [String: String] {
        ["Authorization": "Bearer \(apiKey)"]
    }

    // 🔒 isolated: 修改 requestCount
    func fetch(path: String) async throws -> Data { ... }
}
```

---

## 四、nonisolated 决策树

```
这个方法/属性需要访问 var（可变状态）吗？
├── 是 → 保持默认 isolated（不加 nonisolated）
└── 否 → 它是纯计算 / 只读 let 吗？
    ├── 是 → 加 nonisolated ✅
    │   好处: 不需要 await，可以在任意线程同步调用
    └── 否 → 保持 isolated
```

---

## 五、Codable 与 nonisolated（常见痛点）

### 问题描述

开启 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` 后，定义的 struct/enum 在反序列化时报错：

```
Main actor-isolated conformance of 'Post' to 'Decodable' 
cannot be used in nonisolated context; 
this is an error in the Swift 6 language mode
```

### 根因分析

```
编译器视角:
struct Post: Codable  →  @MainActor struct Post: @MainActor Codable

自动合成的 init(from decoder: Decoder) 也是 @MainActor
但 JSONDecoder.decode() 是 nonisolated → 签名不匹配 → 报错
```

### 三种解决方案

#### 方案 1: `nonisolated` 整个类型（推荐）

```swift
nonisolated struct Post: Codable, Sendable {
    let userId: Int
    let id: Int
    let title: String
    let body: String
}
```

**适用于**：纯数据模型（绝大多数情况）

#### 方案 2: `nonisolated` 协议一致性（Swift 6.1+）

```swift
struct Post: nonisolated Codable, Sendable { ... }
// 或
extension Post: nonisolated Codable {}
```

**适用于**：类型既有 Codable 又有 @MainActor 方法的混合场景（少见）

#### 方案 3: `@preconcurrency`（不推荐，仅过渡期）

```swift
struct Post: @preconcurrency Codable, Sendable { ... }
```

**问题**：只是压制编译器警告，不解决根本问题，Swift 6 严格模式下仍会报错

### 方案对比

| | 方案 1: nonisolated 整个类型 | 方案 2: nonisolated 协议 | 方案 3: @preconcurrency |
|---|---|---|---|
| **效果** | 整个类型退出 MainActor | 只有 Codable 相关方法退出 | 编译器不报错但问题仍在 |
| **Swift 版本** | Swift 5.10+ | Swift 6.1+ | Swift 5.9+ |
| **安全性** | ✅ 安全 | ✅ 安全 | ⚠️ 只是推迟问题 |
| **推荐度** | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐ |

### 风险分析：对纯数据类型加 nonisolated 有风险吗？

**没有风险。** 理由：

1. **值类型是拷贝语义**，不存在共享可变状态竞争
2. **已经遵守 Sendable**，可以安全跨并发域传递
3. **Codable 编解码是纯数据操作**，不该绑定到主线程
4. **MainActor 隔离是为 UI 操作设计的**，纯数据不需要

### 决策原则

```
这个类型操作 UI 吗？
├── 否 → nonisolated（数据模型、工具函数、纯计算）
└── 是 → 保持 @MainActor（ViewController、View 等 UI 组件）
```

`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` 是一把"大伞"，把所有类型都保护起来。纯数据模型不需要这把伞，用 `nonisolated` 把它们拿出来是完全正确的做法。

---

## 六、对应 Demo

- **Step 13** (`Chapter13_Nonisolated/NonisolatedViewController.swift`): 5个按钮分别演示 5 种场景

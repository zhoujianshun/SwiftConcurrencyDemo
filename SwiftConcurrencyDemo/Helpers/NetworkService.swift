import Foundation

/// 共享网络工具，基于 JSONPlaceholder 免费 API
enum NetworkService {

    static let baseURL = "https://jsonplaceholder.typicode.com"

    // MARK: - Models

    nonisolated struct Post: Codable, Sendable {
        let userId: Int
        let id: Int
        let title: String
        let body: String
    }

    struct Todo: Codable, Sendable {
        let userId: Int
        let id: Int
        let title: String
        let completed: Bool
    }

    struct User: Codable, Sendable {
        let id: Int
        let name: String
        let username: String
        let email: String
    }

    // MARK: - async/await API

    static func fetchPosts(count: Int = 5) async throws -> [Post] {
        let url = URL(string: "\(baseURL)/posts")!
        let (data, _) = try await URLSession.shared.data(from: url)
        let posts = try JSONDecoder().decode([Post].self, from: data)
        return Array(posts.prefix(count))
    }

    static func fetchPost(id: Int) async throws -> Post {
//        try await simulateWork(seconds: 2, label: "2222")
        let url = URL(string: "\(baseURL)/posts/\(id)")!
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(Post.self, from: data)
    }

    static func fetchTodos(count: Int = 5) async throws -> [Todo] {
        let url = URL(string: "\(baseURL)/todos")!
        let (data, _) = try await URLSession.shared.data(from: url)
        let todos = try JSONDecoder().decode([Todo].self, from: data)
        return Array(todos.prefix(count))
    }

    static func fetchUser(id: Int) async throws -> User {
        let url = URL(string: "\(baseURL)/users/\(id)")!
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(User.self, from: data)
    }

    static func fetchUsers() async throws -> [User] {
        let url = URL(string: "\(baseURL)/users")!
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode([User].self, from: data)
    }

    // MARK: - 传统回调 API（用于 Continuation 演示）

    static func fetchPostWithCallback(id: Int, completion: @escaping (Result<Post, Error>) -> Void) {
        let url = URL(string: "\(baseURL)/posts/\(id)")!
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

    // MARK: - 模拟耗时操作
    @discardableResult
    static func simulateWork(seconds: Double, label: String) async throws -> String {
        try await Task.sleep(for: .seconds(seconds))
        return "[\(label)] 完成，耗时 \(seconds)s"
    }
}

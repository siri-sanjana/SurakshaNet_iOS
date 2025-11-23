import Foundation
import CryptoKit

struct User: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var username: String
    var passwordHash: String
    var age: Int
    var gender: String
}

final class UsersStore {
    static let shared = UsersStore()
    private let key = "usersDB"
    private init() {}
    private func load() -> [User] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([User].self, from: data)) ?? []
    }
    private func save(_ users: [User]) {
        if let data = try? JSONEncoder().encode(users) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
    func find(username: String) -> User? {
        load().first { $0.username.caseInsensitiveCompare(username) == .orderedSame }
    }
    func register(name: String, username: String, password: String, age: Int, gender: String) -> User? {
        guard find(username: username) == nil else { return nil }
        let hash = Self.sha256(password)
        var users = load()
        let user = User(id: UUID().uuidString, name: name, username: username, passwordHash: hash, age: age, gender: gender)
        users.append(user)
        save(users)
        return user
    }
    func verify(username: String, password: String) -> User? {
        guard let user = find(username: username) else { return nil }
        return user.passwordHash == Self.sha256(password) ? user : nil
    }
    func updateName(for id: String, newName: String) -> User? {
        var users = load()
        guard let idx = users.firstIndex(where: { $0.id == id }) else { return nil }
        users[idx].name = newName
        save(users)
        return users[idx]
    }
    private static func sha256(_ s: String) -> String {
        let data = Data(s.utf8)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

final class UserSession {
    static let shared = UserSession()
    private let key = "currentUser"
    private init() {}
    var currentUser: User? {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
            return try? JSONDecoder().decode(User.self, from: data)
        }
        set {
            if let value = newValue, let data = try? JSONEncoder().encode(value) {
                UserDefaults.standard.set(data, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }
    func login(username: String, password: String) -> User? {
        if let user = UsersStore.shared.verify(username: username, password: password) {
            currentUser = user
            return user
        }
        return nil
    }
    func register(name: String, username: String, password: String, age: Int, gender: String) -> User? {
        if let user = UsersStore.shared.register(name: name, username: username, password: password, age: age, gender: gender) {
            currentUser = user
            return user
        }
        return nil
    }
    func logout() {
        currentUser = nil
    }
}
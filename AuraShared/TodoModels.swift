import Foundation
import SwiftUI

public struct TodoItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var isCompleted: Bool
    public var isStarred: Bool
    public var createdAt: Date
    public var listID: UUID?

    enum CodingKeys: String, CodingKey {
        case id, title, isCompleted, isStarred, createdAt, listID
    }

    public init(
        id: UUID = UUID(),
        title: String,
        isCompleted: Bool = false,
        isStarred: Bool = false,
        createdAt: Date = Date(),
        listID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.isStarred = isStarred
        self.createdAt = createdAt
        self.listID = listID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        isCompleted = try container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        isStarred = try container.decodeIfPresent(Bool.self, forKey: .isStarred) ?? false
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        listID = try container.decodeIfPresent(UUID.self, forKey: .listID)
    }
}

public struct TodoList: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var colorHex: String
    public var items: [TodoItem]
    public var sortOrder: Int
    /// When true, this list is shown simultaneously in multi-list widgets/overlays.
    public var isPinnedVisible: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "5B8CFF",
        items: [TodoItem] = [],
        sortOrder: Int = 0,
        isPinnedVisible: Bool = true
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.items = items
        self.sortOrder = sortOrder
        self.isPinnedVisible = isPinnedVisible
    }

    public var incompleteCount: Int {
        items.filter { !$0.isCompleted }.count
    }

    public var completedCount: Int {
        items.filter(\.isCompleted).count
    }

    public var accentColor: Color {
        Color(hex: colorHex) ?? Color(red: 0.36, green: 0.55, blue: 1.0)
    }

    /// Starred first, then open tasks, then completed; newest within each group.
    public func sortedItems(showCompleted: Bool = true) -> [TodoItem] {
        let filtered = showCompleted ? items : items.filter { !$0.isCompleted }
        return filtered.sorted { lhs, rhs in
            if lhs.isStarred != rhs.isStarred { return lhs.isStarred && !rhs.isStarred }
            if lhs.isCompleted != rhs.isCompleted { return !lhs.isCompleted && rhs.isCompleted }
            return lhs.createdAt > rhs.createdAt
        }
    }
}

public extension Color {
    init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

public enum TodoListPalette {
    public static let colors = ["5B8CFF", "34D399", "FBBF24", "F472B6", "A78BFA", "22D3EE", "FB7185"]

    public static func nextColor(after existing: [TodoList]) -> String {
        let used = Set(existing.map(\.colorHex))
        return colors.first { !used.contains($0) } ?? colors[existing.count % colors.count]
    }
}

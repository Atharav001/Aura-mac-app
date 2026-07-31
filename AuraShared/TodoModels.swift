import Foundation
import SwiftUI

public struct TodoItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var isCompleted: Bool
    public var createdAt: Date
    public var listID: UUID?

    public init(
        id: UUID = UUID(),
        title: String,
        isCompleted: Bool = false,
        createdAt: Date = Date(),
        listID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.createdAt = createdAt
        self.listID = listID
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

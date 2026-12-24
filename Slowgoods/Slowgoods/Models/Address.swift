import Foundation

struct Address: Codable, Sendable, Hashable {
    var name = ""
    var email = ""
    var street = ""
    var postcode = ""
    var town = ""

    enum Field: String, CaseIterable, Sendable, Identifiable {
        case name, email, street, postcode, town
        var id: String { rawValue }
    }

    subscript(field: Field) -> String {
        get {
            switch field {
            case .name: name
            case .email: email
            case .street: street
            case .postcode: postcode
            case .town: town
            }
        }
        set {
            switch field {
            case .name: name = newValue
            case .email: email = newValue
            case .street: street = newValue
            case .postcode: postcode = newValue
            case .town: town = newValue
            }
        }
    }

    /// Nil when the field is fine, otherwise what to do about it.
    func problem(with field: Field) -> String? {
        let value = self[field].trimmingCharacters(in: .whitespacesAndNewlines)
        switch field {
        case .name:
            return value.count >= 2 ? nil : "Add a name."
        case .email:
            return Self.looksLikeEmail(value) ? nil : "Check the email address. It should look like ada@example.com."
        case .street:
            guard value.count >= 4 else { return "Add a street and house number." }
            return value.contains(where: \.isNumber) ? nil : "Add the house number too."
        case .postcode:
            let kept = value.filter { $0.isLetter || $0.isNumber }
            return (3...10).contains(kept.count) && kept.contains(where: \.isNumber) ? nil : "Add a postcode."
        case .town:
            return value.count >= 2 ? nil : "Add a town or city."
        }
    }

    var problems: [Field: String] {
        Dictionary(uniqueKeysWithValues: Field.allCases.compactMap { field in problem(with: field).map { (field, $0) } })
    }

    /// The same address with stray spaces removed, ready to store.
    var tidied: Address {
        var copy = self
        for field in Field.allCases { copy[field] = self[field].trimmingCharacters(in: .whitespacesAndNewlines) }
        return copy
    }

    /// Catches typing slips, not fakes. Only a sent email proves an address.
    private static func looksLikeEmail(_ value: String) -> Bool {
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !value.contains(" ") else { return false }
        let host = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        return host.count >= 2 && host.allSatisfy { !$0.isEmpty } && (host.last?.count ?? 0) >= 2
    }
}

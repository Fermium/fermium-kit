#if os(macOS)
import Foundation

public enum APIContract {
    public static func assertDocumented(routes: [(method: String, path: String)], description: APIDescription) -> [String] {
        var problems: [String] = []
        let routeKeys = Set(routes.map { "\($0.method) \($0.path)" })
        let documented = Set(description.endpoints.map { "\($0.verb.rawValue) \($0.path)" })
        for key in routeKeys.subtracting(documented).sorted() {
            problems.append("\(key) is a route but is missing from the description")
        }
        for key in documented.subtracting(routeKeys).sorted() {
            problems.append("\(key) is described but has no route")
        }
        var seen = Set<String>()
        for e in description.endpoints where !seen.insert(e.operationID).inserted {
            problems.append("operation id \(e.operationID) is used twice")
        }
        let names = Set(description.components.map(\.0))
        for e in description.endpoints {
            for c in e.body + e.responses.flatMap(\.content) {
                for name in refs(c.schema) where !names.contains(name) {
                    problems.append("\(e.operationID) refers to \(name), which has no component")
                }
            }
        }
        for (owner, schema) in description.components {
            for name in refs(schema) where !names.contains(name) {
                problems.append("component \(owner) refers to \(name), which has no component")
            }
        }
        let codes = Set(description.responseComponents.map(\.code))
        for e in description.endpoints {
            for r in e.responses where r.component != nil && !codes.contains(r.status) {
                problems.append("\(e.operationID) answers \(r.status) with no shared response for it")
            }
        }
        return problems
    }

    static func refs(_ schema: Schema) -> [String] {
        switch schema {
        case .ref(let name, _): [name]
        case .array(let item, _): refs(item)
        case .object(let fields, _): fields.flatMap { refs($0.schema) }
        default: []
        }
    }
}
#endif

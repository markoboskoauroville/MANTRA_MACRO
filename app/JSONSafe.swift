// JSONSafe.swift: v57 (23.12.2026). JSONSerialization raises an Objective-C exception on an infinite or NaN number; `try?`
// does not catch it and the app aborts (v56 went down on `macro ax-tree` of a filled Mac Cleaner list). Every HTTP answer is
// encoded here: a number JSON cannot hold becomes null, and anything else JSON cannot hold becomes an error answer.
import Foundation

enum JSONSafe {
    static func clean(_ v: Any) -> Any {
        if let d = v as? [String: Any] { return d.mapValues { clean($0) } }
        if let a = v as? [Any] { return a.map { clean($0) } }
        if let n = v as? NSNumber, !n.doubleValue.isFinite { return NSNull() }
        return v
    }
    static func data(_ o: [String: Any]) -> Data {
        let c = clean(o)
        guard JSONSerialization.isValidJSONObject(c), let d = try? JSONSerialization.data(withJSONObject: c) else {
            return Data(#"{"ok":false,"error":"the answer could not be written as JSON"}"#.utf8)
        }
        return d
    }
}

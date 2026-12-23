// Run by the GitHub workflow (never on Marko's Mac):
//   swiftc -O -swift-version 5 -parse-as-library app/JSONSafe.swift tests/JSONSafeTests.swift -o build/json_tests && build/json_tests
import CoreGraphics
import Foundation

@main enum JSONSafeTests {
    static var bad = 0
    static func check(_ ok: Bool, _ what: String) { print((ok ? "ok    " : "FAIL  ") + what); if !ok { bad += 1 } }
    static func back(_ o: [String: Any]) -> [String: Any] { (try? JSONSerialization.jsonObject(with: JSONSafe.data(o))) as? [String: Any] ?? [:] }
    static func main() {
        // the shape that took v56 down: tree > node > children > frame with an infinite number
        let inf: [String: Any] = ["x": Double.infinity, "y": -Double.infinity, "w": Double.nan, "h": 12.0]
        let o = back(["ok": true, "tree": [["ref": "w0", "children": [["ref": "w0/0", "frame": inf]]]] as [[String: Any]]])
        let node = (((o["tree"] as? [[String: Any]])?.first)?["children"] as? [[String: Any]])?.first
        let f = node?["frame"] as? [String: Any]
        check(o["ok"] as? Bool == true, "an infinite frame deep in the tree: still an answer")
        check(node?["ref"] as? String == "w0/0", "the element itself is there")
        check(f?["x"] is NSNull && f?["y"] is NSNull && f?["w"] is NSNull, "infinity, -infinity and NaN are null")
        check(f?["h"] as? Double == 12, "the finite number next to them stays")
        check(back(["v": CGFloat.infinity])["v"] is NSNull, "a CGFloat too")
        check(back(["v": NSNumber(value: Float.infinity)])["v"] is NSNull, "an NSNumber too")
        let p = back(["b": false, "i": 7, "s": "ž", "n": NSNull(), "a": [1, 2.5]])
        check(p["b"] as? Bool == false && p["i"] as? Int == 7 && p["s"] as? String == "ž" && p["n"] is NSNull && (p["a"] as? [Double]) == [1, 2.5], "ordinary values are unchanged")
        check(String(decoding: JSONSafe.data(["b": true]), as: UTF8.self) == #"{"b":true}"#, "true stays true, not 1")
        check(back(["d": Date()])["ok"] as? Bool == false, "a value JSON has no word for: an error answer, no crash")
        print(bad == 0 ? "ALL OK" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
    }
}

import XCTest

/// Reads where one app appears in App Store search, on the device the test runs on.
/// It drives the App Store app itself, so the order is the one a person sees on that device and account.
/// Terms, app name and depth come from `run.sh` through TEST_RUNNER_ environment variables.
final class StoreSearchTests: XCTestCase {
    private struct Row {
        let index: Int
        let advert: Bool
        let label: String
    }

    func testSearchPositions() throws {
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        let terms = (env["STORE_TERMS"] ?? "nightwatch").split(separator: "|").map(String.init)
        let appName = env["STORE_APP"] ?? "Nightwatch: Clear Sky Alerts"
        let depth = Int(env["STORE_DEPTH"] ?? "") ?? 50
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let store = XCUIApplication(bundleIdentifier: "com.apple.AppStore")

        for term in terms {
            store.terminate()
            var query = URLComponents(string: "itms-apps://search.itunes.apple.com/WebObjects/MZSearch.woa/wa/search")!
            query.queryItems = [URLQueryItem(name: "media", value: "software"), URLQueryItem(name: "term", value: term)]
            XCUIDevice.shared.system.open(query.url!)
            let results = store.collectionViews["AppStore.searchResults"]
            guard results.cells.firstMatch.waitForExistence(timeout: 20) else {
                report(["term": term, "device": device, "error": "no results appeared"])
                continue
            }
            sleep(2)

            var rows: [Int: Row] = [:]
            var idlePasses = 0
            while idlePasses < 3 {
                let before = rows.count
                for row in try visibleRows(in: results) { rows[row.index] = row }
                if rows.values.contains(where: { !$0.advert && $0.label.hasPrefix(appName) }) { break }
                if rows.values.filter({ !$0.advert }).count >= depth { break }
                idlePasses = rows.count == before ? idlePasses + 1 : 0
                // A held drag, not a flick: no momentum, so no result scrolls past unread.
                let from = results.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                let to = results.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
                from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.3)
            }

            let ordered = rows.values.sorted { $0.index < $1.index }
            for row in ordered { print("STOREROW|\(device)|\(term)|\(row.index)|\(row.advert ? "ad" : "result")|\(row.label)") }
            let highest = ordered.last?.index ?? -1
            let missing = (0...max(highest, 0)).filter { rows[$0] == nil }
            let unpaid = ordered.filter { !$0.advert }
            var line: [String: Any] = ["term": term, "device": device, "unpaidSeen": unpaid.count, "slotsSeen": ordered.count, "missingSlots": missing]
            if let hit = unpaid.firstIndex(where: { $0.label.hasPrefix(appName) }) {
                line["position"] = hit + 1
                line["slot"] = unpaid[hit].index + 1
                line["advertsAbove"] = ordered.filter { $0.advert && $0.index < unpaid[hit].index }.count
            }
            report(line)
        }
        store.terminate()
    }

    /// One read of the screen: every search-result cell with its place in the list and its accessibility label.
    private func visibleRows(in results: XCUIElement) throws -> [Row] {
        var found: [Row] = []
        func walk(_ node: XCUIElementSnapshot) {
            if node.elementType == .cell, node.identifier.contains("searchResult["),
               let index = Self.index(in: node.identifier) {
                let label = Self.firstLabel(in: node) ?? ""
                let advert = label.hasPrefix("Advertisement")
                let name = advert ? String(label.dropFirst("Advertisement, ".count)) : label
                found.append(Row(index: index, advert: advert, label: name))
                return
            }
            node.children.forEach(walk)
        }
        walk(try results.snapshot())
        return found
    }

    private static func index(in identifier: String) -> Int? {
        guard let range = identifier.range(of: "index=") else { return nil }
        return Int(identifier[range.upperBound...].prefix { $0.isNumber })
    }

    private static func firstLabel(in node: XCUIElementSnapshot) -> String? {
        if node.elementType == .button, !node.label.isEmpty { return node.label }
        for child in node.children { if let label = firstLabel(in: child) { return label } }
        return nil
    }

    private func report(_ line: [String: Any]) {
        let data = try! JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])
        print("STORE|" + String(decoding: data, as: UTF8.self))
    }
}

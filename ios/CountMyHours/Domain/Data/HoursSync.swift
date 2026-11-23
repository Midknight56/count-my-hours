import Foundation
import HybridKit

/// Count My Hours rows live under the kinds of shared/tables/collections.domain.json, so the shell's sync table journals,
/// pulls and deletes them: `shifts/<id>`, `stubs/<id>`, `cards/<id>`, and a shift's history at `shifts/<id>/revisions/<id>`.
extension AppModel {
  static let shiftsKind = "shifts"
  static let stubsKind = "stubs"
  static let cardsKind = "cards"
  static func revisionsKind(shift id: String) -> String { "\(shiftsKind)/\(id)/revisions" }

  /// The rows straight under one collection kind, without the rows nested under them.
  func hoursRows<T: Decodable>(_ kind: String, as type: T.Type) -> [T] {
    let depth = kind.split(separator: "/").count + 1
    return store.records.filter { $0.key.hasPrefix(kind + "/") && $0.key.split(separator: "/").count == depth }
      .keys.compactMap { key in store.get(kind, String(key.dropFirst(kind.count + 1)), as: type) }
  }

  /// Rows saved before the table kinds (`shift/<id>`, `revision/<id>`, ...) move once to their table kinds.
  func moveHoursRowsToTableKinds() {
    let old = ["shift": Self.shiftsKind, "stub": Self.stubsKind, "card": Self.cardsKind]
    var moved: [(kind: String, id: String, value: JSONValue)] = []
    for (key, value) in store.records {
      let parts = key.split(separator: "/").map(String.init)
      guard parts.count == 2 else { continue }
      if let kind = old[parts[0]] {
        moved.append((kind, parts[1], value))
      } else if parts[0] == "revision", let target = value["target"]?.stringValue {
        moved.append((Self.revisionsKind(shift: target), parts[1], value))
      }
    }
    guard !moved.isEmpty else { return }
    do {
      try store.replace(kinds: ["shift", "stub", "card", "revision"], with: moved)
      reload()
      journalSync(put: moved.map { ($0.kind, $0.id) }, remove: [])
    } catch {
      lastError = "Rows not moved. \(error)"  // words-ok: for logs and tests, no screen shows it
    }
  }

  /// After a sign in on a phone that already keeps the workspace: the account's rows this phone does not have yet.
  func loadLinkedHours() async {
    guard let workspace, hoursSettings != nil, activeHoursScope == nil, online, consent.syncOn, signedIn,
          let accountSync, let remote = syncRemote, let uid = await accountSync.signedInUid() else { return }
    let base = "users/\(uid)/" + Self.workspacePath
    var tree: [String: JSONValue] = [:]
    do {
      for collection in syncTable.top {
        for document in try await remote.documents(base + "/" + collection) {
          tree["\(Self.workspacePath)/\(collection)/\(document.id)"] = document.data
          for child in syncTable.children(of: collection) {
            let folder = "\(collection)/\(document.id)/\(child)"
            for nested in try await remote.documents(base + "/" + folder) {
              tree["\(Self.workspacePath)/\(folder)/\(nested.id)"] = nested.data
            }
          }
        }
      }
      guard await accountSync.signedInUid() == uid, self.workspace == workspace, activeHoursScope == nil,
            let scope = prepareHoursScope(), scope.uid == nil || scope.uid == uid else { return }
      // A workspace already kept on this iPhone may have local changes waiting.
      let missing = pulledRows(tree).filter { store.records["\($0.kind)/\($0.id)"] == nil }
      try store.replace(kinds: [], with: missing)
      reload()
    } catch {
      // The records remain available on the account and can be read when signal returns.
      return
    }
  }

  /// Saves rows of the hours scope; the shell journals each one under its table path.
  @discardableResult
  func commitHours(_ puts: [(kind: String, id: String, value: any Encodable)]) -> Bool {
    guard prepareHoursScope() != nil else { return false }
    return commit(puts)
  }
}

import Foundation
import HybridKit

/// The shell can replace its workspace when a different account is selected.
/// Park the hours records with the workspace they belong to before accepting any
/// writes for the replacement, and address device-only records by that same scope.
nonisolated struct HoursScope: Equatable {
  let workspaceStamp: String
  let uid: String?
  let id: String

  init(workspaceStamp: String, uid: String?, id: String) {
    self.workspaceStamp = workspaceStamp
    self.uid = uid
    self.id = id
  }

  init?(_ value: JSONValue?) {
    guard let stamp = value?["workspace_stamp"]?.stringValue, let id = value?["id"]?.stringValue else { return nil }
    self.init(workspaceStamp: stamp, uid: value?["uid"]?.stringValue, id: id)
  }

  var json: JSONValue {
    .object(["workspace_stamp": .string(workspaceStamp), "uid": uid.map(JSONValue.string) ?? .null, "id": .string(id)])
  }

  func matches(workspace: Workspace, uid: String?) -> Bool {
    workspace.createdAt == workspaceStamp && (self.uid == nil || self.uid == uid)
  }
}

struct HoursScopeRecord: Encodable {
  let workspace_stamp: String
  let uid: String?
  let id: String

  init(_ scope: HoursScope) {
    workspace_stamp = scope.workspaceStamp
    uid = scope.uid
    id = scope.id
  }
}

extension AppModel {
  var hoursOwner: String? { linker?.currentUID ?? defaults.string(forKey: Self.ownerKey) }

  var activeHoursScope: HoursScope? {
    guard let workspace, let scope = HoursScope(store.records["hours_scope/self"]),
          scope.matches(workspace: workspace, uid: hoursOwner) else { return nil }
    return scope
  }

  func prepareHoursScope() -> HoursScope? {
    guard let workspace, !storeUnreadable, !accountSwitching, !deletingData else { return nil }
    let previous = HoursScope(store.records["hours_scope/self"])
    let owner = hoursOwner
    if let active = activeHoursScope {
      guard active.uid == nil, let owner else { return active }
      let bound = HoursScope(workspaceStamp: active.workspaceStamp, uid: owner, id: active.id)
      do {
        try store.put(json: bound.json, kind: "hours_scope", id: "self")
        return bound
      } catch {
        return nil
      }
    }

    let kinds = Set(syncTable.top)
    let archive = store.records.filter { $0.key.hasPrefix("hours_parked/") }
    let prior = archive.sorted { $0.key < $1.key }.first { _, item in
      HoursScope(item["scope"])?.matches(workspace: workspace, uid: owner) == true
    }
    let incoming = HoursScope(prior?.value["scope"])
      ?? HoursScope(workspaceStamp: workspace.createdAt, uid: owner, id: Dates.newId())

    var rows: [(kind: String, id: String, value: JSONValue)] = [("hours_scope", "self", incoming.json)]
    for (key, value) in prior?.value["records"]?.objectValue ?? [:] {
      // A nested row's kind is everything before its id: shifts/<id>/revisions.
      guard let cut = key.lastIndex(of: "/"), let top = key.split(separator: "/").first,
            kinds.contains(String(top)) else { continue }
      rows.append((String(key[..<cut]), String(key[key.index(after: cut)...]), value))
    }
    for (path, records) in archive where path != prior?.key {
      rows.append(("hours_parked", String(path.dropFirst("hours_parked/".count)), records))
    }
    if let previous {
      let records = store.records.filter { key, _ in
        key.firstIndex(of: "/").map { kinds.contains(String(key[..<$0])) } ?? false
      }
      rows.append(("hours_parked", previous.id, .object(["scope": previous.json, "records": .object(records)])))
    }

    do {
      try store.replace(kinds: Array(kinds) + ["hours_scope", "hours_parked"], with: rows)
      reload()
      return incoming
    } catch {
      return nil
    }
  }

  func scopedHoursPrivate<Value: Decodable>(_ kind: String, as type: Value.Type) -> [Value] {
    guard let scope = activeHoursScope else { return [] }
    return privateStore.all(kind + "_" + scope.id, as: type)
  }

  func getHoursPrivate<Value: Decodable>(_ kind: String, _ id: String, as type: Value.Type) -> Value? {
    guard let scope = activeHoursScope else { return nil }
    return privateStore.get(kind + "_" + scope.id, id, as: type)
  }

  func putHoursPrivate(_ kind: String, _ id: String, _ value: any Encodable) -> Bool {
    guard let scope = prepareHoursScope() else { return false }
    return commitPrivate([(kind + "_" + scope.id, id, value)])
  }
}

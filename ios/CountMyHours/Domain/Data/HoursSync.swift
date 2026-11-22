import Foundation
import HybridKit

/// The domain uses the shell's journal and switch for the child collections of a workspace.
nonisolated enum HoursSync {
  static let collections = ["shift": "shifts", "stub": "stubs", "card": "cards", "revision": "revisions"]

  static func path(workspace: String, kind: String, id: String) -> String? {
    guard let collection = collections[kind], !id.isEmpty, !id.contains("/") else { return nil }
    return "\(workspace)/\(collection)/\(id)"
  }
}

/// Firestore does not cascade a document deletion to its child collections. The shell
/// deletes the workspace after its account marker, so clear those children in that step.
nonisolated struct HoursAccountRemote: AccountRemote {
  let base: any AccountRemote

  func signInQuietly() async -> AccountSignIn { await base.signInQuietly() }
  func write(_ path: String, _ data: JSONValue) async -> RemoteWrite { await base.write(path, data) }
  func read(_ path: String) async throws -> JSONValue? { try await base.read(path) }
  func documents(_ collection: String) async throws -> [RemoteDocument] { try await base.documents(collection) }
  func markDeletion(_ path: String) async -> RemoteWrite { await base.markDeletion(path) }
  func refreshSession() async { await base.refreshSession() }
  func deleteUser() async -> Bool { await base.deleteUser() }

  func delete(_ path: String) async -> RemoteWrite {
    let parts = path.split(separator: "/")
    if parts.count == 4, parts[0] == "users", parts[2] == "workspaces" {
      do {
        for child in HoursSync.collections.values.sorted() {
          let collection = path + "/" + child
          while true {
            let records = try await base.documents(collection)
            if records.isEmpty { break }
            for record in records {
              let result = await base.delete(collection + "/" + record.id)
              if result != .ok { return result }
            }
          }
        }
      } catch {
        return .offline
      }
    }
    return await base.delete(path)
  }
}

extension AppModel {
  func connectHoursSync() {
    guard let existing = syncRemote, !(existing is HoursAccountRemote), let journal = syncJournal else { return }
    let remote = HoursAccountRemote(base: existing)
    var schemas = Self.syncSchemas(guards)
    for kind in HoursSync.collections.keys { schemas[kind] = guards[kind + ".schema.json"] }
    syncRemote = remote
    accountSync = AccountSync(remote: remote, journal: journal, schemas: schemas, signal: flags,
                              syncOn: { [syncFlag] in syncFlag.isOn })
  }

  func loadLinkedHours() async {
    guard let workspace, hoursSettings != nil, activeHoursScope == nil, online, consent.syncOn, signedIn,
          let accountSync, let remote = syncRemote, let uid = await accountSync.signedInUid() else { return }
    let base = "users/\(uid)/" + Self.workspacePath
    var records: [(kind: String, id: String, value: JSONValue)] = []
    do {
      for (kind, collection) in HoursSync.collections {
        for document in try await remote.documents(base + "/" + collection) {
          guard document.data["id"]?.stringValue == document.id,
                case var .object(fields) = document.data else { continue }
          if kind == "stub" { fields["quotes"] = .object([:]) }
          let value = JSONValue.object(fields)
          if store.passes(kind + ".schema.json", value) { records.append((kind, document.id, value)) }
        }
      }
      guard await accountSync.signedInUid() == uid, self.workspace == workspace, activeHoursScope == nil,
            let scope = prepareHoursScope(), scope.uid == nil || scope.uid == uid else { return }
      // A workspace already kept on this iPhone may have local changes waiting.
      let missing = records.filter { store.records["\($0.kind)/\($0.id)"] == nil }
      try store.replace(kinds: [], with: missing)
      reload()
    } catch {
      // The records remain available on the account and can be read when signal returns.
      return
    }
  }

  @discardableResult
  func commitHours(_ puts: [(kind: String, id: String, value: any Encodable)]) -> Bool {
    connectHoursSync()
    guard prepareHoursScope() != nil, commit(puts) else { return false }
    let changes = puts.compactMap { put -> SyncChange? in
      guard let path = HoursSync.path(workspace: Self.workspacePath, kind: put.kind, id: put.id),
            let record = store.records["\(put.kind)/\(put.id)"]?.objectValue else { return nil }
      let after = hoursCloudShape(kind: put.kind, record: record)
      return SyncChange(id: Dates.newId(), path: path, kind: put.kind, after: after)
    }
    guard !changes.isEmpty else { return true }
    syncWaiting += changes.count
    guard let syncJournal else { return true }
    let previous = syncChain
    let owner = defaults.string(forKey: Self.ownerKey)
    syncChain = Task {
      await previous?.value
      let journal: any SyncJournal
      if let owner, owner != defaults.string(forKey: Self.ownerKey) {
        journal = FileSyncJournal(url: ownerFolder(owner).appending(path: "sync-journal.json"))
      } else {
        journal = syncJournal
      }
      do {
        for change in changes { try await journal.add(change) }
      } catch {
        lastError = String(describing: error)
      }
    }
    if consent.syncOn { Task { await syncAccount() } }
    return true
  }

  private func hoursCloudShape(kind: String, record: [String: JSONValue]) -> JSONValue {
    guard let properties = guards[kind + ".schema.json"]?.schema["properties"]?.objectValue else { return .object([:]) }
    var safe = record.filter { properties[$0.key] != nil }
    if kind == "stub" { safe["quotes"] = .object([:]) }
    if kind == "shift", let text = safe["note"]?.stringValue, containsHoursPrivateText(text) {
      safe["note"] = .string("")
    }
    if kind == "revision", safe["field"]?.stringValue == "note" {
      for key in ["old", "new"] {
        if let text = safe[key]?.stringValue, containsHoursPrivateText(text) { safe[key] = .string("") }
      }
    }
    return .object(safe)
  }
}

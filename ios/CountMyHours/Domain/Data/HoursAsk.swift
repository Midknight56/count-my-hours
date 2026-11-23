import Foundation
import HybridKit
import Observation

/// The one cloud ask on screen. A feature's first cloud send waits here until the person presses Send or Not now on the
/// send sheet; Send keeps the feature's yes, so later sends of that feature go up without the sheet (as web's askUp).
@MainActor @Observable
final class HoursAsk {
  static let shared = HoursAsk()
  var request: AppModel.SendRequest?
  /// The ask is for a job that waits in the queue: it may be answered offline.
  private(set) var queued = false
  private var answer: CheckedContinuation<Bool, Never>?

  func ask(_ request: AppModel.SendRequest, queued: Bool = false) async -> Bool {
    answer?.resume(returning: false)
    self.queued = queued
    self.request = request
    return await withCheckedContinuation { answer = $0 }
  }

  func finish(_ yes: Bool) {
    request = nil
    answer?.resume(returning: yes)
    answer = nil
  }
}

extension AppModel {
  /// True when this send may go up: the feature's saved yes logs it, else the send sheet asks (its Send logs it).
  /// A send with a picture asks every time, and the sheet holds Send until the image tick.
  func askBeforeCloud(_ request: SendRequest) async -> Bool {
    if !request.files.isEmpty { return await HoursAsk.shared.ask(request) }
    if consent.textFeatures.contains(request.feature) { return recordSend(request) }
    guard await HoursAsk.shared.ask(request) else { return false }
    consent.textFeatures.append(request.feature)
    return saveConsent()
  }

  /// The send sheet already logged this exact text for this feature.
  func alreadyLogged(_ request: SendRequest) -> Bool {
    payloads.contains { $0.feature == request.feature && $0.payloadSha256 == Self.sha(request.text) }
  }
}

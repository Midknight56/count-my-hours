import Foundation
import FoundationModels
import HybridKit
import HybridKitTesting
import Testing
@testable import CountMyHours

@Generable
private struct WaitAnswer {
  var text: String
}

@MainActor
struct CredentialWaitTests {
  @Test func waitsForSignInWithoutAUID() async throws {
    try await checkWait(uid: nil, words: "Still waiting for sign in.", retry: .answer(#"{"text":"Ready"}"#, source: .inCloud))
  }

  @Test func waitsForTheCloudWithAUID() async throws {
    try await checkWait(uid: "test-uid", words: "Waiting for the cloud.", retry: .fail(.appCheck))
  }

  @Test func scheduleReadWaitsForCredentialsWithoutAUID() async throws {
    try await checkReadWait(feature: .schedule, uid: nil, words: "Still waiting for sign in.")
  }

  @Test func stubReadWaitsForCredentialsWithAUID() async throws {
    try await checkReadWait(feature: .stub, uid: "test-uid", words: "Waiting for the cloud.")
  }

  private func checkReadWait(feature: HoursFeature, uid: String?, words: String) async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let (refresh, releaseRefresh) = AsyncStream<Void>.makeStream()
    let backend = FakeBackend([.fail(.appCheck), .fail(.appCheck)]) {
      for await _ in refresh {}
    }
    let app = fixture.makeApp(backend: backend)
    let linker = WorkspaceLinker()
    linker.currentUID = uid
    app.linker = linker
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: app.cloudCountries.first)
    app.setCloudHelp(true)
    try #require(app.flags.isCloudOn)
    var spec = app.hoursSpec(feature)
    spec.mode = .onlyInCloud
    spec.allowedModes = [.onlyInCloud]
    spec.cloudModels = ["test-model"]
    let clock = FakeClock()

    #expect(app.hoursCredentialWaitKey(for: feature) == nil)
    let send = Task {
      let outcome = await app.runHoursRead(spec, prompt: "Read this document.", generating: WaitAnswer.self,
                                           credentialClock: clock)
      return (answer: outcome.answer?.value.text, failure: outcome.failure)
    }
    let deadline = ContinuousClock.now + .seconds(1)
    while app.hoursCredentialWaitKey(for: feature) == nil && ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(5))
    }
    let wordsWhileWaiting = app.hoursCredentialWaitKey(for: feature).map { S.t($0) }
    releaseRefresh.finish()
    _ = await send.value

    #expect(wordsWhileWaiting == words)
    #expect(app.hoursCredentialWaitKey(for: feature) == nil)
    #expect(clock.sleeps == [.seconds(8)])
    #expect(backend.refreshCount == 1)
    #expect(backend.requests.count == 2)
  }

  private func checkWait(uid: String?, words: String, retry: FakeBackend.Step) async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let (refresh, releaseRefresh) = AsyncStream<Void>.makeStream()
    let backend = FakeBackend([.fail(.appCheck), retry]) {
      for await _ in refresh {}
    }
    let app = fixture.makeApp(backend: backend)
    let linker = WorkspaceLinker()
    linker.currentUID = uid
    app.linker = linker
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: app.cloudCountries.first)
    app.setCloudHelp(true)
    try #require(app.flags.isCloudOn)
    var spec = app.hoursSpec(.shift)
    spec.mode = .onlyInCloud
    spec.allowedModes = [.onlyInCloud]
    spec.cloudModels = ["test-model"]
    let clock = FakeClock()

    #expect(app.hoursCredentialWaitKey(for: .shift) == nil)
    let send = Task {
      let result = await app.hoursAnswer(spec, prompt: "Read this shift.", approved: true, generating: WaitAnswer.self,
                                         credentialClock: clock)
      return (answer: result.answer?.value.text, failure: result.failure)
    }
    let deadline = ContinuousClock.now + .seconds(1)
    while app.hoursCredentialWaitKey(for: .shift) == nil && ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(5))
    }
    let wordsWhileWaiting = app.hoursCredentialWaitKey(for: .shift).map { S.t($0) }
    releaseRefresh.finish()
    let result = await send.value

    #expect(wordsWhileWaiting == words)
    #expect(app.hoursCredentialWaitKey(for: .shift) == nil)
    #expect(clock.sleeps == [.seconds(8)])
    #expect(backend.refreshCount == 1)
    #expect(backend.requests.count == 2)
    if uid == nil {
      #expect(result.answer == "Ready")
    } else {
      #expect(result.failure == .appCheck)
    }
  }
}

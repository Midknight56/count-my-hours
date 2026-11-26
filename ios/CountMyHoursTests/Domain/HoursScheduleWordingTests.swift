import Testing
@testable import CountMyHours

@MainActor
struct HoursScheduleWordingTests {
  @Test func aPhoneWithoutPictureReadingUsesTypedScheduleWords() {
    let titleKey = HoursScheduleScreen.titleKey(canReadSchedulePhoto: false, hasDemoPicture: false)
    let buttonKey = HoursWeekScreen.scheduleKey(canReadSchedulePhoto: false)
    let title = HoursWords.text(titleKey)
    let button = HoursWords.text(buttonKey)

    #expect(title == "Schedule")
    #expect(button == "Type a schedule")
    #expect(!title.localizedCaseInsensitiveContains("photo"))
    #expect(!button.localizedCaseInsensitiveContains("photo"))
  }

  @Test func pictureReadingKeepsTheExistingSchedulePhotoWords() {
    let titleKey = HoursScheduleScreen.titleKey(canReadSchedulePhoto: true, hasDemoPicture: false)
    let buttonKey = HoursWeekScreen.scheduleKey(canReadSchedulePhoto: true)

    #expect(titleKey == "s06.title")
    #expect(buttonKey == "s03.schedule")
    #expect(HoursWords.text(titleKey) == "Schedule photo")
    #expect(HoursWords.text(buttonKey) == "Read a schedule")
  }
}

import Testing
import Foundation
@testable import LifeEditor

@Test func fontBrowsingPreferencesDeduplicateBoundAndRememberRecentFamilies()throws {
    #expect(FontPreferences.names("[\"Georgia\",\"Georgia\",\"Menlo\",\"\"]")==["Georgia","Menlo"])
    #expect(FontPreferences.names("malformed").isEmpty)
    #expect(FontPreferences.names(String(repeating:"a",count:70000)).isEmpty)
    let key="life-font-browsing-"+UUID().uuidString,defaults=try #require(UserDefaults(suiteName:key))
    defer{defaults.removePersistentDomain(forName:key)}
    for index in 0..<30{FontPreferences.remember("Family \(index)",in:defaults)}
    FontPreferences.remember("Family 20",in:defaults)
    let recent=FontPreferences.names(defaults.string(forKey:FontPreferences.recentsKey) ?? "")
    #expect(recent.count==20);#expect(recent.first=="Family 20");#expect(Set(recent).count==20)
    #expect(defaults.object(forKey:FontPreferences.favoritesKey)==nil)
}

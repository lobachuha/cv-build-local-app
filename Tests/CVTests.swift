import Foundation
import PDFKit
import SwiftUI

@main struct CVTests {
    @MainActor static func main() throws {
        let store = Store(restoreFolder: false)
        let legacy = Data(#"{"name":"Old","sections":[{"type":"summary","title":"Professional Summary","text":"Test"}]}"#.utf8)
        let old = try store.decode(legacy)
        precondition(old.language == "en" && old.linkedin.isEmpty && old.github.isEmpty && old.telegram.isEmpty)
        var editable = old
        editable.sections.append(CVSection(type: "skills", title: "Custom title"))
        let binding = Binding(get: { editable }, set: { editable = $0 })
        let editor = EditorView(document: binding)
        editor.changeLanguage("ru")
        precondition(editable.sections[0].title == "О себе" && editable.sections[1].title == "Custom title")
        editor.changeLanguage("en")
        precondition(editable.sections[0].title == "Professional Summary" && editable.sections[0].text == "Test")
        let roundTrip = try store.decode(JSONEncoder().encode(old))
        precondition(roundTrip == old)
        let sample = try store.decode(Data(contentsOf: URL(fileURLWithPath: "Examples/example-cv.json")))
        precondition(sample.linkedin.contains("linkedin.com") && sample.sections.count == 4)
        let russianSample = try store.decode(Data(contentsOf: URL(fileURLWithPath: "Examples/example-cv-ru.json")))
        precondition(russianSample.language == "ru" && russianSample.sections[0].title == "О себе")
        precondition(socialURL("@example", kind: "telegram")?.absoluteString == "https://t.me/example")
        precondition(socialURL("example", kind: "github")?.absoluteString == "https://github.com/example")
        precondition(socialURL("javascript://bad", kind: "github") == nil)
        var ru = CVDocument(); ru.language = "ru"; ru.name = "Никита Пример"; ru.linkedin = "https://www.linkedin.com/in/example"; ru.github = "example"; ru.telegram = "@example"
        ru.sections = [.make("summary", language: "ru"), .make("skills", language: "ru"), .make("experience", language: "ru"), .make("education", language: "ru")]
        ru.sections[0].text = "Русский текст резюме."
        ru.sections[2].items[0].title = "Компания"
        ru.sections[2].items[0].projects = [CVProject(title: "Проект", role: "Разработчик", technologies: "Swift")]
        let data = try exportPDF(ru)
        guard let pdf = PDFDocument(data: data), let page = pdf.page(at: 0), let text = page.string else { fatalError("Cannot read generated PDF") }
        for expected in ["НИКИТА", "О СЕБЕ", "ТЕХНОЛОГИЧЕСКИЙ СТЕК", "ОПЫТ РАБОТЫ И ПРОЕКТЫ", "ОБРАЗОВАНИЕ", "Роль:", "Технологии:"] {
            precondition(text.localizedCaseInsensitiveContains(expected), "Missing text: \(expected)")
        }
        let urls = Set(page.annotations.compactMap { $0.url?.absoluteString })
        let expected = Set(["https://www.linkedin.com/in/example", "https://github.com/example", "https://t.me/example"])
        precondition(urls == expected, "Wrong PDF URLs: \(urls)")
        try data.write(to: URL(fileURLWithPath: "/private/tmp/cv-studio-russian-test.pdf"))
        print("OK: legacy import, language, Cyrillic PDF, and three clickable links")
    }
}

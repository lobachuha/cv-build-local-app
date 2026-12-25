import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers
import CoreText
import PDFKit

struct CVProject: Codable, Identifiable, Equatable {
    var id = UUID(); var title = ""; var description = ""; var role = ""; var technologies = ""; var bullets = ""
}
struct CVItem: Codable, Identifiable, Equatable {
    var id = UUID(); var title = ""; var subtitle = ""; var date = ""; var description = ""; var role = ""; var technologies = ""; var bullets = ""; var projects: [CVProject] = []
}
struct CVSection: Codable, Identifiable, Equatable {
    var id = UUID(); var type: String; var title: String; var text = ""; var items: [CVItem] = []
    static func defaultTitle(_ type: String, language: String) -> String {
        switch (type, language) {
        case ("summary", "ru"): return "О себе"
        case ("skills", "ru"): return "Технологический стек"
        case ("experience", "ru"): return "Опыт работы и проекты"
        case ("education", "ru"): return "Образование"
        case ("summary", _): return "Professional Summary"
        case ("skills", _): return "Technical Skills"
        case ("experience", _): return "Work Experience and Projects"
        default: return "Education"
        }
    }
    static func make(_ type: String, language: String = "en") -> CVSection {
        let title = defaultTitle(type, language: language)
        switch type {
        case "summary": return CVSection(type: type, title: title)
        case "skills": return CVSection(type: type, title: title, items: [CVItem()])
        case "experience": return CVSection(type: type, title: title, items: [CVItem()])
        default: return CVSection(type: "education", title: title, items: [CVItem()])
        }
    }
}
struct CVDocument: Codable, Equatable {
    var version = 1; var language = "en"; var name = ""; var headline = ""; var email = ""; var phone = ""; var linkedin = ""; var github = ""; var telegram = ""; var sections: [CVSection] = [.make("summary"), .make("skills"), .make("experience"), .make("education")]
}

@MainActor final class Store: ObservableObject {
    @Published var document = CVDocument() { didSet { if !loading { scheduleSave() } } }
    @Published var folder: URL?; @Published var files: [URL] = []; @Published var selected: URL?; @Published var error: String?; @Published var status = ""; @Published var importText = ""; @Published var showImport = false; @Published var exampleCopied = false; @Published var showRename = false; @Published var renameText = ""; @Published var showDeleteConfirmation = false; var renameTarget: URL?; var deleteTarget: URL?
    var loading = false; var pending: DispatchWorkItem?; let encoder = JSONEncoder(); let decoder = JSONDecoder()
    init(restoreFolder: Bool = true) { encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]; if restoreFolder, let path = UserDefaults.standard.string(forKey: "cv.folder") { let url = URL(fileURLWithPath: path, isDirectory: true); if FileManager.default.fileExists(atPath: path) { folder = url; reload(); if let first = files.first { open(first) } else { newDocument() } } } }
    func chooseFolder() { let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.prompt = "Choose Folder"; if p.runModal() == .OK, let url = p.url { saveNow(); folder = url; UserDefaults.standard.set(url.path, forKey: "cv.folder"); reload(); if let first = files.first { open(first) } else { newDocument() } } }
    func reload() { guard let folder else { return }; do { files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension.lowercased() == "json" }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending } } catch { self.error = "Cannot read folder: \(error.localizedDescription)" } }
    func uniqueURL(_ base: String) -> URL? { guard let folder else { return nil }; let sanitized = base.components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_")).inverted).joined().trimmingCharacters(in: .whitespacesAndNewlines); let name = sanitized.isEmpty ? "Untitled CV" : sanitized; var candidate = folder.appendingPathComponent(name).appendingPathExtension("json"); var n = 2; while FileManager.default.fileExists(atPath: candidate.path) { candidate = folder.appendingPathComponent("\(name) \(n)").appendingPathExtension("json"); n += 1 }; return candidate }
    func newDocument() { saveNow(); loading = true; document = CVDocument(); selected = uniqueURL("Untitled CV"); loading = false; saveNow() }
    func open(_ url: URL) { if selected == url { return }; saveNow(); do { let doc = try decode(Data(contentsOf: url)); loading = true; document = doc; selected = url; loading = false; status = "Saved" } catch { self.error = "Could not open \(url.lastPathComponent): \(error.localizedDescription)" } }
    func decode(_ data: Data) throws -> CVDocument {
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any], let rawSections = root["sections"] as? [[String: Any]] else { throw NSError(domain: "CVStudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Expected a JSON object with a sections array."]) }
        func fill(_ object: [String: Any], fields: [String]) -> [String: Any] { var result = object; for field in fields where result[field] == nil { result[field] = "" }; if result["id"] == nil { result["id"] = UUID().uuidString }; return result }
        for field in ["name", "headline", "email", "phone", "linkedin", "github", "telegram"] where root[field] == nil { root[field] = "" }; if root["version"] == nil { root["version"] = 1 }; if root["language"] == nil { root["language"] = "en" }
        root["sections"] = rawSections.map { raw in
            var section = fill(raw, fields: ["type", "title", "text"])
            if let items = section["items"] as? [[String: Any]] { section["items"] = items.map { rawItem in
                var item = fill(rawItem, fields: ["title", "subtitle", "date", "description", "role", "technologies", "bullets"])
                if let projects = item["projects"] as? [[String: Any]] { item["projects"] = projects.map { fill($0, fields: ["title", "description", "role", "technologies", "bullets"]) } } else if item["projects"] == nil { item["projects"] = [] }
                return item
            } } else if section["items"] == nil { section["items"] = [] }
            return section
        }
        let doc = try decoder.decode(CVDocument.self, from: JSONSerialization.data(withJSONObject: root)); guard doc.version == 1, ["en", "ru"].contains(doc.language), doc.sections.allSatisfy({ ["summary", "skills", "experience", "education"].contains($0.type) }) else { throw NSError(domain: "CVBuilder", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unsupported version or section type."]) }; return doc
    }
    func importData(_ data: Data) { do { let doc = try decode(data); saveNow(); loading = true; document = doc; selected = uniqueURL(doc.name.isEmpty ? "Imported CV" : doc.name); loading = false; saveNow(); showImport = false } catch { self.error = "Invalid CV JSON: \(error.localizedDescription)" } }
    func copyJSONExample() {
        let resource = document.language == "ru" ? "example-cv-ru" : "example-cv"
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"), let text = try? String(contentsOf: url, encoding: .utf8) else { error = "The JSON example could not be loaded."; return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else { error = "Could not copy the JSON example."; return }
        exampleCopied = true
        status = "JSON example copied"
    }
    func importFile() { let p = NSOpenPanel(); p.allowedContentTypes = [.json]; if p.runModal() == .OK, let u = p.url { do { importData(try Data(contentsOf: u)) } catch { self.error = error.localizedDescription } } }
    func beginRename(_ url: URL) {
        renameTarget = url
        renameText = url.deletingPathExtension().lastPathComponent
        showRename = true
    }
    func renameCurrent() {
        guard let url = renameTarget, let folder else { return }
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.contains("/"), name != ".", name != ".." else { error = "Choose a valid name without slashes."; return }
        let target = folder.appendingPathComponent(name).appendingPathExtension("json")
        if target == url { return }
        guard !FileManager.default.fileExists(atPath: target.path) else { error = "A CV with this name already exists."; return }
        let isSelected = selected == url
        if isSelected { saveNow(); if status == "Not saved" { return } }
        do {
            try FileManager.default.moveItem(at: url, to: target)
            if isSelected { selected = target }
            reload()
        } catch { self.error = "Could not rename CV: \(error.localizedDescription)" }
    }
    func moveToTrash(_ url: URL) {
        let isSelected = selected == url
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            if isSelected { pending?.cancel(); pending = nil; selected = nil }
            reload()
            if isSelected {
                if let next = files.first { open(next) }
                else { newDocument() }
            }
        } catch { self.error = "Could not move CV to Trash: \(error.localizedDescription)" }
    }
    func scheduleSave() { pending?.cancel(); status = "Saving…"; let work = DispatchWorkItem { [weak self] in self?.saveNow() }; pending = work; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work) }
    func saveNow() { pending?.cancel(); pending = nil; guard !loading, let url = selected else { return }; do { try encoder.encode(document).write(to: url, options: .atomic); status = "Saved"; reload() } catch { status = "Not saved"; self.error = "Could not save your CV: \(error.localizedDescription)" } }
}

func esc(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "\n", with: "<br>") }
func render(_ d: CVDocument) -> String {
    var body = "<header><div class='name'>\(esc(d.name))</div><div class='headline'>\(esc(d.headline))</div><div class='contact'>"
    if !d.email.isEmpty { body += "<a href='mailto:\(esc(d.email))'>\(esc(d.email))</a>" }; if !d.email.isEmpty && !d.phone.isEmpty { body += " <span class='sep'>|</span> " }; body += esc(d.phone) + "</div></header>"
    for s in d.sections {
        body += "<section><h2>\(esc(s.title))</h2>"
        switch s.type {
        case "summary": body += "<p>\(esc(s.text))</p>"
        case "skills": for i in s.items { body += "<p class='skill'><b>\(esc(i.title))\(i.title.isEmpty ? "" : ":")</b> \(esc(i.description))</p>" }
        case "experience":
            for i in s.items { body += "<div class='entry'><div class='entryhead'><b>\(esc(i.title))</b><span>\(esc(i.date))</span></div>"; if !i.subtitle.isEmpty { body += "<div><i>\(esc(i.subtitle))</i></div>" }; for p in i.projects { body += "<div class='project'><b>\(esc(p.title))</b></div>"; if !p.description.isEmpty { body += "<div><i>\(esc(p.description))</i></div>" }; if !p.role.isEmpty { body += "<div><b>Role:</b> \(esc(p.role))</div>" }; if !p.technologies.isEmpty { body += "<div><b>Technologies:</b> \(esc(p.technologies))</div>" }; let bullets = p.bullets.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }; if !bullets.isEmpty { body += "<ul>" + bullets.map { "<li>\(esc($0))</li>" }.joined() + "</ul>" } }; body += "</div>" }
        case "education": for i in s.items { body += "<div class='entry'><div class='entryhead'><b>\(esc(i.title))</b><span>\(esc(i.date))</span></div><div>\(esc(i.description))</div></div>" }
        default: break
        }; body += "</section>"
    }
    return """
    <!doctype html><html><head><meta charset="utf-8"><style>
    @page { size: A4; margin: 15mm 16mm 17mm; }
    * { box-sizing: border-box; } body { margin: 0; color: #080808; font-family: 'Times New Roman', Times, serif; font-size: 11pt; line-height: 1.17; } header { text-align:center; margin-bottom: 15px; } .name { font-size: 25pt; line-height:1.12; } .headline { font-size: 13pt; } .contact { margin-top: 5px; } a { color: blue; text-decoration: none; } .sep { padding: 0 12px; color: black; } section { margin-top: 12px; } h2 { font-size: 15pt; font-weight: normal; font-variant: small-caps; border-bottom: 0.6pt solid black; margin: 0 0 4px; line-height: 1.15; break-after: avoid; } p { margin: 0; text-align: justify; } .skill { margin: 0 0 3px; } .entry { margin-bottom: 9px; } .entryhead { display: flex; justify-content: space-between; gap: 12px; break-after: avoid; } .entryhead span { white-space: nowrap; } .project { margin-top: 9px; font-size: 12pt; } ul { margin: 5px 0 0; padding-left: 18px; } li { margin-bottom: 2px; text-align: justify; } @media screen { body { width: 210mm; min-height: 297mm; margin: 20px auto; padding: 15mm 16mm 17mm; background: white; box-shadow: 0 2px 14px #0002; } html { background: #e7e8ec; } }
    </style></head><body>\(body)</body></html>
    """
}

struct WebPreview: NSViewRepresentable {
    let html: String; let holder: WebHolder
    func makeNSView(context: Context) -> WKWebView { let w = WKWebView(); w.setValue(false, forKey: "drawsBackground"); holder.web = w; w.loadHTMLString(html, baseURL: nil); context.coordinator.last = html; return w }
    func updateNSView(_ web: WKWebView, context: Context) { holder.web = web; if context.coordinator.last != html { context.coordinator.last = html; web.loadHTMLString(html, baseURL: nil) } }
    func makeCoordinator() -> Coordinator { Coordinator() }; class Coordinator { var last = "" }
}
final class WebHolder { weak var web: WKWebView? }

func socialURL(_ raw: String, kind: String) -> URL? {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { return nil }
    let candidate: String
    if value.contains("://") { candidate = value }
    else if value.lowercased().hasPrefix("www.") || value.lowercased().hasPrefix("linkedin.com/") || value.lowercased().hasPrefix("github.com/") || value.lowercased().hasPrefix("t.me/") { candidate = "https://" + value }
    else {
        let username = value.hasPrefix("@") ? String(value.dropFirst()) : value
        guard !username.isEmpty, !username.contains(where: { $0.isWhitespace }) else { return nil }
        switch kind {
        case "linkedin": candidate = "https://www.linkedin.com/in/" + username
        case "github": candidate = "https://github.com/" + username
        default: candidate = "https://t.me/" + username
        }
    }
    guard let url = URL(string: candidate), let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme), url.host != nil else { return nil }
    return url
}

func exportPDF(_ doc: CVDocument) throws -> Data {
    let output = NSMutableData()
    var page = CGRect(x: 0, y: 0, width: 595.276, height: 841.89)
    guard let consumer = CGDataConsumer(data: output as CFMutableData), let context = CGContext(consumer: consumer, mediaBox: &page, nil) else { throw NSError(domain: "CVStudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not create PDF."]) }
    let text = NSMutableAttributedString(string: ""); var headingLocations = Set<Int>(); var links: [(NSRange, URL)] = []
    func append(_ value: String, size: CGFloat = 11, bold: Bool = false, italic: Bool = false, center: Bool = false, spacing: CGFloat = 0, color: NSColor = .black) {
        let style = NSMutableParagraphStyle(); style.alignment = center ? .center : .left; style.paragraphSpacing = spacing; style.lineSpacing = 1; style.tabStops = [NSTextTab(textAlignment: .right, location: page.width - 96, options: [:])]
        let fontName = bold ? "TimesNewRomanPS-BoldMT" : (italic ? "TimesNewRomanPS-ItalicMT" : "TimesNewRomanPSMT")
        let font = NSFont(name: fontName, size: size) ?? NSFont.systemFont(ofSize: size)
        text.append(NSAttributedString(string: value, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style]))
    }
    if !doc.name.isEmpty { append(doc.name + "\n", size: 25, center: true) }; if !doc.headline.isEmpty { append(doc.headline + "\n", size: 13, center: true) }
    let contacts = [doc.email, doc.phone].filter { !$0.isEmpty }.joined(separator: "    |    ")
    if !contacts.isEmpty { append(contacts + "\n", center: true, spacing: 3) }
    let socials = [("LinkedIn", doc.linkedin, "linkedin"), ("GitHub", doc.github, "github"), ("Telegram", doc.telegram, "telegram")].filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    for (index, social) in socials.enumerated() {
        if index > 0 { append("    |    ", center: true) }
        let start = text.length
        append(social.0, center: true, color: .systemBlue)
        if let url = socialURL(social.1, kind: social.2) { links.append((NSRange(location: start, length: text.length - start), url)) }
    }
    if !socials.isEmpty { append("\n", center: true, spacing: 6) }
    for section in doc.sections {
        headingLocations.insert(text.length); append(section.title.uppercased() + "\n", size: 14, spacing: 3)
        switch section.type {
        case "summary": append(section.text + "\n", spacing: 9)
        case "skills":
            for item in section.items { if !item.title.isEmpty { append(item.title + ": ", bold: true) }; append(item.description + "\n", spacing: 3) }
        case "experience":
            for item in section.items {
                append(item.title, bold: true); if !item.date.isEmpty { append("\t" + item.date) }; append("\n")
                if !item.subtitle.isEmpty { append(item.subtitle + "\n", italic: true) }
                for project in item.projects {
                    append(project.title + "\n", size: 12, bold: true)
                    if !project.description.isEmpty { append(project.description + "\n", italic: true) }
                    if !project.role.isEmpty { append(doc.language == "ru" ? "Роль: " : "Role: ", bold: true); append(project.role + "\n") }
                    if !project.technologies.isEmpty { append(doc.language == "ru" ? "Технологии: " : "Technologies: ", bold: true); append(project.technologies + "\n") }
                    for bullet in project.bullets.split(separator: "\n") { append("•  " + bullet + "\n", spacing: 2) }
                    append("\n", size: 4)
                }
            }
        case "education": for item in section.items { append(item.title, bold: true); if !item.date.isEmpty { append("\t" + item.date) }; append("\n" + item.description + "\n", spacing: 4) }
        default: break
        }
        append("\n", size: 4)
    }
    let framesetter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
    var position = 0
    while position < text.length {
        context.beginPDFPage(nil)
        let path = CGPath(rect: CGRect(x: 48, y: 48, width: page.width - 96, height: page.height - 96), transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: position, length: 0), path, nil)
        CTFrameDraw(frame, context)
        let lines = CTFrameGetLines(frame) as! [CTLine]
        var origins = Array(repeating: CGPoint.zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
        for (index, line) in lines.enumerated() where headingLocations.contains(CTLineGetStringRange(line).location) {
            let y = 48 + origins[index].y - 3
            context.setStrokeColor(NSColor.black.cgColor); context.setLineWidth(0.5); context.move(to: CGPoint(x: 48, y: y)); context.addLine(to: CGPoint(x: page.width - 48, y: y)); context.strokePath()
        }
        for (index, line) in lines.enumerated() {
            let lineRange = CTLineGetStringRange(line)
            let lineNSRange = NSRange(location: lineRange.location, length: lineRange.length)
            for (linkRange, url) in links {
                let overlap = NSIntersectionRange(linkRange, lineNSRange)
                guard overlap.length > 0 else { continue }
                let x1 = CTLineGetOffsetForStringIndex(line, overlap.location, nil)
                let x2 = CTLineGetOffsetForStringIndex(line, NSMaxRange(overlap), nil)
                var ascent: CGFloat = 0; var descent: CGFloat = 0
                CTLineGetTypographicBounds(line, &ascent, &descent, nil)
                let rect = CGRect(x: 48 + origins[index].x + min(x1, x2), y: 48 + origins[index].y - descent, width: abs(x2 - x1), height: ascent + descent)
                if rect.width > 0 { context.setURL(url as CFURL, for: rect) }
            }
        }
        let count = CTFrameGetVisibleStringRange(frame).length
        context.endPDFPage()
        guard count > 0 else { throw NSError(domain: "CVStudio", code: 2, userInfo: [NSLocalizedDescriptionKey: "A section could not fit on a page."]) }
        position += count
    }
    context.closePDF(); return output as Data
}


struct PDFPreview: NSViewRepresentable {
    let document: CVDocument
    func makeNSView(context: Context) -> PDFView { let view = PDFView(); view.autoScales = true; view.displayMode = .singlePageContinuous; view.backgroundColor = NSColor.windowBackgroundColor; return view }
    func updateNSView(_ view: PDFView, context: Context) { if let data = try? exportPDF(document), let pdf = PDFDocument(data: data) { let page = view.currentPage.flatMap { view.document?.index(for: $0) } ?? 0; view.document = pdf; if page < pdf.pageCount, let p = pdf.page(at: page) { view.go(to: p) } } }
}
struct CVSidebar: View {
    @ObservedObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("CVs").font(.headline)
                Spacer()
                Button { store.newDocument() } label: { Image(systemName: "plus") }.help("New CV")
            }.padding()
            List(selection: Binding(get: { store.selected }, set: { if let url = $0 { store.open(url) } })) {
                ForEach(store.files, id: \.self) { url in
                    Text(url.deletingPathExtension().lastPathComponent)
                        .tag(url as URL?)
                        .contextMenu {
                            Button("Rename…") { store.beginRename(url) }
                            Button("Move to Trash…", role: .destructive) {
                                store.deleteTarget = url
                                store.showDeleteConfirmation = true
                            }
                        }
                }
            }.listStyle(.sidebar)
            Button("Change Folder…") { store.chooseFolder() }.padding()
        }.frame(minWidth: 165, idealWidth: 190, maxWidth: 250)
    }
}
struct ContentView: View {
    @StateObject var store = Store(); let holder = WebHolder()
    var body: some View {
        Group { if store.folder == nil { VStack(spacing: 16) { Image(systemName: "doc.text.image").font(.system(size: 48)).foregroundStyle(.secondary); Text("Welcome to CV Studio").font(.largeTitle.bold()); Text("Choose a folder for your CVs to get started.").foregroundStyle(.secondary); Button("Choose Folder…") { store.chooseFolder() }.keyboardShortcut(.defaultAction).controlSize(.large) }.frame(maxWidth: .infinity, maxHeight: .infinity) }
        else { HSplitView {
            CVSidebar(store: store)
            VStack(spacing: 0) {
                HStack { VStack(alignment: .leading) { Text("CV Editor").font(.title2.bold()); Text(store.status).font(.caption).foregroundStyle(.secondary) }; Spacer(); Button("Rename…") { if let url = store.selected { store.beginRename(url) } }; Menu("Import JSON") { Button("From File…") { store.importFile() }; Button("Paste JSON…") { store.importText = ""; store.exampleCopied = false; store.showImport = true }; Divider(); Button("Copy JSON Example") { store.copyJSONExample() } }; Button("Export PDF…") { store.saveNow(); let panel = NSSavePanel(); panel.allowedContentTypes = [.pdf]; panel.nameFieldStringValue = "CV.pdf"; if panel.runModal() == .OK, let url = panel.url { do { try exportPDF(store.document).write(to: url, options: .atomic) } catch { store.error = "Could not export PDF: \(error.localizedDescription)" } } }.buttonStyle(.borderedProminent) }.padding()
                Divider()
                HSplitView {
                    ScrollView { EditorView(document: $store.document) }.frame(minWidth: 350, idealWidth: 460)
                    PDFPreview(document: store.document).frame(minWidth: 360, idealWidth: 600)
                }
            }.frame(minWidth: 750)
        } } }.frame(minWidth: 950, minHeight: 650)
        .sheet(isPresented: $store.showImport) { VStack(alignment: .leading, spacing: 12) { Text("Paste CV JSON").font(.title2.bold()); Text("Paste a CV in the application’s JSON format.").foregroundStyle(.secondary); TextEditor(text: $store.importText).font(.system(.body, design: .monospaced)).border(Color.gray.opacity(0.3)); HStack { Button(store.exampleCopied ? "Copied!" : "Copy JSON Example") { store.copyJSONExample() }; Spacer(); Button("Cancel") { store.showImport = false }; Button("Import") { store.importData(Data(store.importText.utf8)) }.buttonStyle(.borderedProminent) } }.padding(20).frame(width: 650, height: 480).alert("Import error", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") } }
        .alert("Rename CV", isPresented: $store.showRename) { TextField("Name", text: $store.renameText); Button("Cancel", role: .cancel) { }; Button("Rename") { store.renameCurrent() } }
        .alert("Move CV to Trash?", isPresented: $store.showDeleteConfirmation) {
            Button("Cancel", role: .cancel) { store.deleteTarget = nil }
            Button("Move to Trash", role: .destructive) { if let url = store.deleteTarget { store.moveToTrash(url) }; store.deleteTarget = nil }
        } message: { Text("Move \(store.deleteTarget?.deletingPathExtension().lastPathComponent ?? "this CV") to the Trash? Exported PDFs will remain unchanged.") }
        .alert("CV Studio", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in store.saveNow() }
    }
}
struct EditorView: View {
    @Binding var document: CVDocument
    var body: some View { VStack(alignment: .leading, spacing: 16) {
        GroupBox("CV language") { Picker("Language", selection: Binding(get: { document.language }, set: { changeLanguage($0) })) { Text("English").tag("en"); Text("Русский").tag("ru") }.pickerStyle(.segmented).labelsHidden().padding(5) }
        GroupBox(document.language == "ru" ? "Личные данные" : "Personal details") { VStack { TextField(document.language == "ru" ? "Имя и фамилия" : "Full name", text: $document.name); TextField(document.language == "ru" ? "Должность" : "Professional title", text: $document.headline); TextField("Email", text: $document.email); TextField(document.language == "ru" ? "Телефон" : "Phone", text: $document.phone); TextField("LinkedIn URL", text: $document.linkedin); TextField("GitHub URL", text: $document.github); TextField("Telegram URL / @username", text: $document.telegram) }.textFieldStyle(.roundedBorder).padding(5) }
        ForEach($document.sections) { $section in
            GroupBox { VStack(alignment: .leading, spacing: 10) {
                HStack { TextField("Section title", text: $section.title).font(.headline); Spacer(); Button { move(section.id, -1) } label: { Image(systemName: "arrow.up") }.help("Move up"); Button { move(section.id, 1) } label: { Image(systemName: "arrow.down") }.help("Move down"); Button(role: .destructive) { document.sections.removeAll { $0.id == section.id } } label: { Image(systemName: "trash") }.help("Remove section") }.buttonStyle(.borderless)
                if section.type == "summary" { multiline(document.language == "ru" ? "О себе" : "Summary", text: $section.text, height: 90) }
                else { ForEach($section.items) { $item in ItemEditor(item: $item, type: section.type, language: document.language, remove: { section.items.removeAll { $0.id == item.id } }) }; Button("\(document.language == "ru" ? "Добавить" : "Add") \(itemLabel(section.type))", systemImage: "plus") { section.items.append(CVItem()) } }
            }.padding(5) }
        }
        Menu { Button(CVSection.defaultTitle("summary", language: document.language)) { document.sections.append(.make("summary", language: document.language)) }; Button(CVSection.defaultTitle("skills", language: document.language)) { document.sections.append(.make("skills", language: document.language)) }; Button(CVSection.defaultTitle("experience", language: document.language)) { document.sections.append(.make("experience", language: document.language)) }; Button(CVSection.defaultTitle("education", language: document.language)) { document.sections.append(.make("education", language: document.language)) } } label: { Label(document.language == "ru" ? "Добавить раздел" : "Add Section", systemImage: "plus.circle") }
    }.padding(18) }
    func changeLanguage(_ language: String) {
        var updated = document
        let old = updated.language
        guard old != language else { return }
        for index in updated.sections.indices {
            let type = updated.sections[index].type
            if updated.sections[index].title == CVSection.defaultTitle(type, language: old) {
                updated.sections[index].title = CVSection.defaultTitle(type, language: language)
            }
        }
        updated.language = language
        document = updated
    }
    func itemLabel(_ t: String) -> String { if document.language == "ru" { return t == "skills" ? "группу навыков" : (t == "experience" ? "место работы" : "образование") }; return t == "skills" ? "Skill Group" : (t == "experience" ? "Experience" : "Education") }
    func move(_ id: UUID, _ delta: Int) { guard let i = document.sections.firstIndex(where: { $0.id == id }), document.sections.indices.contains(i + delta) else { return }; document.sections.swapAt(i, i + delta) }
}
func multiline(_ label: String, text: Binding<String>, height: CGFloat = 65) -> some View { VStack(alignment: .leading, spacing: 3) { Text(label).font(.caption).foregroundStyle(.secondary); TextEditor(text: text).font(.body).frame(minHeight: height).padding(4).overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.gray.opacity(0.35))) } }
struct ItemEditor: View {
    @Binding var item: CVItem; let type: String; let language: String; let remove: () -> Void
    var body: some View { VStack(alignment: .leading, spacing: 8) { HStack { Text(language == "ru" ? (type == "skills" ? "Группа навыков" : type == "education" ? "Образование" : "Опыт работы") : (type == "skills" ? "Skill group" : type == "education" ? "Education" : "Experience")).font(.subheadline.bold()); Spacer(); Button(role: .destructive, action: remove) { Image(systemName: "minus.circle") }.buttonStyle(.borderless) }
        if type == "skills" { TextField(language == "ru" ? "Категория" : "Category", text: $item.title); multiline(language == "ru" ? "Навыки" : "Skills", text: $item.description, height: 50) }
        if type == "education" { TextField(language == "ru" ? "Учебное заведение" : "Institution", text: $item.title); TextField(language == "ru" ? "Даты" : "Dates", text: $item.date); multiline(language == "ru" ? "Специальность и детали" : "Degree and details", text: $item.description, height: 50) }
        if type == "experience" { TextField(language == "ru" ? "Компания" : "Company", text: $item.title); TextField(language == "ru" ? "Должность" : "Position", text: $item.subtitle); TextField(language == "ru" ? "Даты" : "Dates", text: $item.date)
            ForEach($item.projects) { $project in ProjectEditor(project: $project, language: language, remove: { item.projects.removeAll { $0.id == project.id } }) }
            Button(language == "ru" ? "Добавить проект" : "Add Project", systemImage: "plus") { item.projects.append(CVProject()) }
        }
    }.textFieldStyle(.roundedBorder).padding(10).background(Color(nsColor: .controlBackgroundColor)).clipShape(RoundedRectangle(cornerRadius: 7)) }
}
struct ProjectEditor: View { @Binding var project: CVProject; let language: String; let remove: () -> Void
    var body: some View { VStack(alignment: .leading, spacing: 8) { HStack { Text(language == "ru" ? "Проект" : "Project").font(.caption.bold()); Spacer(); Button(role: .destructive, action: remove) { Image(systemName: "minus.circle") }.buttonStyle(.borderless) }; TextField(language == "ru" ? "Название проекта" : "Project name", text: $project.title); multiline(language == "ru" ? "Описание" : "Description", text: $project.description, height: 45); TextField(language == "ru" ? "Роль" : "Role", text: $project.role); TextField(language == "ru" ? "Технологии" : "Technologies", text: $project.technologies); multiline(language == "ru" ? "Достижения (по одному на строку)" : "Achievements (one per line)", text: $project.bullets, height: 70) }.padding(8).overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.2))) }
}
#if !TESTING
@main struct CVBuilderApp: App { var body: some Scene { WindowGroup { ContentView().onAppear { if let icon = NSImage(named: "AppIcon.icns") { NSApplication.shared.applicationIconImage = icon } } }.defaultSize(width: 1400, height: 850) } }

#endif

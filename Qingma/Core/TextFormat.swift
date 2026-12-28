import Foundation

enum TextFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case plain, json, xml, html, python, c, cpp, csharp, rust, swift
    case javascript, typescript, markdown, css, yaml, shell, sql, java, go

    var id: String { rawValue }
    var displayName: String { metadata.name }
    var fileExtension: String { extensions[0] }
    var extensions: [String] { metadata.suffixes }

    private var metadata: (name: String, suffixes: [String]) {
        switch self {
        case .plain:      ("纯文本", ["txt", "text", "log", "csv", "tsv", "ini", "cfg", "conf", "env", "properties"])
        case .json:       ("JSON", ["json", "jsonl", "ndjson", "jsonc", "geojson", "ipynb"])
        case .xml:        ("XML", ["xml", "xsd", "xsl", "xslt", "svg", "plist", "rss", "atom", "xib", "storyboard"])
        case .html:       ("HTML", ["html", "htm", "xhtml"])
        case .python:     ("Python", ["py", "pyw", "pyi", "python"])
        case .c:          ("C", ["c", "h"])
        case .cpp:        ("C++", ["cpp", "cc", "cxx", "hpp", "hh", "hxx", "ipp", "inl"])
        case .csharp:     ("C#", ["cs", "csx"])
        case .rust:       ("Rust", ["rs"])
        case .swift:      ("Swift", ["swift", "swiftinterface"])
        case .javascript: ("JavaScript", ["js", "jsx", "mjs", "cjs"])
        case .typescript: ("TypeScript", ["ts", "tsx", "mts", "cts"])
        case .markdown:   ("Markdown", ["md", "markdown", "mdown", "mkd", "mdx"])
        case .css:        ("CSS", ["css", "scss", "less"])
        case .yaml:       ("YAML", ["yaml", "yml"])
        case .shell:      ("Shell", ["sh", "bash", "zsh", "ksh", "bashrc", "zshrc", "bash_profile", "profile"])
        case .sql:        ("SQL", ["sql", "ddl", "dml"])
        case .java:       ("Java", ["java"])
        case .go:         ("Go", ["go"])
        }
    }

    private static let formatsByExtension = Dictionary(uniqueKeysWithValues:
        allCases.flatMap { format in format.extensions.map { ($0, format) } }
    )

    static func detect(filename: String) -> TextFormat {
        let name = (filename as NSString).lastPathComponent.lowercased()
        guard let dot = name.lastIndex(of: ".") else { return .plain }
        return formatsByExtension[String(name[name.index(after: dot)...])] ?? .plain
    }
}

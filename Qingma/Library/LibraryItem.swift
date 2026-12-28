import Foundation

struct ExampleFile: Identifiable {
    let name: String
    let text: String
    var id: String { name }

    static let all = [
        ExampleFile(name: "快速开始.txt", text: """
        欢迎使用轻码

        打开与编辑
        轻点正文即可开始输入。打开文件时，轻码会根据文件名选择语法高亮。轻点底部的语言名称也可以手动切换。

        查找与替换
        点右上角的放大镜，在查找栏中输入关键词。展开替换栏，可逐个替换或全部替换。

        保存与分享
        新建的文件会保存在“文件”App 的「我的 iPhone」或「我的 iPad」里的「轻码」文件夹中。编辑外部文件时，“保存”会更新原文件。

        本页是示例，随意修改后点“保存”，即可创建自己的副本。
        """),
        ExampleFile(name: "settings.json", text: """
        {
          "name": "轻码",
          "version": "1.0",
          "editor": {
            "fontSize": 15,
            "lineNumbers": true,
            "wordWrap": true,
            "tabSize": 4
          },
          "languages": [
            "Python",
            "Rust",
            "Swift"
          ]
        }
        """),
        ExampleFile(name: "hello.py", text: """
        # 一份来自 Python 的问候
        from datetime import date


        def hello(name: str) -> str:
            today = date.today()
            return f"你好，{name}！{today}"


        if __name__ == "__main__":
            friends = ["小林", "阿青", "小白"]
            for friend in friends:
                print(hello(friend))
        """),
        ExampleFile(name: "index.html", text: """
        <!doctype html>
        <html lang="zh-CN">
          <head>
            <meta charset="utf-8">
            <title>我的主页</title>
          </head>
          <body>
            <h1>你好，世界！</h1>
            <p>这是我的第一个网页。</p>
          </body>
        </html>
        """),
        ExampleFile(name: "main.rs", text: """
        // 计算前十个平方数
        fn square(n: i32) -> i32 {
            n * n
        }

        fn main() {
            for n in 1..=10 {
                println!("{}² = {}", n, square(n));
            }
        }
        """),
        ExampleFile(name: "catalog.xml", text: """
        <?xml version="1.0" encoding="UTF-8"?>
        <catalog>
          <book id="101">
            <title>春日手记</title>
            <price>36.00</price>
          </book>
          <book id="102">
            <title>海边散步</title>
            <price>28.00</price>
          </book>
        </catalog>
        """),
        ExampleFile(name: "main.c", text: """
        #include <stdio.h>

        int main(void) {
            int sum = 0;
            for (int i = 1; i <= 10; ++i) {
                sum += i;
            }
            printf("sum = %d\\n", sum);
            return 0;
        }
        """),
        ExampleFile(name: "Program.cs", text: """
        using System;

        class Program
        {
            static void Main()
            {
                string[] names = { "Ada", "Lin" };
                foreach (var name in names)
                {
                    Console.WriteLine($"Hello, {name}!");
                }
            }
        }
        """),
        ExampleFile(name: "README.md", text: """
        # 旅行计划

        周末，去海边走走。

        ## 随身物品
        - [x] 相机
        - [ ] 充电器
        - [ ] 遮阳帽

        > 记得在日落前赶到灯塔。
        """)
    ]
}

struct LibraryItem: Identifiable, Codable, Equatable {
    let name: String
    let size: Int
    let updated: Date
    private let bookmark: Data?
    private let path: String?
    private let isLocal: Bool

    var id: String { path ?? "local/\(name)" }
    var format: TextFormat { .detect(filename: name) }

    init(url: URL, size: Int, updated: Date = Date(), remember: Bool = true) {
        name = url.lastPathComponent
        self.size = size
        self.updated = updated
        isLocal = url.deletingLastPathComponent().standardizedFileURL.path == URL.documentsDirectory.standardizedFileURL.path
        path = isLocal ? nil : url.standardizedFileURL.path
        if remember && !isLocal {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            bookmark = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        } else {
            bookmark = nil
        }
    }

    func resolve() throws -> URL {
        if isLocal { return try DocumentIO.localURL(filename: name) }
        if let bookmark {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI],
                                       relativeTo: nil, bookmarkDataIsStale: &stale) {
                return resolved
            }
        }
        guard let path else { throw DocumentIOError.cannotRead }
        return URL(fileURLWithPath: path)
    }

    static func localFiles() -> [Self] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .isSymbolicLinkKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: .documentsDirectory,
                                                                 includingPropertiesForKeys: Array(keys))) ?? []
        return urls.compactMap { url in
            guard url.lastPathComponent != ".DS_Store",
                  let info = try? url.resourceValues(forKeys: keys),
                  info.isRegularFile == true, info.isSymbolicLink != true else { return nil }
            return LibraryItem(url: url, size: info.fileSize ?? 0, updated: info.contentModificationDate ?? .distantPast, remember: false)
        }.sorted { $0.updated > $1.updated }
    }

    static func readRecent() -> [Self] {
        guard let data = UserDefaults.standard.data(forKey: "recentFiles") else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }
}

# 轻码 · Qingma

有时候，打开电脑花的时间，比改完那一行还长。

我想在手机上点开一个 JSON，把一个 `false` 改成 `true`，存回原处。下次想改回来，最好也别让我再翻一遍文件夹。就为这点事，我给 iPhone 和 iPad 写了个文本和代码编辑器，叫**轻码**。

<p>
  <img src="docs/screenshots/library.png" width="30%" alt="在文件库里打开文件或试用示例">
  <img src="docs/screenshots/quick-edit.gif" width="30%" alt="在模拟器里把拍摄间隔从 3 秒改成 30 秒，保存后从最近打开重读">
  <img src="docs/screenshots/selectall.png" width="30%" alt="保存左侧的全选按钮和选中的正文">
</p>

## 我最喜欢的，居然是「最近打开」

动图里，我把 `晚霞.py` 的拍摄间隔从 3 秒改成 30 秒，存好退出来，文件就排在了第一位。

其实，哪怕只是打开文件看了一眼，一个字都没改，它也会出现在这里。下次点一下，就能读到原文件现在的内容。对我来说，省下的那几次翻找，比多一个按钮实用得多。

轻码在本机记住最近 30 个文件的位置。长按可以移除记录，原文件会留在原处。如果文件被移走或访问权限失效，可能需要用「打开文件」再选一次。

## 拿什么试试？

- **想随手改几个字**，可以打开 TXT、Markdown 或 CSV。怕改错了，就先「另存为」一份。
- **遇到一整行的 JSON**，可以切换自动换行，或直接查找、替换。XML、HTML、YAML 也能打开。
- **要改几行代码**，可以试试 Python、C、C++、C#、Rust、Swift。行号、缩进和常用符号都在手边。轻码只负责编辑，运行代码还得交给对应的开发工具。

手头没文件，打开「示例文件」里的 `hello.py` 随便改。点「保存」会新建本机副本，原来的示例还在。

## 加一个「全选」，怎么就折腾到了第 30,000 行？

起初我只想在「保存」左边加个按钮。短文档一切正常。换成 6 万行文本，点完全选，滚到中间，蓝色居然没了。这时候要是按一下删除，到底会删多少？

左边和右边是同一个文件、同一个位置。两次其实都选中了全文。

| 修复前，滚到中间选区消失 | 修复后，滚到哪里都能看到选区 |
| --- | --- |
| ![第 3 万行附近缺少蓝色背景](docs/screenshots/selection-before.png) | ![同一位置的蓝色选区恢复](docs/screenshots/selection-after.png) |

最后让选区跟着滚动刷新。为了以后能抓住这个问题，我还给[自动化测试](QingmaTests/LongSelectionTests.swift)加了个有点笨、但很管用的检查，直接去截图里找那条蓝色。

接着把自动换行关掉，又遇到一行字还没读完，屏幕就滑到头了。修完滚动宽度和屏外文字的绘制，我用 **120 多万个字符的一行**做了测试。找到行尾的 `END!!`，敲下 `ABCD`，看着光标还好好地跟在 D 后面，这才放心。

## 在自己的设备上跑起来

用 Xcode 16 或更新版本打开 [Qingma.xcodeproj](Qingma.xcodeproj)，选中 **Qingma** 和 iOS 17 或更新版本的模拟器，按 **⌘R**。装到真机时，在 Signing & Capabilities 选择自己的团队，并按需换一个唯一的 Bundle Identifier。

项目用 SwiftUI 和 TextKit 编写，没有第三方依赖。打开和原地保存的文件上限是 10 MiB。长文档可能切换为单色显示，仍然可以全选和编辑。编码、草稿恢复和具体限制见[使用指南](docs/guide.md)。

如果遇到一个让轻码犯难的文件，欢迎[提个 Issue](https://github.com/okicando/Qingma/issues)。告诉我文件有多大、哪一步出了问题就很有帮助。真实内容记得先打码。

[MIT 许可证](LICENSE) · [iPad 截图](docs/screenshots/ipad.png) · [快捷键工具栏](docs/screenshots/keyboard.png) · [JSON 编辑截图](docs/screenshots/json.png)

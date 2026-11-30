import FermiumTesting
import Foundation

let dirs = Array(CommandLine.arguments.dropFirst())
guard !dirs.isEmpty else {
    FileHandle.standardError.write(Data("usage: copycheck <dir>...\n".utf8))
    exit(2)
}

let uiMarkers = ["View", "Pane", "Window", "Menu", "Settings", "About"]
var files: [URL] = []
for dir in dirs {
    let root = URL(fileURLWithPath: dir, isDirectory: true)
    let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
    while let url = walker?.nextObject() as? URL {
        if url.pathExtension == "swift" { files.append(url) }
    }
}

let ui = files.filter { file in uiMarkers.contains { file.path.contains($0) } }
let violations = CopyRules.check(sources: files, uiFiles: ui)
for violation in violations {
    print("\(violation.file.path):\(violation.line): \(violation.rule): \(violation.text)")
}
exit(violations.isEmpty ? 0 : 1)

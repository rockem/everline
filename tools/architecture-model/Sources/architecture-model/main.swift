import ArchitectureModel
import Foundation

// Usage: architecture-model [--root DIR] [--output FILE] PATH...
// PATH is a Swift file or a folder (searched recursively). File paths in the model are relative to --root (default:
// the current folder). The JSON goes to FILE, or to standard output.

var paths: [String] = []
var root = FileManager.default.currentDirectoryPath
var output: String?
var arguments = CommandLine.arguments.dropFirst()
while let argument = arguments.popFirst() {
    switch argument {
    case "--root": root = arguments.popFirst() ?? root
    case "--output": output = arguments.popFirst()
    default: paths.append(argument)
    }
}
guard !paths.isEmpty else {
    FileHandle.standardError.write(Data("usage: architecture-model [--root DIR] [--output FILE] PATH...\n".utf8))
    exit(2)
}

let rootURL = URL(fileURLWithPath: root).standardizedFileURL
var urls: [URL] = []
for path in paths {
    let url = URL(fileURLWithPath: path).standardizedFileURL
    var isFolder: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else {
        FileHandle.standardError.write(Data("no such file or folder: \(path)\n".utf8))
        exit(1)
    }
    if isFolder.boolValue {
        let found = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        urls += found
    } else {
        urls.append(url)
    }
}

let sources = urls.sorted { $0.path < $1.path }.map { url -> SourceFile in
    guard let text = try? String(contentsOf: url, encoding: .utf8) else {
        FileHandle.standardError.write(Data("cannot read \(url.path)\n".utf8))
        exit(1)
    }
    let prefix = rootURL.path + "/"
    let relative = url.path.hasPrefix(prefix) ? String(url.path.dropFirst(prefix.count)) : url.path
    return SourceFile(path: relative, text: text)
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
let json = try encoder.encode(ArchitectureExtractor.extract(sources))
if let output {
    try json.write(to: URL(fileURLWithPath: output))
} else {
    FileHandle.standardOutput.write(json)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

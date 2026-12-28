import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else {
    print("usage: filter-benchmark <hash-set|label-trie|radix-tree|sorted-blob|mapped-hash|compile> <list files...>")
    exit(64)
}
try BenchmarkRunner(files: arguments.dropFirst().map { URL(fileURLWithPath: $0) }).run(candidate: arguments[0])

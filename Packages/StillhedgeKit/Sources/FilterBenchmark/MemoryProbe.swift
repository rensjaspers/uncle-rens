import Foundation

struct MemoryProbe {
    func readFootprint() -> (privateMegabytes: Double, fileBackedMegabytes: Double) {
        #if canImport(Darwin)
        return (readDarwinFootprint(), 0)
        #else
        return (readStatus("RssAnon"), readStatus("RssFile"))
        #endif
    }

    #if canImport(Darwin)
    private func readDarwinFootprint() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / 1_048_576
    }
    #else
    func readPeakMegabytes() -> Double { readStatus("VmHWM") }

    private func readStatus(_ key: String) -> Double {
        let status = (try? String(contentsOfFile: "/proc/self/status", encoding: .utf8)) ?? ""
        let line = status.split(separator: "\n").first { $0.hasPrefix(key) }
        let fields = line?.split(whereSeparator: \.isWhitespace) ?? []
        guard fields.count > 1 else { return 0 }
        return (Double(fields[1]) ?? 0) / 1024
    }
    #endif
}

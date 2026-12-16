import Darwin
import Foundation

public struct SystemHealthSnapshot: Sendable {
    public let cpuUsagePercent: Double
    public let ramUsedBytes: UInt64
    public let ramTotalBytes: UInt64
    public let diskTotalBytes: Int64
    public let diskFreeBytes: Int64
    public let diskUsedBytes: Int64
    public let thermalState: ProcessInfo.ThermalState
    public let smartStatus: String
    public let uptimeSeconds: TimeInterval

    public var ramUsageFraction: Double {
        guard ramTotalBytes > 0 else { return 0 }
        return min(1, max(0, Double(ramUsedBytes) / Double(ramTotalBytes)))
    }

    public var diskUsageFraction: Double {
        guard diskTotalBytes > 0 else { return 0 }
        return min(1, max(0, Double(diskUsedBytes) / Double(diskTotalBytes)))
    }
}

/// Monitor en vivo de salud del SSD, CPU, RAM y estado térmico de macOS (#14).
public enum SystemHealthMonitorService {

    public static func captureSnapshot() -> SystemHealthSnapshot {
        let totalRAM = ProcessInfo.processInfo.physicalMemory
        let usedRAM = currentUsedRAMBytes()
        let cpu = currentCPUUsagePercent()
        let disk = currentBootDiskUsage()
        let thermal = ProcessInfo.processInfo.thermalState
        let smart = querySMARTStatus()
        let uptime = ProcessInfo.processInfo.systemUptime

        return SystemHealthSnapshot(
            cpuUsagePercent: cpu,
            ramUsedBytes: usedRAM,
            ramTotalBytes: totalRAM,
            diskTotalBytes: disk.total,
            diskFreeBytes: disk.free,
            diskUsedBytes: max(0, disk.total - disk.free),
            thermalState: thermal,
            smartStatus: smart,
            uptimeSeconds: uptime
        )
    }

    private static func currentUsedRAMBytes() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let res = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard res == KERN_SUCCESS else { return 0 }
        var hostPageSize: vm_size_t = 4096
        host_page_size(mach_host_self(), &hostPageSize)
        let pageSize = UInt64(hostPageSize)
        let active = UInt64(stats.active_count) * pageSize
        let wired = UInt64(stats.wire_count) * pageSize
        let compressed = UInt64(stats.compressor_page_count) * pageSize
        return active + wired + compressed
    }

    private static func currentCPUUsagePercent() -> Double {
        var loadInfo = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let res = withUnsafeMutablePointer(to: &loadInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard res == KERN_SUCCESS else { return 0 }
        let user = Double(loadInfo.cpu_ticks.0)
        let sys = Double(loadInfo.cpu_ticks.1)
        let idle = Double(loadInfo.cpu_ticks.2)
        let nice = Double(loadInfo.cpu_ticks.3)
        let total = user + sys + idle + nice
        guard total > 0 else { return 0 }
        return min(100, max(0, ((user + sys + nice) / total) * 100.0))
    }

    private static func currentBootDiskUsage() -> (total: Int64, free: Int64) {
        var st = statfs()
        if statfs("/", &st) == 0 {
            let blockSize = Int64(st.f_bsize)
            let total = Int64(st.f_blocks) * blockSize
            let free = Int64(st.f_bavail) * blockSize
            return (total, free)
        }
        let rootURL = URL(fileURLWithPath: "/")
        let vals = try? rootURL.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])
        let total = Int64(vals?.volumeTotalCapacity ?? 0)
        let free = Int64(vals?.volumeAvailableCapacity ?? 0)
        return (total, free)
    }

    private final class SMARTCacheBox: @unchecked Sendable {
        let lock = NSLock()
        var status: String = "Verified"
        var lastFetchedAt: TimeInterval = 0
        var isFetching: Bool = false
    }

    private static let smartCache = SMARTCacheBox()

    private static func querySMARTStatus() -> String {
        let now = Date().timeIntervalSinceReferenceDate
        smartCache.lock.lock()
        let cached = smartCache.status
        let shouldRefresh = !smartCache.isFetching && (now - smartCache.lastFetchedAt > 300)
        if shouldRefresh {
            smartCache.isFetching = true
        }
        smartCache.lock.unlock()

        if shouldRefresh {
            DispatchQueue.global(qos: .utility).async {
                let fresh = runDiskutilSMART()
                let doneAt = Date().timeIntervalSinceReferenceDate
                smartCache.lock.lock()
                smartCache.status = fresh
                smartCache.lastFetchedAt = doneAt
                smartCache.isFetching = false
                smartCache.lock.unlock()
            }
        }
        return cached
    }

    private static func runDiskutilSMART() -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        proc.arguments = ["info", "/"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            for line in text.components(separatedBy: .newlines) {
                if line.localizedCaseInsensitiveContains("SMART Status") {
                    let parts = line.split(separator: ":", maxSplits: 1)
                    if parts.count == 2 {
                        return parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
            }
        } catch {}
        return "Verified"
    }
}

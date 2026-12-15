import Foundation
import Observation
#if os(macOS)
import Darwin
import IOKit.ps
#endif

@Observable
final class SystemMonitor {
    var cpuUsage: Double = 0
    var memoryUsedBytes: Int64 = 0
    var memoryActiveBytes: Int64 = 0
    var memoryInactiveBytes: Int64 = 0
    var memoryWiredBytes: Int64 = 0
    var memoryCompressedBytes: Int64 = 0
    var memoryTotalBytes: Int64 = Int64(ProcessInfo.processInfo.physicalMemory)

    var diskTotalBytes: Int64 = 0
    var diskFreeBytes: Int64 = 0
    var diskPurgeableBytes: Int64 = 0

    var batteryPercent: Double? = nil
    var isCharging: Bool = false
    var batteryCondition: String = "N/A"

    var networkDownBytesPerSec: Double = 0
    var networkUpBytesPerSec: Double = 0

    var uptimeText: String = "—"
    var thermalLabel: String = "Nominal"
    var macOSVersionText: String = ProcessInfo.processInfo.operatingSystemVersionString
    var chipOrHostName: String = Host.current().localizedName ?? "Mac"

    var cpuHistory: [Double] = Array(repeating: 0, count: 30)
    var ramHistory: [Double] = Array(repeating: 0, count: 30)

    var memoryUsedRatio: Double {
        guard memoryTotalBytes > 0 else { return 0 }
        return min(1, max(0, Double(memoryUsedBytes) / Double(memoryTotalBytes)))
    }

    var diskUsedBytes: Int64 {
        max(0, diskTotalBytes - diskFreeBytes)
    }

    var diskUsedRatio: Double {
        guard diskTotalBytes > 0 else { return 0 }
        return min(1, max(0, Double(diskUsedBytes) / Double(diskTotalBytes)))
    }

    var healthScore: Int {
        var score = 100
        if diskUsedRatio > 0.90 { score -= 22 }
        else if diskUsedRatio > 0.80 { score -= 12 }
        if memoryUsedRatio > 0.88 { score -= 18 }
        else if memoryUsedRatio > 0.78 { score -= 8 }
        if cpuUsage > 0.80 { score -= 15 }
        if ProcessInfo.processInfo.thermalState == .serious { score -= 10 }
        if ProcessInfo.processInfo.thermalState == .critical { score -= 22 }
        return max(30, min(100, score))
    }

    @ObservationIgnored private var monitorTask: Task<Void, Never>?
    @ObservationIgnored private var previousCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    @ObservationIgnored private var previousNetBytes: (rx: UInt64, tx: UInt64, time: Date)?

    init() {
        sample()
        startMonitoring()
    }

    func startMonitoring() {
        guard monitorTask == nil else { return }
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { break }
                self?.sample()
            }
        }
    }

    func stopMonitoring() {
        monitorTask?.cancel()
        monitorTask = nil
    }

    func sample() {
        sampleCPU()
        sampleMemory()
        sampleDisk()
        sampleBattery()
        sampleNetwork()
        sampleSystemMetadata()

        cpuHistory.append(cpuUsage)
        if cpuHistory.count > 30 { cpuHistory.removeFirst() }
        ramHistory.append(memoryUsedRatio)
        if ramHistory.count > 30 { ramHistory.removeFirst() }
    }

    private func sampleCPU() {
        #if os(macOS)
        var cpuInfo: host_cpu_load_info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &cpuInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        let user = UInt64(cpuInfo.cpu_ticks.0)
        let system = UInt64(cpuInfo.cpu_ticks.1)
        let idle = UInt64(cpuInfo.cpu_ticks.2)
        let nice = UInt64(cpuInfo.cpu_ticks.3)

        if let prev = previousCPUTicks {
            let dUser = user >= prev.user ? user - prev.user : 0
            let dSys = system >= prev.system ? system - prev.system : 0
            let dIdle = idle >= prev.idle ? idle - prev.idle : 0
            let dNice = nice >= prev.nice ? nice - prev.nice : 0
            let total = dUser + dSys + dIdle + dNice
            if total > 0 {
                cpuUsage = min(1, max(0, Double(dUser + dSys + dNice) / Double(total)))
            }
        }
        previousCPUTicks = (user, system, idle, nice)
        #endif
    }

    private func sampleMemory() {
        #if os(macOS)
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        let pageSize = Int64(vm_kernel_page_size)
        let active = Int64(stats.active_count) * pageSize
        let inactive = Int64(stats.inactive_count) * pageSize
        let wired = Int64(stats.wire_count) * pageSize
        let compressed = Int64(stats.compressor_page_count) * pageSize

        memoryActiveBytes = active
        memoryInactiveBytes = inactive
        memoryWiredBytes = wired
        memoryCompressedBytes = compressed
        memoryUsedBytes = min(memoryTotalBytes, active + wired + compressed)
        #endif
    }

    private func sampleDisk() {
        let rootURL = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ]
        guard let values = try? rootURL.resourceValues(forKeys: keys) else { return }
        let total = Int64(values.volumeTotalCapacity ?? 0)
        let strictFree = Int64(values.volumeAvailableCapacity ?? 0)
        let importantFree = values.volumeAvailableCapacityForImportantUsage ?? strictFree

        diskTotalBytes = total
        diskFreeBytes = max(strictFree, importantFree)
        diskPurgeableBytes = max(0, importantFree - strictFree)
    }

    private func sampleBattery() {
        #if os(macOS)
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              let source = list.first,
              let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
            batteryPercent = nil
            batteryCondition = "AC Desktop"
            return
        }
        if let current = desc[kIOPSCurrentCapacityKey as String] as? Int,
           let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int, maxCap > 0 {
            batteryPercent = Double(current) / Double(maxCap)
        }
        isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
        batteryCondition = (desc[kIOPSBatteryHealthKey as String] as? String) ?? "Good"
        #endif
    }

    private func sampleNetwork() {
        #if os(macOS)
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return }
        defer { freeifaddrs(ifaddr) }

        var rx: UInt64 = 0
        var tx: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let name = String(cString: current.pointee.ifa_name)
            if name != "lo0",
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let data = current.pointee.ifa_data {
                let netData = data.assumingMemoryBound(to: if_data.self).pointee
                rx += UInt64(netData.ifi_ibytes)
                tx += UInt64(netData.ifi_obytes)
            }
            ptr = current.pointee.ifa_next
        }

        let now = Date()
        if let prev = previousNetBytes {
            let dt = now.timeIntervalSince(prev.time)
            if dt > 0.2 {
                networkDownBytesPerSec = rx >= prev.rx ? Double(rx - prev.rx) / dt : 0
                networkUpBytesPerSec = tx >= prev.tx ? Double(tx - prev.tx) / dt : 0
            }
        }
        previousNetBytes = (rx, tx, now)
        #endif
    }

    private func sampleSystemMetadata() {
        let uptime = ProcessInfo.processInfo.systemUptime
        let days = Int(uptime) / 86400
        let hours = (Int(uptime) % 86400) / 3600
        let minutes = (Int(uptime) % 3600) / 60
        if days > 0 {
            uptimeText = "\(days)d \(hours)h \(minutes)m"
        } else {
            uptimeText = "\(hours)h \(minutes)m"
        }

        switch ProcessInfo.processInfo.thermalState {
        case .nominal: thermalLabel = "Nominal"
        case .fair: thermalLabel = "Fair"
        case .serious: thermalLabel = "Elevated"
        case .critical: thermalLabel = "Critical"
        @unknown default: thermalLabel = "Normal"
        }
    }
}

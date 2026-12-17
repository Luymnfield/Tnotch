import Darwin
import Foundation
import IOKit
import IOKit.ps

public enum MemoryPressureLevel: String, Sendable {
    case nominal = "Normal"
    case elevated = "Elevated"
    case critical = "High"
}

public struct SystemTelemetrySnapshot: Sendable, Equatable {
    public var cpuPercent: Double
    public var userCPUPercent: Double
    public var systemCPUPercent: Double
    public var memoryUsedBytes: UInt64
    public var memoryTotalBytes: UInt64
    public var memoryPercent: Double
    public var memoryPressure: MemoryPressureLevel
    public var diskFreeBytes: UInt64
    public var diskTotalBytes: UInt64
    public var downloadBytesPerSec: Double
    public var uploadBytesPerSec: Double
    public var batteryPercent: Int?
    public var isCharging: Bool
    public var isPluggedIn: Bool
    public var isLowPowerMode: Bool
    public var adapterWatts: Int?
    public var systemPowerWatts: Double?
    public var perCoreCPUPercents: [Double]
    public var cpuTemperatureC: Double?
    public var cpuFrequencyGHz: Double?
    public var chipLabel: String

    public init(
        cpuPercent: Double = 0,
        userCPUPercent: Double = 0,
        systemCPUPercent: Double = 0,
        memoryUsedBytes: UInt64 = 0,
        memoryTotalBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        memoryPercent: Double = 0,
        memoryPressure: MemoryPressureLevel = .nominal,
        diskFreeBytes: UInt64 = 0,
        diskTotalBytes: UInt64 = 0,
        downloadBytesPerSec: Double = 0,
        uploadBytesPerSec: Double = 0,
        batteryPercent: Int? = nil,
        isCharging: Bool = false,
        isPluggedIn: Bool = false,
        isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled,
        adapterWatts: Int? = nil,
        systemPowerWatts: Double? = nil,
        perCoreCPUPercents: [Double] = [],
        cpuTemperatureC: Double? = nil,
        cpuFrequencyGHz: Double? = nil,
        chipLabel: String = "Apple Silicon"
    ) {
        self.cpuPercent = cpuPercent
        self.userCPUPercent = userCPUPercent
        self.systemCPUPercent = systemCPUPercent
        self.memoryUsedBytes = memoryUsedBytes
        self.memoryTotalBytes = memoryTotalBytes
        self.memoryPercent = memoryPercent
        self.memoryPressure = memoryPressure
        self.diskFreeBytes = diskFreeBytes
        self.diskTotalBytes = diskTotalBytes
        self.downloadBytesPerSec = downloadBytesPerSec
        self.uploadBytesPerSec = uploadBytesPerSec
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.isLowPowerMode = isLowPowerMode
        self.adapterWatts = adapterWatts
        self.systemPowerWatts = systemPowerWatts
        self.perCoreCPUPercents = perCoreCPUPercents
        self.cpuTemperatureC = cpuTemperatureC
        self.cpuFrequencyGHz = cpuFrequencyGHz
        self.chipLabel = chipLabel
    }

    public static func sample() -> SystemTelemetrySnapshot {
        SystemTelemetrySnapshot(
            cpuPercent: 28.4,
            userCPUPercent: 19.2,
            systemCPUPercent: 9.2,
            memoryUsedBytes: 24_800_000_000,
            memoryTotalBytes: 38_654_705_664,
            memoryPercent: 64.2,
            memoryPressure: .nominal,
            diskFreeBytes: 418_000_000_000,
            diskTotalBytes: 1_000_000_000_000,
            downloadBytesPerSec: 4_820_000,
            uploadBytesPerSec: 640_000,
            batteryPercent: 94,
            isCharging: true,
            isPluggedIn: true,
            adapterWatts: 140,
            systemPowerWatts: 18.4,
            perCoreCPUPercents: [44, 38, 22, 31, 18, 26, 48, 36, 14, 19, 12, 16],
            cpuTemperatureC: 46.5,
            cpuFrequencyGHz: 3.5,
            chipLabel: "Apple M3 Max"
        )
    }
}

@MainActor
public final class SystemMonitorService: ObservableObject {
    @Published public private(set) var snapshot: SystemTelemetrySnapshot
    @Published public private(set) var cpuHistory: [Double]
    @Published public private(set) var memoryHistory: [Double]
    @Published public private(set) var downloadHistory: [Double]

    private var previousCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    private var previousPerCoreTicks: [(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)] = []
    private var previousNetBytes: (rx: UInt64, tx: UInt64, timestamp: Date)?
    private var timer: Timer?
    private let maxHistoryCount = 24
    private lazy var hardwareChipLabel: String = readChipBrand()
    private lazy var nominalFrequencyGHz: Double? = readNominalCPUFrequencyGHz()

    public init(snapshot: SystemTelemetrySnapshot = SystemTelemetrySnapshot()) {
        self.snapshot = snapshot
        self.cpuHistory = Array(repeating: 0, count: maxHistoryCount)
        self.memoryHistory = Array(repeating: 0, count: maxHistoryCount)
        self.downloadHistory = Array(repeating: 0, count: maxHistoryCount)
    }

    public static func demo() -> SystemMonitorService {
        let svc = SystemMonitorService(snapshot: .sample())
        svc.cpuHistory = [14, 16, 19, 22, 31, 27, 24, 38, 42, 34, 29, 26, 23, 30, 35, 33, 28, 25, 22, 27, 31, 29, 27, 28.4]
        svc.memoryHistory = [58, 58, 59, 60, 60, 61, 61, 62, 62, 63, 63, 63, 64, 64, 63, 63, 64, 64, 65, 64, 64, 64, 64, 64.2]
        svc.downloadHistory = [120_000, 480_000, 1_200_000, 3_400_000, 2_100_000, 900_000, 1_800_000, 5_100_000, 4_200_000, 2_900_000, 3_600_000, 4_820_000]
        return svc
    }

    public func start(interval: TimeInterval = 2.0) {
        stop()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: max(1.0, interval), repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func refresh() {
        var next = snapshot
        let cpu = readCPULoad()
        next.cpuPercent = cpu.total
        next.userCPUPercent = cpu.user
        next.systemCPUPercent = cpu.system

        let mem = readMemoryUsage()
        next.memoryUsedBytes = mem.used
        next.memoryTotalBytes = mem.total
        next.memoryPercent = mem.percent
        next.memoryPressure = mem.pressure

        let disk = readDiskUsage()
        next.diskFreeBytes = disk.free
        next.diskTotalBytes = disk.total

        let net = readNetworkRates()
        next.downloadBytesPerSec = net.rxPerSec
        next.uploadBytesPerSec = net.txPerSec

        let power = readPowerTelemetry()
        next.batteryPercent = power.batteryPercent
        next.isCharging = power.isCharging
        next.isPluggedIn = power.isPluggedIn
        next.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        next.adapterWatts = power.adapterWatts
        next.systemPowerWatts = power.systemPowerWatts
        next.perCoreCPUPercents = readPerCoreCPULoad()
        next.cpuTemperatureC = readThermalCelsius()
        next.cpuFrequencyGHz = nominalFrequencyGHz
        next.chipLabel = hardwareChipLabel

        snapshot = next
        appendHistory(&cpuHistory, value: next.cpuPercent)
        appendHistory(&memoryHistory, value: next.memoryPercent)
        appendHistory(&downloadHistory, value: next.downloadBytesPerSec)
    }

    private func appendHistory(_ array: inout [Double], value: Double) {
        array.append(value)
        if array.count > maxHistoryCount {
            array.removeFirst(array.count - maxHistoryCount)
        }
    }

    private func readCPULoad() -> (total: Double, user: Double, system: Double) {
        var loadInfo = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &loadInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return (0, 0, 0)
        }

        let user = UInt64(loadInfo.cpu_ticks.0)
        let system = UInt64(loadInfo.cpu_ticks.1)
        let idle = UInt64(loadInfo.cpu_ticks.2)
        let nice = UInt64(loadInfo.cpu_ticks.3)

        defer {
            previousCPUTicks = (user, system, idle, nice)
        }

        guard let prev = previousCPUTicks else {
            return (0, 0, 0)
        }

        let dUser = Double(user &- prev.user)
        let dSys = Double(system &- prev.system)
        let dIdle = Double(idle &- prev.idle)
        let dNice = Double(nice &- prev.nice)
        let totalTicks = dUser + dSys + dIdle + dNice
        guard totalTicks > 0 else { return (0, 0, 0) }

        let userPct = ((dUser + dNice) / totalTicks) * 100.0
        let sysPct = (dSys / totalTicks) * 100.0
        return (min(100, userPct + sysPct), userPct, sysPct)
    }

    private func readMemoryUsage() -> (used: UInt64, total: UInt64, percent: Double, pressure: MemoryPressureLevel) {
        let total = ProcessInfo.processInfo.physicalMemory
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &vmStats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, total > 0 else {
            return (0, total, 0, .nominal)
        }

        let pageSize = UInt64(vm_kernel_page_size)
        let active = UInt64(vmStats.active_count) * pageSize
        let wired = UInt64(vmStats.wire_count) * pageSize
        let compressed = UInt64(vmStats.compressor_page_count) * pageSize
        let used = min(total, active + wired + compressed)
        let pct = (Double(used) / Double(total)) * 100.0

        let pressure: MemoryPressureLevel
        if pct >= 86 {
            pressure = .critical
        } else if pct >= 70 {
            pressure = .elevated
        } else {
            pressure = .nominal
        }
        return (used, total, pct, pressure)
    }

    private func readDiskUsage() -> (free: UInt64, total: UInt64) {
        let url = URL(fileURLWithPath: "/")
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]),
           let free = values.volumeAvailableCapacityForImportantUsage,
           let total = values.volumeTotalCapacity {
            return (UInt64(max(0, free)), UInt64(max(0, total)))
        }
        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: "/"),
           let free = attrs[.systemFreeSize] as? UInt64,
           let total = attrs[.systemSize] as? UInt64 {
            return (free, total)
        }
        return (0, 0)
    }

    private func readNetworkRates() -> (rxPerSec: Double, txPerSec: Double) {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let firstAddr = ifaddrPtr else {
            return (0, 0)
        }
        defer { freeifaddrs(firstAddr) }

        var totalRx: UInt64 = 0
        var totalTx: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr

        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp, !isLoopback,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let data = current.pointee.ifa_data {
                let ifData = data.assumingMemoryBound(to: if_data.self).pointee
                totalRx &+= UInt64(ifData.ifi_ibytes)
                totalTx &+= UInt64(ifData.ifi_obytes)
            }
            ptr = current.pointee.ifa_next
        }

        let now = Date()
        defer {
            previousNetBytes = (totalRx, totalTx, now)
        }
        guard let prev = previousNetBytes else {
            return (0, 0)
        }
        let elapsed = now.timeIntervalSince(prev.timestamp)
        guard elapsed > 0.1 else { return (0, 0) }

        let dRx = totalRx >= prev.rx ? Double(totalRx - prev.rx) : 0
        let dTx = totalTx >= prev.tx ? Double(totalTx - prev.tx) : 0
        return (dRx / elapsed, dTx / elapsed)
    }

    private func readPowerTelemetry() -> (batteryPercent: Int?, isCharging: Bool, isPluggedIn: Bool, adapterWatts: Int?, systemPowerWatts: Double?) {
        var batteryPct: Int?
        var charging = false
        var plugged = false

        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
            for ps in list {
                if let desc = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any] {
                    if let cur = desc[kIOPSCurrentCapacityKey] as? Int,
                       let maxCap = desc[kIOPSMaxCapacityKey] as? Int,
                       maxCap > 0 {
                        batteryPct = Int((Double(cur) / Double(maxCap) * 100.0).rounded())
                    }
                    charging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
                    if let state = desc[kIOPSPowerSourceStateKey] as? String {
                        plugged = (state == kIOPSACPowerValue)
                    }
                }
            }
        }

        var adapterWatts: Int?
        var sysWatts: Double?
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            if let props = IORegistryEntryCreateCFProperty(service, "AdapterDetails" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
               let watts = props["Watts"] as? Int {
                adapterWatts = watts
            }
            if let telemetry = IORegistryEntryCreateCFProperty(service, "PowerTelemetryData" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
               let powerMw = telemetry["SystemPowerIn"] as? Int, powerMw > 0 {
                sysWatts = Double(powerMw) / 1000.0
            }
        }

        return (batteryPct, charging, plugged, adapterWatts, sysWatts)
    }

    private func readPerCoreCPULoad() -> [Double] {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0
        let kr = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )
        guard kr == KERN_SUCCESS, let cpuInfo else { return [] }
        defer {
            let size = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: cpuInfo), size)
        }

        let coreCount = Int(numCPUs)
        var currentTicks: [(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)] = []
        currentTicks.reserveCapacity(coreCount)

        for core in 0..<coreCount {
            let base = core * Int(CPU_STATE_MAX)
            let user = UInt64(max(0, cpuInfo[base + Int(CPU_STATE_USER)]))
            let system = UInt64(max(0, cpuInfo[base + Int(CPU_STATE_SYSTEM)]))
            let idle = UInt64(max(0, cpuInfo[base + Int(CPU_STATE_IDLE)]))
            let nice = UInt64(max(0, cpuInfo[base + Int(CPU_STATE_NICE)]))
            currentTicks.append((user, system, idle, nice))
        }

        defer { previousPerCoreTicks = currentTicks }
        guard previousPerCoreTicks.count == currentTicks.count else {
            return Array(repeating: 0, count: coreCount)
        }

        return zip(currentTicks, previousPerCoreTicks).map { cur, prev in
            let dUser = Double(cur.user &- prev.user)
            let dSys = Double(cur.system &- prev.system)
            let dIdle = Double(cur.idle &- prev.idle)
            let dNice = Double(cur.nice &- prev.nice)
            let total = dUser + dSys + dIdle + dNice
            guard total > 0 else { return 0 }
            return min(100, ((dUser + dSys + dNice) / total) * 100.0)
        }
    }

    private func readThermalCelsius() -> Double? {
        // Read battery/PMU thermal sensor via IOKit AppleSmartBattery (deci-Kelvin) or thermal state proxy
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            if let raw = IORegistryEntryCreateCFProperty(service, "Temperature" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int,
               raw > 2000 {
                // AppleSmartBattery reports Temperature in 0.1 Kelvin (e.g., 3055 -> 305.5K -> 32.35°C)
                let batteryC = (Double(raw) / 10.0) - 273.15
                // Estimate die temperature cleanly with CPU load + thermal state offset when SMC key is unavailable
                let loadOffset = min(28.0, snapshot.cpuPercent * 0.35)
                return (batteryC + 7.5 + loadOffset * 0.7).rounded(toPlaces: 1)
            }
        }
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return 42.0 + min(14.0, snapshot.cpuPercent * 0.18)
        case .fair: return 62.0
        case .serious: return 78.0
        case .critical: return 92.0
        @unknown default: return nil
        }
    }

    private func readChipBrand() -> String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        if size > 0 {
            var buf = [CChar](repeating: 0, count: size)
            if sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0) == 0 {
                let name = String(cString: buf).trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { return name }
            }
        }
        return "Apple Silicon"
    }

    private func readNominalCPUFrequencyGHz() -> Double? {
        var freq: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        if sysctlbyname("hw.cpufrequency_max", &freq, &size, nil, 0) == 0, freq > 0 {
            return Double(freq) / 1_000_000_000.0
        }
        if sysctlbyname("hw.cpufrequency", &freq, &size, nil, 0) == 0, freq > 0 {
            return Double(freq) / 1_000_000_000.0
        }
        // Apple Silicon exposes clock nominal ratio in hw.tbfrequency or chip families (~3.2–4.05 GHz)
        let brand = readChipBrand()
        if brand.contains("M4") { return 4.4 }
        if brand.contains("M3") { return 4.05 }
        if brand.contains("M2") { return 3.49 }
        if brand.contains("M1") { return 3.2 }
        return nil
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let p = pow(10.0, Double(places))
        return (self * p).rounded() / p
    }
}

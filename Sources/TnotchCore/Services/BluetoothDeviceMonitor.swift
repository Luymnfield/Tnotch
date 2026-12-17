import AppKit
import Foundation
@preconcurrency import IOBluetooth
import IOKit

public struct BluetoothDeviceItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let symbolName: String
    public let isConnected: Bool
    public let batteryPercent: Int?
    public let leftBattery: Int?
    public let rightBattery: Int?
    public let caseBattery: Int?

    public var batterySummary: String? {
        if let leftBattery, let rightBattery {
            if let caseBattery {
                return "L \(leftBattery)% · R \(rightBattery)% · C \(caseBattery)%"
            }
            return "L \(leftBattery)% · R \(rightBattery)%"
        }
        if let batteryPercent {
            return "\(batteryPercent)%"
        }
        return nil
    }

    public init(
        id: String,
        name: String,
        symbolName: String,
        isConnected: Bool,
        batteryPercent: Int? = nil,
        leftBattery: Int? = nil,
        rightBattery: Int? = nil,
        caseBattery: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.isConnected = isConnected
        self.batteryPercent = batteryPercent
        self.leftBattery = leftBattery
        self.rightBattery = rightBattery
        self.caseBattery = caseBattery
    }
}

@MainActor
public final class BluetoothDeviceMonitor: NSObject, ObservableObject {
    @Published public private(set) var isBluetoothPoweredOn: Bool = true
    @Published public private(set) var devices: [BluetoothDeviceItem] = []

    private var connectNotification: IOBluetoothUserNotification?
    private weak var hudService: SystemHUDService?
    private var pollTimer: Timer?
    private let isDemo: Bool

    private typealias GetPowerStateFn = @convention(c) () -> Int32
    private typealias SetPowerStateFn = @convention(c) (Int32) -> Void
    private let btHandle: UnsafeMutableRawPointer?
    private let getPowerFn: GetPowerStateFn?
    private let setPowerFn: SetPowerStateFn?

    public init(hudService: SystemHUDService, isDemo: Bool = false) {
        self.hudService = hudService
        self.isDemo = isDemo
        let handle = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY)
        self.btHandle = handle
        if let handle, let sym = dlsym(handle, "IOBluetoothPreferenceGetControllerPowerState") {
            self.getPowerFn = unsafeBitCast(sym, to: GetPowerStateFn.self)
        } else {
            self.getPowerFn = nil
        }
        if let handle, let sym = dlsym(handle, "IOBluetoothPreferenceSetControllerPowerState") {
            self.setPowerFn = unsafeBitCast(sym, to: SetPowerStateFn.self)
        } else {
            self.setPowerFn = nil
        }
        super.init()
        if !isDemo {
            self.isBluetoothPoweredOn = readPowerState()
        }
    }

    public static func demo(hudService: SystemHUDService) -> BluetoothDeviceMonitor {
        let m = BluetoothDeviceMonitor(hudService: hudService, isDemo: true)
        m.isBluetoothPoweredOn = true
        m.devices = [
            BluetoothDeviceItem(id: "demo-airpods", name: "AirPods Pro", symbolName: "airpodspro", isConnected: true, batteryPercent: 88, leftBattery: 88, rightBattery: 86, caseBattery: 95),
            BluetoothDeviceItem(id: "demo-mouse", name: "Pebble M350s", symbolName: "computermouse", isConnected: true, batteryPercent: 92),
            BluetoothDeviceItem(id: "demo-bose", name: "Bose QC Earbuds II", symbolName: "headphones", isConnected: false, batteryPercent: nil)
        ]
        return m
    }

    public var connectedDevicesCount: Int {
        devices.filter(\.isConnected).count
    }

    public func start(interval: TimeInterval = 15.0) {
        guard !isDemo else { return }
        stop()
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(handleDeviceConnected(_:device:))
        )
        refreshDevices()
        pollTimer = Timer.scheduledTimer(withTimeInterval: max(5.0, interval), repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDevices()
            }
        }
    }

    public func stop() {
        connectNotification?.unregister()
        connectNotification = nil
        pollTimer?.invalidate()
        pollTimer = nil
    }

    public func refreshDevices() {
        guard !isDemo else { return }
        isBluetoothPoweredOn = readPowerState()
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        var list: [BluetoothDeviceItem] = []
        for dev in paired {
            let name = dev.name ?? dev.addressString ?? "Bluetooth Device"
            let id = dev.addressString ?? name
            let connected = dev.isConnected()
            let sym = Self.symbolForDevice(name: name, classOfDevice: dev.classOfDevice)
            let bat: (overall: Int?, left: Int?, right: Int?, casePct: Int?) = connected ? Self.lookupBattery(matchingName: name) : (nil, nil, nil, nil)
            list.append(
                BluetoothDeviceItem(
                    id: id,
                    name: name,
                    symbolName: sym,
                    isConnected: connected,
                    batteryPercent: bat.overall,
                    leftBattery: bat.left,
                    rightBattery: bat.right,
                    caseBattery: bat.casePct
                )
            )
        }
        devices = list.sorted { lhs, rhs in
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected && !rhs.isConnected }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    public func toggleBluetoothPower() {
        setBluetoothPower(!isBluetoothPoweredOn)
    }

    public func setBluetoothPower(_ enabled: Bool) {
        if isDemo {
            isBluetoothPoweredOn = enabled
            hudService?.triggerHUD(
                .custom(title: enabled ? "Bluetooth On" : "Bluetooth Off", subtitle: enabled ? "Ready" : "Off", symbolName: "dot.radiowaves.left.and.right"),
                duration: 2.0
            )
            return
        }

        if let setPowerFn {
            setPowerFn(enabled ? 1 : 0)
            isBluetoothPoweredOn = enabled
            hudService?.triggerHUD(
                .custom(title: enabled ? "Bluetooth On" : "Bluetooth Off", subtitle: enabled ? "Active" : "Off", symbolName: "dot.radiowaves.left.and.right"),
                duration: 2.0
            )
            Task {
                try? await Task.sleep(nanoseconds: 700_000_000)
                self.refreshDevices()
            }
        } else {
            openSystemBluetoothSettings()
        }
    }

    public func toggleConnection(for item: BluetoothDeviceItem) {
        if isDemo {
            devices = devices.map {
                $0.id == item.id
                    ? BluetoothDeviceItem(
                        id: $0.id,
                        name: $0.name,
                        symbolName: $0.symbolName,
                        isConnected: !$0.isConnected,
                        batteryPercent: $0.batteryPercent,
                        leftBattery: $0.leftBattery,
                        rightBattery: $0.rightBattery,
                        caseBattery: $0.caseBattery
                    )
                    : $0
            }
            return
        }
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let target = paired.first(where: { ($0.addressString ?? $0.name ?? "") == item.id || $0.name == item.name }) else {
            return
        }
        let shouldConnect = !item.isConnected
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if shouldConnect {
                _ = target.openConnection()
            } else {
                _ = target.closeConnection()
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 700_000_000)
                self?.refreshDevices()
            }
        }
    }

    public func openSystemBluetoothSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
    }

    private func readPowerState() -> Bool {
        if let getPowerFn {
            return getPowerFn() != 0
        }
        if let host = IOBluetoothHostController.default() {
            return host.powerState == kBluetoothHCIPowerStateON
        }
        return true
    }

    @objc private func handleDeviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let name = device.nameOrAddress ?? "Bluetooth Device"
        let cod = device.classOfDevice
        let symbol = Self.symbolForDevice(name: name, classOfDevice: cod)

        Task {
            try? await Task.sleep(nanoseconds: 650_000_000)
            let battery = Self.lookupBattery(matchingName: name)
            await MainActor.run {
                self.refreshDevices()
                self.hudService?.triggerHUD(
                    .bluetooth(
                        deviceName: name,
                        batteryPercent: battery.overall,
                        leftBattery: battery.left,
                        rightBattery: battery.right,
                        caseBattery: battery.casePct,
                        symbolName: symbol,
                        isConnected: true
                    ),
                    duration: 3.0
                )
            }
        }
    }

    nonisolated public static func symbolForDevice(name: String, classOfDevice: BluetoothClassOfDevice = 0) -> String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods pro") { return "airpodspro" }
        if lower.contains("airpods") { return "airpods.gen3" }
        if lower.contains("beats") || lower.contains("headphone") || lower.contains("sony") || lower.contains("bose") || lower.contains("earbuds") {
            return "headphones"
        }
        if lower.contains("keyboard") { return "keyboard" }
        if lower.contains("mouse") || lower.contains("pebble") { return "computermouse" }
        if lower.contains("trackpad") { return "rectangle.and.hand.point.up.left.filled" }
        if (classOfDevice & 0x1F00) == 0x0400 { return "headphones" }
        return "dot.radiowaves.left.and.right"
    }

    nonisolated private static func lookupBattery(matchingName targetName: String) -> (overall: Int?, left: Int?, right: Int?, casePct: Int?) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &iterator) == KERN_SUCCESS else {
            return (nil, nil, nil, nil)
        }
        defer { IOObjectRelease(iterator) }

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            var dictRef: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &dictRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = dictRef?.takeRetainedValue() as? [String: Any] {
                let product = (dict["Product"] as? String) ?? ""
                if !product.isEmpty && (product.localizedCaseInsensitiveContains(targetName) || targetName.localizedCaseInsensitiveContains(product)) {
                    let overall = dict["BatteryPercent"] as? Int
                    let left = dict["BatteryPercentLeft"] as? Int
                    let right = dict["BatteryPercentRight"] as? Int
                    let casePct = dict["BatteryPercentCase"] as? Int
                    if overall != nil || left != nil || right != nil {
                        return (overall, left, right, casePct)
                    }
                }
            }
        }
        return (nil, nil, nil, nil)
    }
}

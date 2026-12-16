import Foundation
import IOBluetooth
import IOKit

@MainActor
public final class BluetoothDeviceMonitor: NSObject {
    private var notification: IOBluetoothUserNotification?
    private weak var hudService: SystemHUDService?

    public init(hudService: SystemHUDService) {
        self.hudService = hudService
        super.init()
    }

    public func start() {
        stop()
        notification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(handleDeviceConnected(_:device:))
        )
    }

    public func stop() {
        notification?.unregister()
        notification = nil
    }

    @objc private func handleDeviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let name = device.nameOrAddress ?? "Bluetooth Device"
        let cod = device.classOfDevice
        let symbol = Self.symbolForDevice(name: name, classOfDevice: cod)

        // Small delay so HID / Apple battery telemetry settles in IORegistry
        Task {
            try? await Task.sleep(nanoseconds: 650_000_000)
            let battery = Self.lookupBattery(matchingName: name)
            await MainActor.run {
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
        if lower.contains("beats") || lower.contains("headphone") || lower.contains("sony") || lower.contains("bose") {
            return "headphones"
        }
        if lower.contains("keyboard") { return "keyboard" }
        if lower.contains("mouse") { return "computermouse" }
        if lower.contains("trackpad") { return "rectangle.and.hand.point.up.left.filled" }
        if (classOfDevice & 0x1F00) == 0x0400 { return "headphones" } // Audio/Video major class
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
                if product.localizedCaseInsensitiveContains(targetName) || targetName.localizedCaseInsensitiveContains(product), !product.isEmpty {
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

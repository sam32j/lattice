// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The System page lists connected USB devices with an icon read from their
/// product and vendor names.
enum ConnectedUSBDeviceTests {
    static func run(_ suite: TestSuite) {
        func device(_ name: String, _ vendor: String? = nil) -> ConnectedUSBDevice {
            ConnectedUSBDevice(id: name, name: name, vendorName: vendor, vendorId: 1, productId: 1, locationId: 0)
        }

        suite.run("connected USB devices read as what they are") {
            let expected: [(ConnectedUSBDevice, String)] = [
                (device("iPhone 16 Pro", "Apple Inc."), "iphone"),
                (device("Logitech BRIO", "Logitech"), "web.camera"),
                (device("YubiKey 5C NFC", "Yubico"), "key"),
                (device("SanDisk Extreme Pro", "SanDisk"), "externaldrive"),
                (device("Portable SSD T7", "Samsung"), "externaldrive"),
                (device("SD Card Reader", "Apple Inc."), "sdcard"),
                (device("Scarlett 2i2 4th Gen", "Focusrite"), "hifispeaker"),
                (device("Xbox Wireless Controller", "Microsoft"), "gamecontroller"),
                (device("Intuos Pro M", "Wacom"), "pencil.and.scribble"),
                (device("Arduino Uno", "Arduino SA"), "memorychip"),
                (device("USB 10/100/1000 LAN", "Realtek"), "network"),
                (device(""), "cable.connector"),
            ]
            for (device, symbol) in expected {
                suite.expect(device.symbolName == symbol,
                             "\(device.name.isEmpty ? "an unnamed device" : device.name) shows \(symbol)")
            }
            // A vendor name must not decide on its own: Microsoft is not a mic,
            // and "open" in a name is not a pen.
            suite.expect(device("Surface Dock", "Microsoft").symbolName == "cable.connector.horizontal",
                         "a Microsoft dock is not read as audio")
            suite.expect(device("OpenBCI Board").symbolName == "cable.connector",
                         "a name containing \"pen\" is not read as a tablet")
        }
    }
}

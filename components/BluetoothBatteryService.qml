pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower

// Shared battery model. Vendor providers publish normalized levels and watch
// watchedDeviceChanged to start/stop polling while device details are visible.
Singleton {
    id: root

    property var vendorBatteries: ({})
    // The same single SPP connection also carries vendor noise-control state.
    property var vendorNoiseControl: ({})
    property var watchedDevice: null

    signal noiseControlRequested(string mac, int mode)

    // Own the vendor helper (battery + noise control) through the detail-view watch.
    GalaxyBudsBatteryProvider { service: root }

    function normalizeMac(mac) {
        return String(mac || "").replace(/[^a-fA-F0-9]/g, "").toUpperCase();
    }

    function validLevel(level) {
        return typeof level === "number" && isFinite(level) && level >= 0;
    }

    function clampLevel(level) { return Math.max(0, Math.min(1, level)); }

    // Replace the map so bindings update; copy entries so callers cannot mutate
    // the published array without emitting a change notification.
    function setVendorBatteries(mac, entries) {
        const key = normalizeMac(mac);
        if (key.length !== 12) return;
        const next = Object.assign({}, vendorBatteries);
        next[key] = (entries || []).filter(entry => entry && validLevel(entry.level)).map((entry, index) => ({
            id: entry.id || "vendor:" + key + ":" + index,
            label: entry.label || "Battery",
            level: clampLevel(entry.level),
            charging: typeof entry.charging === "boolean" ? entry.charging : undefined,
            source: entry.source || "vendor"
        }));
        vendorBatteries = next;
    }

    function clearVendorBatteries(mac) {
        const next = Object.assign({}, vendorBatteries);
        delete next[normalizeMac(mac)];
        vendorBatteries = next;
    }

    function setVendorNoiseControl(mac, mode) {
        const key = normalizeMac(mac);
        if (key.length !== 12 || !Number.isInteger(mode) || mode < 0 || mode > 3) return;
        const next = Object.assign({}, vendorNoiseControl);
        next[key] = mode;
        vendorNoiseControl = next;
    }

    function clearVendorNoiseControl(mac) {
        const next = Object.assign({}, vendorNoiseControl);
        delete next[normalizeMac(mac)];
        vendorNoiseControl = next;
    }

    function noiseControlFor(device) {
        if (!device) return -1;
        const mode = vendorNoiseControl[normalizeMac(device.address)];
        return Number.isInteger(mode) && mode >= 0 && mode <= 3 ? mode : -1;
    }

    function requestNoiseControl(device, mode) {
        if (!device || !Number.isInteger(mode) || mode < 0 || mode > 3) return;
        const mac = normalizeMac(device.address);
        if (mac.length !== 12) return;
        noiseControlRequested(mac, mode);
    }

    function powerLabel(power) {
        switch (power.type) {
        case UPowerDeviceType.Mouse: return "Mouse";
        case UPowerDeviceType.Keyboard: return "Keyboard";
        case UPowerDeviceType.Headset: return "Headset";
        case UPowerDeviceType.Headphones: return "Headphones";
        case UPowerDeviceType.Speakers: return "Speaker";
        case UPowerDeviceType.Phone: return "Phone";
        case UPowerDeviceType.GamingInput: return "Controller";
        default: return power.model || "Battery";
        }
    }

    function batteriesFor(device) {
        if (!device) return [];
        const mac = normalizeMac(device.address);
        const vendor = vendorBatteries[mac] || [];
        const result = vendor.slice();
        const bluezLevel = device.batteryAvailable && validLevel(device.battery) ? clampLevel(device.battery) : undefined;
        if (vendor.length === 0 && bluezLevel !== undefined)
            result.push({ id: "bluez:" + mac, label: "Battery", level: bluezLevel, charging: undefined, source: "bluez" });

        if (mac.length !== 12) return result;
        const powerDevices = UPower.devices.values;
        for (let index = 0; index < powerDevices.length; ++index) {
            const power = powerDevices[index];
            // isPresent is only valid for Battery devices, not peripherals.
            if (!power.ready || (power.type === UPowerDeviceType.Battery && !power.isPresent)) continue;
            const serial = "serial" in power ? power.serial : "";
            if (normalizeMac(power.nativePath).indexOf(mac) < 0 && normalizeMac(serial).indexOf(mac) < 0) continue;
            if (!validLevel(power.percentage)) continue;
            // Quickshell exposes UPower percentage as a fraction (0..1).
            const level = clampLevel(power.percentage);
            if (bluezLevel !== undefined && Math.abs(level - bluezLevel) <= 0.0100001) continue;
            result.push({
                id: "upower:" + power.nativePath,
                label: powerLabel(power),
                level: level,
                charging: power.state === UPowerDeviceState.Unknown ? undefined : power.state === UPowerDeviceState.Charging,
                source: "upower"
            });
        }
        return result;
    }
}

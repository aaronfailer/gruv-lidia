pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.UPower

// Utilidades compartidas de Bluetooth: iconos por tipo de dispositivo y
// bateria. La bateria se resuelve sin subprocess ni /tmp:
//   1) device.battery  -> interfaz org.bluez.Battery1 de BlueZ (si existe).
//   2) UPower           -> el kernel publica p.ejo.
//      /sys/class/power_supply/ps-controller-battery-aa:bb:cc:dd:ee:ff, que
//      upowerd expone con nativePath conteniendo la direccion BT entera.
//      Ahi caen los joysticks (DS4) y demas HID con bateria.
// Todo es reactivo: se leen UPower.devices.values / .percentage dentro del
// binding, asi que el % se actualiza al conectar, desconectar o cambiar.
QtObject {
    id: util

    // Glifo Nerd Font por la propiedad "icon" de BlueZ.
    function iconFor(ic) {
        const map = {
            "input-gaming": "\uF11B",
            "input-keyboard": "\uF11C",
            "input-mouse": "\uF245",
            "input-tablet": "\uF24B",
            "phone": "\uF095",
            "computer": "\uF108",
            "computer-laptop": "\uF109",
            "audio-headset": "\uF025",
            "audio-headphones": "\uF025",
            "audio-card": "\uF001",
            "audio-input-microphone": "\uF130",
            "audio-accessory": "\uF025",
            "printer": "\uF02F",
            "scanner": "\uF02F",
            "modem": "\uF086",
            "network-wireless": "\uF1EB",
            "network-wired": "\uF0AC",
            "network-vpn": "\uF023",
            "camera-photo": "\uF030",
            "camera-video": "\uF03D",
            "camera-web": "\uF030",
            "gps": "\uF0AC",
            "input-card-reader": "\uF09C",
            "keyboard-mouse": "\uF11C"
        }
        return map[ic] || "\uF294"
    }

    // Porcentaje 0..100 del dispositivo, o -1 si el sistema no lo reporta.
    // (Un telefono no expone su bateria por Bluetooth clasico: no hay dato.)
    function batteryFor(dev) {
        if (!dev) return -1

        if (dev.batteryAvailable && dev.battery > 0)
            return Math.round(dev.battery * 100)

        const addr = (dev.address || "").toLowerCase()
        if (addr === "") return -1

        const vals = UPower.devices.values
        for (let i = 0; i < vals.length; i++) {
            const u = vals[i]
            if (!u.isPresent || !u.ready) continue
            if ((u.nativePath || "").toLowerCase().indexOf(addr) !== -1)
                return Math.round(u.percentage * 100)
        }
        return -1
    }

    // Dispositivo conectado que muestra la barra: primero uno con bateria
    // conocida; si ninguno la tiene, el primero conectado.
    function primaryDevice() {
        const vals = Bluetooth.devices.values
        let first = null
        for (let i = 0; i < vals.length; i++) {
            const d = vals[i]
            if (!d.connected) continue
            if (!first) first = d
            if (batteryFor(d) >= 0) return d
        }
        return first
    }
}

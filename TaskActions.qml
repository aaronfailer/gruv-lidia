pragma Singleton
import QtQuick
import Quickshell.Hyprland

// Logica compartida de "minimizar / restaurar" para TaskWidget y TaskPanel.
//
// Hyprland >= 0.57 usa configuracion Lua y el socket IPC interpreta los
// dispatchers como Lua (hl.dsp...). El formato viejo (movetoworkspacesilent)
// ya no existe, por eso el widget dejo de funcionar al migrar hyprland.conf
// a hyprland.lua.
//
// En modo Lua se usa el mismo mecanismo que ALT+TAB del hyprland.lua del
// usuario: tag "minimized" + special workspace "special:minimized". Asi el
// widget y el atajo de teclado comparten estado.
QtObject {
    id: root

    readonly property string minimizeTag: "minimized"
    readonly property string minimizeWorkspace: "special:minimized"
    readonly property int legacyWorkspace: 99

    function hasTag(client, tag) {
        if (!client || !client.tags) return false
        for (var i = 0; i < client.tags.length; i++) {
            if (client.tags[i] === tag) return true
        }
        return false
    }

    function isMinimized(client) {
        if (!client) return false
        if (client.workspace && client.workspace.name === root.minimizeWorkspace)
            return true
        if (root.hasTag(client, root.minimizeTag))
            return true
        // Compatibilidad con el dump workspace 99 de Hyprland sin Lua.
        if (!Hyprland.usingLua && client.workspace
                && client.workspace.id === root.legacyWorkspace)
            return true
        return false
    }

    function toggle(client) {
        if (!client || !client.address) return
        if (root.isMinimized(client)) root.restore(client)
        else root.minimize(client)
    }

    function minimize(client) {
        const addr = "address:" + client.address

        if (!Hyprland.usingLua) {
            Hyprland.dispatch("movetoworkspacesilent " + root.legacyWorkspace + "," + addr)
            return
        }

        // window.tag es un toggle: solo etiquetamos si aun no lo esta.
        if (!root.hasTag(client, root.minimizeTag)) {
            Hyprland.dispatch("hl.dsp.window.tag({ tag = \""
                + root.minimizeTag + "\", window = \"" + addr + "\" })")
        }
        Hyprland.dispatch("hl.dsp.window.move({ workspace = \""
            + root.minimizeWorkspace + "\", follow = false, window = \"" + addr + "\" })")
    }

    function restore(client) {
        const addr = "address:" + client.address

        if (!Hyprland.usingLua) {
            const ws = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
            Hyprland.dispatch("movetoworkspacesilent " + ws + "," + addr)
            return
        }

        // hl.get_active_workspace() lo resuelve Hyprland en el momento del
        // dispatch, sin depender de un workspace cacheado en QML.
        Hyprland.dispatch("hl.dsp.window.move({ workspace = hl.get_active_workspace(), window = \""
            + addr + "\" })")
        Hyprland.dispatch("hl.dsp.window.clear_tags({ window = \"" + addr + "\" })")
    }
}

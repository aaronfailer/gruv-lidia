pragma Singleton
import QtQuick

// Catalogo de simbolos del teclado en pantalla.
//
// Cada pagina tiene 4 filas de 15 teclas (60 simbolos), que es exactamente la
// grilla del panel. La fila inferior de modificadores no se toca. Los simbolos
// se inyectan como texto con wtype, asi que no dependen del layout activo.
//
// No intenta cubrir los ~150.000 caracteres de Unicode: son los simbolos
// utiles de escritura, organizados para llegar en un clic a la pagina que se
// necesita. Si un glifo no tiene cobertura en las fuentes del sistema se
// reemplaza por el equivalente mas cercano para no mostrar un cuadradito.
QtObject {
    readonly property var pages: [
        {
            label: "123",
            title: "Numeros y operadores",
            rows: [
                ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "+", "−", "×", "÷", "="],
                ["(", ")", "[", "]", "{", "}", "<", ">", "≤", "≥", "≠", "≈", "±", "∓", "√"],
                ["∑", "∏", "∫", "∬", "∂", "∆", "∇", "∞", "π", "µ", "°", "′", "″", "‰", "%"],
                ["¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹", "⁰", "⁺", "⁻", "⁼", "⁽", "⁾"]
            ]
        },
        {
            label: "#@",
            title: "Puntuacion y signos",
            rows: [
                ["!", "\"", "#", "$", "%", "&", "'", "(", ")", "*", "+", ",", "-", ".", "/"],
                [":", ";", "<", "=", ">", "?", "@", "[", "\\", "]", "^", "_", "`", "{", "|"],
                ["}", "~", "¡", "¿", "«", "»", "“", "”", "‘", "’", "‹", "›", "…", "–", "—"],
                ["•", "·", "§", "¶", "©", "®", "™", "†", "‡", "‽", "⁂", "⁎", "⁑", "№", "¬"]
            ]
        },
        {
            label: "½€",
            title: "Monedas, fracciones y medidas",
            rows: [
                ["€", "£", "¥", "¢", "₿", "₽", "₹", "₩", "₪", "₫", "₴", "₦", "₱", "₡", "₲"],
                ["₵", "₸", "₺", "₼", "₾", "¤", "½", "⅓", "⅔", "¼", "¾", "⅕", "⅖", "⅗", "⅘"],
                ["⅙", "⅚", "⅛", "⅜", "⅝", "⅞", "⅐", "⅑", "⅒", "↉", "⅟", "⁄", "％", "‰", "‱"],
                ["µ", "Ω", "Å", "℉", "℃", "ℓ", "℮", "㎜", "㎝", "㎞", "㎎", "㎏", "㎖", "㎗", "㎥"]
            ]
        },
        {
            label: "→★",
            title: "Flechas, formas y simbolos",
            rows: [
                ["←", "↑", "→", "↓", "↔", "↕", "⇐", "⇑", "⇒", "⇓", "⇔", "⇕", "↖", "↗", "↘"],
                ["↙", "↺", "↻", "⟲", "⟳", "↵", "⏎", "⎋", "⇥", "⇤", "⌫", "⌦", "⌘", "⌥", "⌃"],
                ["⇧", "⏻", "⏏", "⚠", "✓", "✗", "★", "☆", "♠", "♣", "♥", "♦", "♪", "♫", "☀"],
                ["☁", "☂", "☃", "☕", "⌂", "☎", "✉", "✂", "✎", "☑", "☐", "▪", "▫", "▲", "▼"]
            ]
        },
        {
            label: "●■",
            title: "Bloques, lineas y tecnico",
            rows: [
                ["●", "○", "◆", "◇", "■", "□", "▲", "▼", "◀", "▶", "◢", "◣", "◤", "◥", "◈"],
                ["─", "│", "┌", "┐", "└", "┘", "├", "┤", "┬", "┴", "┼", "═", "║", "╔", "╗"],
                ["╚", "╝", "╠", "╣", "╦", "╩", "╬", "▀", "▄", "█", "░", "▒", "▓", "▔", "▕"],
                ["⌐", "¬", "¦", "⌜", "⌝", "⌞", "⌟", "⌙", "№", "℅", "℆", "℡", "℠", "℁", "℀"]
            ]
        },
        {
            label: "áé",
            title: "Letras acentuadas y ligaduras",
            rows: [
                ["á", "à", "ä", "â", "ã", "å", "ā", "ă", "ą", "ç", "ć", "č", "ď", "đ", "é"],
                ["è", "ë", "ê", "ě", "ē", "ė", "ę", "ğ", "í", "ì", "ï", "î", "ī", "į", "ñ"],
                ["ń", "ň", "ó", "ò", "ö", "ô", "õ", "ø", "ő", "œ", "ŕ", "ř", "ś", "š", "ß"],
                ["ť", "ú", "ù", "ü", "û", "ů", "ű", "ý", "ÿ", "ź", "ž", "ż", "æ", "þ", "ð"]
            ]
        }
    ]

    function pageCount() {
        return pages.length
    }
}

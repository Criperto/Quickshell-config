// ─────────────────────────────────────────────────────────────────────────────
// emoji-picker.qml
//
// Selector de emojis para Quickshell + Hyprland/Wayland
//
// CONTROLES:
//   Flechas            Mover selección en la cuadrícula
//   Enter / Clic       Copiar emoji con wl-copy
//   Esc                Cerrar (o limpiar búsqueda si está activa)
//   Tab / Shift+Tab    Cambiar categoría
//
// ARCHIVOS DE DATOS:
//   ~/.config/quickshell/emoji_picker/recent.txt   — emojis recientes (auto)
//   ~/.config/quickshell/emoji_picker/keywords.txt — emoji|palabras clave (editable)
//
// ÍCONOS NECESARIOS en ~/.config/quickshell/icons/
//   clock.svg  smile.svg  leaf.svg  coffee.svg  activity.svg
//   car.svg    lightbulb.svg  hash.svg  flag.svg  search.svg
// ─────────────────────────────────────────────────────────────────────────────

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick.Effects

ShellRoot {
    id: shellRoot

    // ── Dimensiones ───────────────────────────────────────────────────────
    readonly property int    winSize:  420
    readonly property string lockFile: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) return runtimeDir + "/qs-emoji-picker.lock";
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/qs-emoji-picker-" + user + ".lock";
    }
    readonly property string winTitle: "qs-emoji-picker"

    // ── Rutas de datos ────────────────────────────────────────────────────
    readonly property string homeDir:      Quickshell.env("HOME")
    readonly property string dataDir:      homeDir + "/.config/quickshell/emoji_picker"
    readonly property string recentFile:   dataDir + "/recent.txt"
    readonly property string keywordsFile: dataDir + "/keywords.txt"

    // ── Estado ────────────────────────────────────────────────────────────
    property string searchText:     ""
    property int    activeCategory: 1
    property int    prevCategory:   1
    property int    slideDir:       1    // +1 → desde derecha, -1 → desde izquierda
    property var    recentEmojis:   []
    property string headerEmoji:    "😊"
    property var    currentEmojis:  []

    // ── Variantes de tono de piel ─────────────────────────────────────────
    readonly property var skinToneModifiers: ["🏻","🏼","🏽","🏾","🏿"]
    readonly property var skinToneSet: (function() {
        var s = {}
        var list = [
            
            "👋","🤚","🖐️","✋","🖖","👌","🤌","🤏","✌️","🤞","🤟","🤘","🤙","👈","👉",
            "👆","🖕","👇","☝️","👍","👎","✊","👊","🤛","🤜","👏","🙌","👐","🤲","🙏",
            "✍️","💅","🤳","💪","🦵","🦶","👂","🦻","👃","👶","🧒","👦","👧","🧑","👱",
            "👨","🧔","👩","🧓","👴","👵","👮","💂","🥷","👷","🤴","👸","🧙","🧚","🧛",
            "🧜","🧝","💆","💇","🚶","🧍","🧎","🏃","💃","🕺","🧖","🧗","🛀","🛌",
            "🏇","🏋️","🤸","🤾","🏌️","🏂","🏄","🚵","🤽","🧘","👫","👬","👭","💑",
            "💏","🤝","🤹","🏊","🚴","👳‍♀️","👷‍♂️","🙇‍♀️","👨‍🚀","🙆‍♂️","🏌️‍♂️","🫰","🧜‍♂️","🧎‍♀️","🕵️‍♀️",
            "🦹‍♀️","👨‍🦯‍➡️","👩‍🚒","🧑‍🚀","👨‍🌾","🏄‍♀️","🙅‍♀️","🧑‍🏫","🦹‍♂️","🧙‍♂️","🧑‍🎤","👨‍✈️","👨‍💼","👩‍🔧","🙎",
            "🤵‍♀️","👨‍💻","👩‍🦯‍➡️","🫃","🤹‍♂️","👨‍🏭","🚣‍♂️","🦸","🙇‍♂️","🙆‍♀️","🦸‍♀️","🚴‍♀️","🫵","🧑‍✈️","🙅‍♂️",
            "👨‍🎓","🤹‍♀️","🙍‍♀️","👨‍🏫","🧝‍♀️","👩‍🚀","👩‍🦼","🫱","🫸","👩‍🍳","👨‍🍳","🕵️","🚵‍♀️","💆‍♂️","👩‍🦽‍➡️",
            "👮‍♂️","👩‍🦽","🕵️‍♂️","🏃‍➡️","🏄‍♂️","🧑‍⚖️","🧑‍🦼","🤸‍♂️","🧝‍♂️","🧍‍♂️","🏌️‍♀️","🧎‍♂️","🧜‍♀️","🧑‍🦽‍➡️","🫷",
            "🫅","🏊‍♂️","🧑‍🤝‍🧑","👨‍⚕️","🏋️‍♀️","🧙‍♀️","🤷‍♀️","🤶","👰‍♂️","👰","🧑‍💻","👨‍🦼‍➡️","🤦‍♀️","🏃‍♀️‍➡️","👨‍🦽‍➡️",
            "🧑‍💼","🚶‍♂️","🧖‍♂️","👩‍🏫","👩‍🎨","👳‍♂️","💆‍♀️","🤽‍♀️","🚣","👷‍♀️","🏊‍♀️","🧑‍🚒","🧚‍♂️","🚶‍♀️‍➡️","🫳",
            "🧎‍♀️‍➡️","🚶‍♀️","👨‍🍼","🏋️‍♂️","🧕","🤵‍♂️","🫴","🤸‍♀️","👩‍💻","🙋‍♂️","🎅","👨‍🔬","💂‍♂️","🧍‍♀️","👩‍🍼",
            "👩‍✈️","🧑‍⚕️","🧑‍🎨","👮‍♀️","🤵","🤱","👨‍⚖️","🏃‍♂️","🙋","🤷‍♂️","🤰","👲","👩‍🦼‍➡️","🧗‍♂️","🦹",
            "🧖‍♀️","🙍‍♂️","🧎‍➡️","🙎‍♀️","🫶","🧑‍🔬","🙎‍♂️","🦸‍♂️","🫲","🧘‍♀️","💁","🧏","💁‍♂️","👩‍⚖️","👨‍🦯",
            "🧏‍♀️","⛹️‍♀️","🏃‍♀️","👨‍🦼","🧑‍🏭","🧑‍🦽","🧑‍🌾","🙇","🤾‍♂️","🧑‍🎄","👩‍🏭","🙆","👩‍🎤","🙋‍♀️","👰‍♀️",
            "🤷","👩‍🔬","👩‍🦯","🧑‍🔧","👩‍💼","💂‍♀️","🧑‍🦯‍➡️","👨‍🎤","👩‍⚕️","🧘‍♂️","⛹️‍♂️","👨‍🔧","👼","🚣‍♀️","🤾‍♀️",
            "👩‍🌾","👨‍🚒","🏃‍♂️‍➡️","💇‍♀️","💁‍♀️","🧑‍🍼","🧑‍🎓","💇‍♂️","🧗‍♀️","🫄","🤦","🚶‍♂️‍➡️","🚶‍➡️","🧛‍♀️","🕴️",
            "🤦‍♂️","🧏‍♂️","🧎‍♂️‍➡️","👳","👨‍🦽","🚴‍♂️","🙍","🤽‍♂️","🧛‍♂️","🚵‍♂️","🧑‍🦼‍➡️","👨‍🎨","🧑‍🍳","🙅","👩‍🎓",
            "⛹️","🧚‍♀️","🧑‍🦯",
            "👨‍❤️‍👨","👨‍❤️‍💋‍👨","👩‍❤️‍👨","👩‍❤️‍👩","👩‍❤️‍💋‍👨","👩‍❤️‍💋‍👩",
            "👨‍🦰","👨‍🦱","👨‍🦳","👨‍🦲",
            "👩‍🦰","👩‍🦱","👩‍🦳","👩‍🦲",
            "🧑‍🦰","🧑‍🦱","🧑‍🦳","🧑‍🦲",
            "👱‍♀️","👱‍♂️","🧔‍♀️","🧔‍♂️"
        
        ]
        for (var i = 0; i < list.length; i++) s[list[i]] = true
        return s
    })()
    property string variantPopupEmoji: ""
    property point  variantPopupPos:   Qt.point(0, 0)

    // Keywords cargadas desde archivo (se completa en onCompleted o tras lectura)
    property var loadedKeywords: []
    property bool keywordsLoaded: false

    readonly property var headerPool: [
        "😀","🎉","🦄","🌈","🔥","💫","🎊","🌸","✨","🎯",
        "🚀","💎","🦋","🌺","🎈","⭐","🎵","🌟","💥","🎮",
        "🐉","🌊","🍕","🎸","🤖","🦊","🌙","🍀","🎪","🦁"
    ]

    // ── Categorías ────────────────────────────────────────────────────────
    readonly property var categories: [
        { id: "recent",     labelKey: "emoji.categories.recent",     icon: "recent.svg"    },
        { id: "smileys",    labelKey: "emoji.categories.smileys",    icon: "smile.svg"     },
        { id: "animals",    labelKey: "emoji.categories.animals",    icon: "leaf.svg"      },
        { id: "food",       labelKey: "emoji.categories.food",       icon: "coffee.svg"    },
        { id: "activities", labelKey: "emoji.categories.activities", icon: "activity.svg"  },
        { id: "travel",     labelKey: "emoji.categories.travel",     icon: "car.svg"       },
        { id: "objects",    labelKey: "emoji.categories.objects",    icon: "lightbulb.svg" },
        { id: "symbols",    labelKey: "emoji.categories.symbols",    icon: "hash.svg"      },
        { id: "flags",      labelKey: "emoji.categories.flags",      icon: "flag.svg"      }
    ]

    // ── Emojis por categoría ──────────────────────────────────────────────
    readonly property var emojiByCategory: ({
        "smileys": [
            "😀","😃","😄","😁","😆","😅","🤣","😂","🙂","🙃","😉","😊","😇","🥰","😍",
            "🤩","😘","😗","😚","😙","🥲","😋","😛","😜","🤪","😝","🤑","🤗","🤭","🤫",
            "🤔","🤐","🤨","😐","😑","😶","😏","😒","🙄","😬","🤥","😌","😔","😪","🤤",
            "😴","😷","🤒","🤕","🤢","🤮","🤧","🥵","🥶","🥴","😵","🤯","🤠","🥳","🥸",
            "😎","🤓","🧐","😕","😟","🙁","☹️","😮","😯","😲","😳","🥺","😦","😧","😨",
            "😰","😥","😢","😭","😱","😖","😣","😞","😓","😩","😫","🥱","😤","😡","😠",
            "🤬","😈","👿","💀","☠️","💩","🤡","👹","👺","👻","👽","👾","🤖","😺","😸",
            "😹","😻","😼","😽","🙀","😿","😾","💋","💌","💘","💝","💖","💗","💓","💞",
            "💕","💟","💯","💢","💥","💫","💦","💨","💬","💭","💤","👋","🤚","🖐️","✋",
            "🖖","👌","🤌","🤏","✌️","🤞","🤟","🤘","🤙","👈","👉","👆","🖕","👇","☝️",
            "👍","👎","✊","👊","🤛","🤜","👏","🙌","👐","🤲","🤝","🙏","✍️","💅","🤳",
            "💪","🦾","🦿","🦵","🦶","👂","🦻","👃","🧠","👀","👅","👄","👶","🧒","👦",
            "👧","🧑","👱","👨","🧔","👩","🧓","👴","👵","👮","💂","🥷","👷","🤴","👸",
            "🧙","🧚","🧛","🧜","🧝","🧞","🧟","💆","💇","🚶","🧍","🧎","🏃","💃","🕺",
            "👯","🧖","🧗","🛀","🛌","👫","👬","👭","💑","💏","👨‍👩‍👦","👨‍👩‍👧","🗣️","👤","👥",
            "🫂","🫠","☺️","🫢","🫣","🫡","🫥","😶‍🌫️","😮‍💨","🫨","🙂‍↔️","🙂‍↕️","😵‍💫","🫤","🥹",
            "❤️‍🔥","❤️‍🩹","🩷","🩵","🩶","🕳️","👁️‍🗨️","🗨️","🗯️","🫱","🫲","🫳","🫴","🫷","🫸",
            "🫰","🫵","🫶","🫀","🫁","🦷","🦴","👁️","🫦","🧔‍♂️","🧔‍♀️","👨‍🦰","👨‍🦱","👨‍🦳","👨‍🦲",
            "👩‍🦰","🧑‍🦰","👩‍🦱","🧑‍🦱","👩‍🦳","🧑‍🦳","👩‍🦲","🧑‍🦲","👱‍♀️","👱‍♂️","🙍","🙍‍♂️","🙍‍♀️","🙎","🙎‍♂️",
            "🙎‍♀️","🙅","🙅‍♂️","🙅‍♀️","🙆","🙆‍♂️","🙆‍♀️","💁","💁‍♂️","💁‍♀️","🙋","🙋‍♂️","🙋‍♀️","🧏","🧏‍♂️",
            "🧏‍♀️","🙇","🙇‍♂️","🙇‍♀️","🤦","🤦‍♂️","🤦‍♀️","🤷","🤷‍♂️","🤷‍♀️","🧑‍⚕️","👨‍⚕️","👩‍⚕️","🧑‍🎓","👨‍🎓",
            "👩‍🎓","🧑‍🏫","👨‍🏫","👩‍🏫","🧑‍⚖️","👨‍⚖️","👩‍⚖️","🧑‍🌾","👨‍🌾","👩‍🌾","🧑‍🍳","👨‍🍳","👩‍🍳","🧑‍🔧","👨‍🔧",
            "👩‍🔧","🧑‍🏭","👨‍🏭","👩‍🏭","🧑‍💼","👨‍💼","👩‍💼","🧑‍🔬","👨‍🔬","👩‍🔬","🧑‍💻","👨‍💻","👩‍💻","🧑‍🎤","👨‍🎤",
            "👩‍🎤","🧑‍🎨","👨‍🎨","👩‍🎨","🧑‍✈️","👨‍✈️","👩‍✈️","🧑‍🚀","👨‍🚀","👩‍🚀","🧑‍🚒","👨‍🚒","👩‍🚒","👮‍♂️","👮‍♀️",
            "🕵️","🕵️‍♂️","🕵️‍♀️","💂‍♂️","💂‍♀️","👷‍♂️","👷‍♀️","🫅","👳","👳‍♂️","👳‍♀️","👲","🧕","🤵","🤵‍♂️",
            "🤵‍♀️","👰","👰‍♂️","👰‍♀️","🤰","🫃","🫄","🤱","👩‍🍼","👨‍🍼","🧑‍🍼","👼","🎅","🤶","🧑‍🎄",
            "🦸","🦸‍♂️","🦸‍♀️","🦹","🦹‍♂️","🦹‍♀️","🧙‍♂️","🧙‍♀️","🧚‍♂️","🧚‍♀️","🧛‍♂️","🧛‍♀️","🧜‍♂️","🧜‍♀️","🧝‍♂️",
            "🧝‍♀️","🧞‍♂️","🧞‍♀️","🧟‍♂️","🧟‍♀️","🧌","💆‍♂️","💆‍♀️","💇‍♂️","💇‍♀️","🚶‍♂️","🚶‍♀️","🚶‍➡️","🚶‍♀️‍➡️","🚶‍♂️‍➡️",
            "🧍‍♂️","🧍‍♀️","🧎‍♂️","🧎‍♀️","🧎‍➡️","🧎‍♀️‍➡️","🧎‍♂️‍➡️","🧑‍🦯","🧑‍🦯‍➡️","👨‍🦯","👨‍🦯‍➡️","👩‍🦯","👩‍🦯‍➡️","🧑‍🦼","🧑‍🦼‍➡️",
            "👨‍🦼","👨‍🦼‍➡️","👩‍🦼","👩‍🦼‍➡️","🧑‍🦽","🧑‍🦽‍➡️","👨‍🦽","👨‍🦽‍➡️","👩‍🦽","👩‍🦽‍➡️","🏃‍♂️","🏃‍♀️","🏃‍➡️","🏃‍♀️‍➡️","🏃‍♂️‍➡️",
            "🕴️","👯‍♂️","👯‍♀️","🧖‍♂️","🧖‍♀️","🧗‍♂️","🧗‍♀️","⛷️","🏌️‍♂️","🏌️‍♀️","🏄‍♂️","🏄‍♀️","🚣","🚣‍♂️","🚣‍♀️",
            "🏊‍♂️","🏊‍♀️","⛹️","⛹️‍♂️","⛹️‍♀️","🏋️‍♂️","🏋️‍♀️","🚴‍♂️","🚴‍♀️","🚵‍♂️","🚵‍♀️","🤸‍♂️","🤸‍♀️","🤼‍♂️","🤼‍♀️",
            "🤽‍♂️","🤽‍♀️","🤾‍♂️","🤾‍♀️","🤹‍♂️","🤹‍♀️","🧘‍♂️","🧘‍♀️","🧑‍🤝‍🧑","👩‍❤️‍💋‍👨","👨‍❤️‍💋‍👨","👩‍❤️‍💋‍👩","👩‍❤️‍👨","👨‍❤️‍👨","👩‍❤️‍👩",
            "👨‍👩‍👧‍👦","👨‍👩‍👦‍👦","👨‍👩‍👧‍👧","👨‍👨‍👦","👨‍👨‍👧","👨‍👨‍👧‍👦","👨‍👨‍👦‍👦","👨‍👨‍👧‍👧","👩‍👩‍👦","👩‍👩‍👧","👩‍👩‍👧‍👦","👩‍👩‍👦‍👦","👩‍👩‍👧‍👧","👨‍👦","👨‍👦‍👦",
            "👨‍👧","👨‍👧‍👦","👨‍👧‍👧","👩‍👦","👩‍👦‍👦","👩‍👧","👩‍👧‍👦","👩‍👧‍👧","👪","🧑‍🧑‍🧒","🧑‍🧑‍🧒‍🧒","🧑‍🧒","🧑‍🧒‍🧒","👣"
        ],
        "animals": [
            "🐶","🐾","🐱","🐭","🐹","🐰","🦊","🐻","🐼","🐨","🐯","🦁","🐮","🐷","🐽",
            "🐸","🐵","🙈","🙉","🙊","🐒","🐔","🐧","🐦","🐤","🐣","🐥","🦆","🦅","🦉",
            "🦇","🐺","🐗","🐴","🦄","🐝","🪱","🐛","🦋","🐌","🐞","🐜","🪲","🦟","🦗",
            "🕷️","🦂","🐢","🐍","🦎","🦖","🦕","🐙","🦑","🦐","🦞","🦀","🐡","🐠","🐟",
            "🐬","🐳","🐋","🦈","🦭","🐊","🐅","🐆","🦓","🦍","🦧","🦣","🐘","🦛","🦏",
            "🐪","🐫","🦒","🦘","🦬","🐃","🐂","🐄","🐎","🐖","🐏","🐑","🦙","🐐","🦌",
            "🐕","🐩","🦮","🐕‍🦺","🐈","🐈‍⬛","🐓","🦃","🦤","🦚","🦜","🦢","🦩","🕊️","🐇",
            "🦝","🦨","🦡","🦫","🦦","🦥","🐁","🐀","🐿️","🦔","🌵","🎄","🌲","🌳","🌴",
            "🪵","🌱","🌿","☘️","🍀","🎍","🎋","🍃","🍂","🍁","🍄","🐚","🪸","🪨","🌾",
            "💐","🌷","🌹","🥀","🪷","🌺","🌸","🌼","🌻","🌞","🌝","🌛","🌜","🌚","🌕",
            "🌖","🌗","🌘","🌑","🌒","🌓","🌔","🌙","🌟","⭐","☁️","⛅","🌤️",
            "🌧️","⛈️","🌩️","🌨️","❄️","☃️","⛄","🌬️","💧","🌊","🌈","☔","⚡","🌀",
            "🌪️","✨","☀️","🔥","🫎","🫏","🐻‍❄️","🪶","🪽","🐦‍⬛","🪿","🐦‍🔥","🐲","🐉","🪼",
            "🪳","🕸️","🪰","🦠","🏵️","🪻","🪴","🪹","🪺"
        ],
        "food": [
            "🍏","🍎","🍐","🍊","🍋","🍌","🍉","🍇","🍓","🫐","🍈","🍒","🍑","🥭","🍍",
            "🥥","🥝","🍅","🍆","🥑","🥦","🥬","🥒","🌶️","🫑","🧄","🧅","🥔","🍠","🫘",
            "🥐","🥯","🍞","🥖","🥨","🧀","🥚","🍳","🧈","🥞","🧇","🥓","🥩","🍗","🍖",
            "🌭","🍔","🍟","🍕","🫓","🥪","🥙","🧆","🌮","🌯","🫔","🥗","🥘","🫕","🥫",
            "🍝","🍜","🍲","🍛","🍣","🍱","🥟","🦪","🍤","🍙","🍚","🍘","🍥","🥮","🍢",
            "🧁","🍡","🍧","🍨","🍦","🥧","🍰","🎂","🍮","🍭","🍬","🍫","🍿","🍩","🍪",
            "🌰","🥜","🍯","🧃","🥤","🧋","☕","🫖","🍵","🧉","🍺","🍻","🥂","🍷","🫗",
            "🥃","🍸","🍹","🧊","🥛","🍼","🍶","🍾","🧂","🥄","🍴","🍽️","🥢","🍋‍🟩","🫒",
            "🥕","🌽","🫚","🫛","🍄‍🟫","🥣","🥠","🥡","🫙","🏺"
        ],
        "activities": [
            "⚽","🏀","🏈","⚾","🥎","🎾","🏐","🏉","🥏","🎱","🪀","🏓","🏸","🏒","🏑",
            "🥍","🏏","🪃","🥅","⛳","🪁","🎣","🤿","🎽","🎿","🛷","🥌","🎯","🏹","🥊",
            "🥋","🏋️","🤸","🤼","🤺","🏇","🤾","🏌️","🏂","🪂","🏄","🚵","🏊","🚴","🤽",
            "🧘","🎠","🎡","🎢","🎪","🤹","🎭","🩰","🎨","🎬","🎤","🎧","🎼","🎹","🪘",
            "🥁","🎷","🎺","🪗","🎸","🪕","🎻","🎲","♟️","🎳","🎮","🕹️","🎰","🧩",
            "♠️","♥️","♦️","♣️","🃏","🀄","🎴","🏆","🥇","🥈","🥉","🏅","🎖️","🎗️",
            "🎫","🎟️","🎃","🧨","🎎","⛸️","🪅"
        ],
        "travel": [
            "🚗","🚕","🚙","🚌","🚎","🏎️","🚓","🚑","🚒","🚐","🛻","🚚","🚛","🚜","🏍️",
            "🛵","🛺","🚲","🛴","🛹","🛼","🚏","⛽","🚨","🚥","🚦","🚧","⚓","🪝",
            "⛵","🚤","🛥️","🛳️","⛴️","🚢","✈️","🛩️","🛫","🛬","💺","🚁","🛰️","🚀",
            "🛸","🏗️","🌁","🏘️","🏚️","🏠","🏡","🏢","🏣","🏤","🏥","🏦","🏨","🏩","🏪",
            "🏫","🏬","🏭","🏯","🏰","💒","🗼","🗽","⛪","🕌","🛕","🕍","⛩️","🕋","⛲",
            "⛺","🏕️","🌋","🗻","🏔️","🏖️","🏜️","🏝️","🏞️","🌍","🗺️","🧭","🌐","🌅","🌄",
            "🌠","🎆","🎇","🌃","🌉","🌌","🗾","🛣️","🛤️","🌎","🌏","⛰️","🏟️","🏛️","🛖",
            "🏙️","🌆","🌇","♨️","🛝","💈","🚂","🚃","🚄","🚅","🚆","🚇","🚈","🚉","🚊",
            "🚝","🚞","🚋","🚍","🚔","🚖","🚘","🦽","🦼","🛢️","🛞","🛟","🛶","🚟","🚠",
            "🚡","🛎️","🕛","🕧","🕐","🕜","🕑","🕝","🕒","🕞","🕓","🕟","🕔","🕠","🕕",
            "🕡","🕖","🕢","🕗","🕣","🕘","🕤","🕙","🕥","🕚","🕦","🌡️","🪐","🌥️","🌦️",
            "🌫️","⛱️","☄️"
        ],
        "objects": [
            "⌚","📱","💻","⌨️","🖥️","🖨️","🖱️","🖲️","💽","💾","💿","📀","🧮","📷","📸",
            "📹","🎥","📽️","🎞️","📞","☎️","📟","📠","📺","📻","⏱️","⏲️","⏰","🕰️",
            "⌛","⏳","📡","🔋","🔌","💡","🔦","🕯️","🪔","🧱","🪟","🪞","🛋️","🪑","🚪",
            "🛏️","🧸","🪆","🖼️","🪣","🧴","🪥","🧹","🧺","🧻","🧼","🫧","🪒","🧽","🛒",
            "🧰","🪛","🔧","🔨","⚒️","🛠️","⛏️","🪚","🔩","🪤","🧲","🔫","💣","🔪","🗡️",
            "⚔️","🛡️","🪜","🧪","🧫","🧬","🔭","🔬","🩺","💊","💉","🩻","🩹","🩼","🔮",
            "🪄","🎩","📐","📏","🧵","🪡","🧶","🪢","👓","🕶️","🥽","🌂","☂️","👜","👝",
            "👟","👕","🎒","🧳","👒","🪖","⛑️","💄","💍","💎","🔔","📢","📣","🎵","🎶",
            "🎀","🎁","🎊","🎉","🎈","🧧","🎏","🎐","🎑","🪩","🪭","🧿","📿","🔑","📚",
            "💰","📝","🎓","📎","🥼","🦺","👔","👖","🧣","🧤","🧥","🧦","👗","👘","🥻",
            "🩱","🩲","🩳","👙","👚","👛","🛍️","🩴","👞","🥾","🥿","👠","👡","👢","🪮",
            "👑","🧢","📯","🔕","🎙️","🎚️","🎛️","🪇","🪈","📲","🪫","📼","🔍","🔎","🏮",
            "📔","📕","📖","📗","📘","📙","📓","📒","📃","📜","📄","📰","🗞️","📑","🔖",
            "🏷️","🪙","💴","💵","💶","💷","💸","💳","🧾","💹","✉️","📧","📨","📩","📤",
            "📥","📦","📫","📪","📬","📭","📮","🗳️","✏️","✒️","🖋️","🖊️","🖌️","🖍️","💼",
            "📁","📂","🗂️","📅","📆","🗒️","🗓️","📇","📈","📉","📊","📋","📌","📍","🖇️",
            "✂️","🗃️","🗄️","🗑️","🔒","🔓","🔏","🔐","🗝️","🪓","⚙️","🗜️","⚖️","🦯","🔗",
            "⛓️‍💥","⛓️","⚗️","🩸","🛗","🚽","🪠","🚿","🛁","🧷","🧯","🚬","⚰️","🪦","⚱️",
            "🪬","🗿","🪧","🪪"
        ],
        "symbols": [
            "❤️","🧡","💛","💚","💙","💜","🖤","🤍","🤎","💔","❣️",
            "🚫","⛔","📵","🔞","❌","⭕","🛑","🔴","🟠","🟡",
            "🟢","🔵","🟣","⚫","⚪","🟤","🔶","🔷","🔸","🔹","🔺","🔻","💠","🔘","🔳",
            "🔲","▪️","▫️","◾","◽","◼️","◻️","🟥","🟧","🟨","🟩","🟦","🟪","⬛","⬜",
            "🟫","♻️","🔱","📛","🔰","✅","☑️","✔️","❎","❓","❔","❕","❗","‼️","⁉️",
            "🔅","🔆","〽️","⚠️","🚸","♈","♉","♊","♋","♌","♍","♎","♏","♐","♑",
            "♒","♓","⛎","🔯","⚛️","☢️","☣️","🈶","🈚","🈸","🈺","🈷️","✴️","🆚","💮",
            "🉐","㊙️","㊗️","🈴","🈵","🈹","🈲","🅰️","🅱️","🆎","🆑","🅾️","🆘","🆔","🆕",
            "🆖","🆗","🆙","🎦","🆓","▶️","⏸️","⏹️","⏺️","⏭️","⏮️","⏩","⏪","⏫","⏬",
            "◀️","🔼","🔽","➡️","⬅️","⬆️","⬇️","↗️","↘️","↙️","↖️","↕️","↔️","↪️","↩️",
            "⤴️","⤵️","🔀","🔁","🔂","🔃","🔄","✖️","➕","➖","➗","💲","💱","™️","©️",
            "®️","〰️","➰","➿","🔚","🔙","🔛","🔜","🔝","🛐","⚜️","⚧️","♾️","🔈","🔉",
            "🔊","🔇","🏧","🚮","🚰","♿","🚹","🚺","🚻","🚼","🚾","🛂","🛃","🛄","🛅",
            "🚳","🚭","🚯","🚱","🚷","🕉️","✡️","☸️","☯️","✝️","☦️","☪️","☮️","🕎","🪯",
            "⏯️","⏏️","📶","🛜","📳","📴","♀️","♂️","🟰","⚕️","✳️","❇️",
            "#️⃣","*️⃣","0️⃣","1️⃣","2️⃣","3️⃣","4️⃣","5️⃣","6️⃣","7️⃣","8️⃣","9️⃣",
            "ℹ","Ⓜ","🅿","🆒","🈁","🈂","🈯","🈳","🉑","🔟","🔠","🔡","🔢","🔣","🔤"
        ],
        "flags": [
            "🏳️","🏴","🏴‍☠️","🚩","🏁","🎌","🏳️‍🌈","🏳️‍⚧️","🇺🇳","🇦🇷","🇧🇷","🇨🇱","🇺🇾","🇵🇾","🇧🇴",
            "🇵🇪","🇪🇨","🇨🇴","🇻🇪","🇬🇾","🇺🇸","🇬🇧","🇪🇸","🇫🇷","🇩🇪","🇮🇹","🇯🇵","🇨🇳","🇷🇺","🇮🇳",
            "🇦🇺","🇨🇦","🇲🇽","🇰🇷","🇿🇦","🇸🇦","🇹🇷","🇮🇷","🇮🇩","🇵🇭","🇳🇬","🇵🇰","🇧🇩","🇻🇳","🇹🇭",
            "🇲🇾","🇳🇱","🇧🇪","🇸🇪","🇳🇴","🇩🇰","🇫🇮","🇦🇹","🇨🇭","🇵🇹","🇬🇷","🇵🇱","🇨🇿","🇭🇺","🇷🇴",
            "🇦🇫","🇦🇱","🇩🇿","🇦🇴","🇦🇲","🇦🇿","🇧🇭","🇧🇧","🇧🇾","🇧🇿","🇧🇯","🇧🇹","🇧🇼","🇧🇫","🇧🇮",
            "🇨🇻","🇰🇭","🇨🇲","🇨🇫","🇹🇩","🇨🇩","🇨🇬","🇨🇷","🇭🇷","🇨🇺","🇨🇾","🇩🇯","🇩🇲","🇩🇴","🇪🇬",
            "🇸🇻","🇬🇶","🇪🇷","🇪🇪","🇸🇿","🇪🇹","🇫🇯","🇬🇦","🇬🇲","🇬🇪","🇬🇭","🇬🇩","🇬🇹","🇬🇳","🇬🇼",
            "🇭🇹","🇭🇳","🇮🇸","🇮🇶","🇮🇪","🇮🇱","🇯🇲","🇯🇴","🇰🇿","🇰🇪","🇰🇮","🇽🇰","🇰🇼","🇰🇬","🇱🇦",
            "🇱🇻","🇱🇧","🇱🇸","🇱🇷","🇱🇾","🇱🇮","🇱🇹","🇱🇺","🇲🇬","🇲🇼","🇲🇻","🇲🇱","🇲🇹","🇲🇭","🇲🇷",
            "🇲🇺","🇫🇲","🇲🇩","🇲🇨","🇲🇳","🇲🇪","🇲🇦","🇲🇿","🇲🇲","🇳🇦","🇳🇷","🇳🇵","🇳🇿","🇳🇮","🇳🇪",
            "🇳🇺","🇳🇫","🇰🇵","🇲🇰","🇴🇲","🇵🇼","🇵🇸","🇵🇦","🇵🇬","🇵🇷","🇶🇦","🇷🇼","🇰🇳","🇱🇨","🇻🇨",
            "🇼🇸","🇸🇲","🇸🇹","🇸🇳","🇷🇸","🇸🇨","🇸🇱","🇸🇬","🇸🇰","🇸🇮","🇸🇧","🇸🇴","🇸🇸","🇱🇰","🇸🇩",
            "🇸🇷","🇸🇾","🇹🇼","🇹🇯","🇹🇿","🇹🇱","🇹🇬","🇹🇳","🇹🇲","🇹🇻","🇺🇬","🇺🇦","🇦🇪","🏴󠁧󠁢󠁥󠁮󠁧󠁿","🏴󠁧󠁢󠁳󠁣󠁴󠁿",
            "🏴󠁧󠁢󠁷󠁬󠁳󠁿","🇺🇿","🇻🇺","🇻🇦","🇾🇪","🇿🇲","🇿🇼","🇦🇨","🇦🇩","🇦🇬","🇦🇮","🇦🇶","🇦🇸","🇦🇼","🇦🇽",
            "🇧🇦","🇧🇬","🇧🇱","🇧🇲","🇧🇳","🇧🇶","🇧🇸","🇧🇻","🇨🇨","🇨🇮","🇨🇰","🇨🇵","🇨🇼","🇨🇽","🇩🇬",
            "🇪🇦","🇪🇭","🇪🇺","🇫🇰","🇫🇴","🇬🇫","🇬🇬","🇬🇮","🇬🇱","🇬🇵","🇬🇸","🇬🇺","🇭🇰","🇭🇲","🇮🇨",
            "🇮🇲","🇮🇴","🇯🇪","🇰🇲","🇰🇾","🇲🇫","🇲🇴","🇲🇵","🇲🇶","🇲🇸","🇳🇨","🇵🇫","🇵🇲","🇵🇳","🇷🇪",
            "🇸🇭","🇸🇯","🇸🇽","🇹🇦","🇹🇨","🇹🇫","🇹🇰","🇹🇴","🇹🇹","🇺🇲","🇻🇬","🇻🇮","🇼🇫","🇾🇹"
        ]
    })

    // ── Keywords por defecto (usadas si keywords.txt no existe) ───────────
    readonly property var defaultKeywords: [
        {e:"😀",k:"feliz happy sonrisa smile cara face alegre"}
    ]

    // LOGICA DE VENTANA: lock + toggle/move (zombie-aware).
    //   1. PID vivo + ventana en WS activo → SIGTERM (toggle off).
    //   2. PID vivo + ventana en otro WS → move + focus al WS activo.
    //   3. PID vivo sin ventana → zombie: kill, escribir nuevo PID, "new".
    //   4. PID muerto / sin lock → escribir PID, "new".
    Process {
        id: lockCheck
        command: ["/bin/sh", "-c",
            "L='" + lockFile + "'; " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
            "&& kill -0 \"$PID\" 2>/dev/null && grep -q 'emoji-picker' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
            "  WIN=$(hyprctl clients -j 2>/dev/null | jq -r --arg P \"$PID\" " +
            "    '.[] | select(.pid == ($P|tonumber)) | \"\\(.address) \\(.workspace.id)\"' | head -1); " +
            "  if [ -z \"$WIN\" ]; then " +
            "    kill -TERM \"$PID\" 2>/dev/null; sleep 0.1; " +
            "    echo \"$PPID\" > \"$L\"; echo new; " +
            "  else " +
            "    WA=$(echo \"$WIN\" | awk '{print $1}'); " +
            "    WW=$(echo \"$WIN\" | awk '{print $2}'); " +
            "    AW=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id'); " +
            "    if [ \"$WW\" = \"$AW\" ]; then kill -TERM \"$PID\"; " +
            "    else hyprctl dispatch \"hl.dsp.window.move({workspace=$AW,window=\\\"address:$WA\\\"})\" >/dev/null; " +
            "      hyprctl dispatch \"hl.dsp.focus({window=\\\"address:$WA\\\"})\" >/dev/null; fi; " +
            "    echo exists; " +
            "  fi; " +
            "else echo \"$PPID\" > \"$L\"; echo new; fi"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const t = line.trim()
                if (t === "exists") Qt.quit()
                else if (t === "new") win.visible = true
            }
        }
    }

    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f '" + lockFile + "'"]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    Connections {
        target: Quickshell
        function onLastWindowClosed() {
            lockRemove.running = true
        }
    }

    Component.onDestruction: {
        Quickshell.execDetached(["rm", "-f", lockFile])
    }

    // LOGICA DE VENTANA: aplicar alwaysontop + center tras mapeo.
    Timer {
        id: applyTimer
        interval: 100; repeat: true; running: false
        property int tries: 0
        onTriggered: {
            tries++
            var tl = (Hyprland.toplevels?.values ?? []).find(t => t.title === shellRoot.winTitle)
            if (tl) {
                var addr = "address:" + tl.address
                Hyprland.dispatch("hl.dsp.window.alwaysontop({window=\"" + addr + "\"})")
                var mon = Hyprland.focusedMonitor
                if (mon) {
                    var scale = (mon.scale && mon.scale > 0) ? mon.scale : 1.0
                    var logW  = mon.width / scale
                    var logH  = mon.height / scale
                    var cx    = Math.round((logW - shellRoot.winSize) / 2) + mon.x
                    var cy    = Math.round((logH - shellRoot.winSize) / 2) + mon.y
                    Hyprland.dispatch("hl.dsp.window.move({x=" + cx + ",y=" + cy + ",window=\"" + addr + "\"})")
                }
                running = false
            } else if (tries >= 10) {
                running = false
            }
        }
    }

    // ── Persistencia: leer recientes ──────────────────────────────────────
    Process {
        id: readRecentProc
        property var parsed: []
        command: ["/bin/sh", "-c",
            "mkdir -p '" + dataDir.replace(/'/g,"'\\''") + "' && " +
            "cat '" + recentFile.replace(/'/g,"'\\''") + "' 2>/dev/null || true"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var s = line.trim()
                if (s !== "") readRecentProc.parsed.push(s)
            }
        }
        onRunningChanged: {
            if (!running) {
                recentEmojis = readRecentProc.parsed.slice()
                readKeywordsProc.running = true
            }
        }
    }

    // ── Persistencia: leer keywords ───────────────────────────────────────
    // Formato de keywords.txt: una línea por emoji → "😀|palabra1 palabra2"
    Process {
        id: readKeywordsProc
        property var parsed:   []
        property bool hadLines: false
        command: ["/bin/sh", "-c",
            "cat '" + keywordsFile.replace(/'/g,"'\\''") + "' 2>/dev/null || true"]
        running: false
        stdout: SplitParser {
            onRead: line => {
                var s = line.trim()
                if (s === "" || s.startsWith("#")) return
                readKeywordsProc.hadLines = true
                var idx = s.indexOf("|")
                if (idx > 0) {
                    readKeywordsProc.parsed.push({
                        e: s.substring(0, idx),
                        k: s.substring(idx + 1)
                    })
                }
            }
        }
        onRunningChanged: {
            if (!running) {
                if (readKeywordsProc.hadLines) {
                    loadedKeywords = readKeywordsProc.parsed.slice()
                } else {
                    // Archivo no existe → usar defaults y escribirlo
                    loadedKeywords = defaultKeywords.slice()
                    writeDefaultKeywordsProc.running = true
                }
                keywordsLoaded = true
                updateEmojis()
            }
        }
    }

    // ── Persistencia: escribir keywords por defecto ───────────────────────
    Process {
        id: writeDefaultKeywordsProc
        property string cmd: {
            var lines = "# Formato: emoji|palabra1 palabra2 ...\n"
            for (var i = 0; i < defaultKeywords.length; i++)
                lines += defaultKeywords[i].e + "|" + defaultKeywords[i].k + "\n"
            return "mkdir -p '" + dataDir.replace(/'/g,"'\\''") + "' && " +
                   "printf '%s' " + "'" + lines.replace(/'/g,"'\\''") + "'" +
                   " > '" + keywordsFile.replace(/'/g,"'\\''") + "'"
        }
        command: ["/bin/sh", "-c", cmd]
        running: false
    }

    // ── Persistencia: guardar recientes ───────────────────────────────────
    Process {
        id: saveRecentProc
        property string saveCmd: ""
        command: ["/bin/sh", "-c", saveCmd]
        running: false
    }

    function saveRecents() {
        if (saveRecentProc.running) return
        var cmd = "mkdir -p '" + dataDir.replace(/'/g,"'\\''") + "' && { "
        for (var i = 0; i < recentEmojis.length; i++)
            cmd += "printf '%s\\n' '" + recentEmojis[i].replace(/'/g,"'\\''") + "'; "
        cmd += "} > '" + recentFile.replace(/'/g,"'\\''") + "'"
        saveRecentProc.saveCmd = cmd
        saveRecentProc.running = true
    }

    // ── Proceso wl-copy ───────────────────────────────────────────────────
    Process {
        id: copyProc
        running: false
    }

    // ── Lógica: copiar emoji ──────────────────────────────────────────────
    // Si copyProc estaba corriendo, primero stop síncrono; luego defer el
    // restart con Qt.callLater pa que el evento running=false se procese
    // antes de mutar command y reiniciar (evita race con argv del proc viejo).
    function copyEmoji(emoji) {
        var arr = [emoji]
        for (var i = 0; i < recentEmojis.length && arr.length < 32; i++) {
            if (recentEmojis[i] !== emoji) arr.push(recentEmojis[i])
        }
        recentEmojis = arr
        saveRecents()

        // wl-copy lee de stdin si no se le pasa argumento; usamos arg posicional
        // pa que sh no re-parsee el emoji aunque tenga shell metachars.
        var startCopy = function() {
            copyProc.command = ["wl-copy", "--", emoji]
            copyProc.running = true
        }
        if (copyProc.running) {
            copyProc.running = false
            Qt.callLater(startCopy)
        } else {
            startCopy()
        }
    }

    // ── Lógica: actualizar lista visible ──────────────────────────────────
    function updateEmojis() {
        var q = searchText.trim().toLowerCase()
        if (q !== "") {
            var results = []
            var seen    = {}
            var kws = keywordsLoaded ? loadedKeywords : defaultKeywords
            for (var i = 0; i < kws.length; i++) {
                var entry = kws[i]
                if (entry.k.toLowerCase().indexOf(q) !== -1) {
                    if (!seen[entry.e]) { results.push(entry.e); seen[entry.e] = true }
                }
            }
            if (results.length === 0) {
                var catKeys = ["smileys","animals","food","activities","travel","objects","symbols","flags"]
                for (var ck = 0; ck < catKeys.length; ck++) {
                    var arr2 = emojiByCategory[catKeys[ck]] || []
                    for (var ai = 0; ai < arr2.length; ai++) results.push(arr2[ai])
                }
            }
            currentEmojis = results
            return
        }
        var cat = categories[activeCategory]
        if (cat.id === "recent") {
            currentEmojis = recentEmojis.length > 0 ? recentEmojis.slice() : []
            return
        }
        currentEmojis = (emojiByCategory[cat.id] || []).slice()
    }

    onSearchTextChanged:     { updateEmojis(); emojiGrid.currentIndex = 0 }
    onActiveCategoryChanged: {
        slideDir     = activeCategory > prevCategory ? 1 : -1
        prevCategory = activeCategory
        updateEmojis()
        emojiGrid.currentIndex = 0
        gridAnim.restart()
    }
    onRecentEmojisChanged:   { if (categories[activeCategory].id === "recent") updateEmojis() }

    Component.onCompleted: {
        headerEmoji = headerPool[Math.floor(Math.random() * headerPool.length)]
        // updateEmojis() se llama cuando keywordsLoaded = true
    }

    function applySkinTone(emoji, mod) {
        var s = emoji.replace(/\uFE0F/g, "").replace(/[\uD83C][\uDFFB-\uDFFF]/g, "");
        var parts = s.split("\u200D");
        var res = [];
        for (var i = 0; i < parts.length; i++) {
            var p = parts[i];
            if (p.length === 0) continue;
            var cp = p.codePointAt(0);
            if (i === 0 || cp === 0x1F468 || cp === 0x1F469 || cp === 0x1F9D1) {
                var b = String.fromCodePoint(cp);
                res.push(b + mod + p.slice(b.length));
            } else {
                res.push(p);
            }
        }
        return res.join("\u200D");
    }

    // ── Ventana: FloatingWindow XDG flotante ──────────────────────────────
    FloatingWindow {
        id: win
        title:          shellRoot.winTitle
        implicitWidth:  shellRoot.winSize
        implicitHeight: shellRoot.winSize
        minimumSize:    Qt.size(247, 255)
        color:          "transparent"
        visible:        false

        property bool _wasShown: false

        onVisibleChanged: {
            if (visible) {
                _wasShown = true
                applyTimer.tries = 0
                applyTimer.running = true
            } else if (_wasShown) {
                lockRemove.running = true
            }
        }

        onClosed: {
            if (_wasShown) lockRemove.running = true
        }

        Component.onDestruction: {
            if (_wasShown) lockRemove.running = true
        }

        // ── Card root (fill window) ──────────────────────────────────────
        Item {
            id: pickerCard
            anchors.fill: parent
            focus: true

            // LOGICA DE VENTANA: Escape cierra (borra lockfile + Qt.quit).
            Keys.onEscapePressed: lockRemove.running = true

            Component.onCompleted: Qt.callLater(function() { searchField.forceActiveFocus() })

            // ── Contenido principal (se desenfoca cuando el popup está abierto) ──
            Item {
                id: pickerContent
                anchors.fill: parent

                layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
                    blur: variantPopupEmoji !== "" ? 1.0 : 0.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                    Behavior on blur {
                        enabled: Theme.animationsEnabled
                        
                        NumberAnimation { duration: 220; easing.type: Easing.InOutQuad }
                    }
                }

             // Fondo igual al wallpaper-picker
             Rectangle {
                 anchors.fill: parent
                 radius: 0
                 color: Qt.hsva(
                     Theme.surface.hsvHue,
                     Math.min(1, Theme.surface.hsvSaturation),
                     Math.min(1, Theme.surface.hsvValue + 0.06),
                     GamemodeService.gamemodeActive ? 1.0 : Theme.panelOpacity)
                 layer.enabled: true
                 layer.effect: MultiEffect {
                     shadowEnabled:          true
                     shadowColor:            "#B0000000"
                     shadowBlur:             0.7
                     shadowVerticalOffset:   10
                     shadowHorizontalOffset: 0
                 }
             }

            ColumnLayout {
                anchors {
                    fill:        parent
                    leftMargin:  12
                    rightMargin: 12
                    bottomMargin: 12
                    topMargin:   12
                }
                spacing: 8

                // ── Header ────────────────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        font.family: Theme.fontFamilyDisplay
                        text:           headerEmoji
                        font.pixelSize: 22
                    }

                    Text {
                        text:  I18n.t("emoji.title")
                        color: Theme.text
                        font { pixelSize: 15; bold: true; family: Theme.fontFamily }
                    }

                    // ── Campo de búsqueda ─────────────────────────────────
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight:   30
                        radius:           8
                        color: Qt.hsva(
                            Theme.surface.hsvHue,
                            Math.min(1, Theme.surface.hsvSaturation),
                            Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                        border.color: searchField.activeFocus
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation,
                                      Theme.accent.hsvValue, 0.55)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                      Theme.text.hsvValue, 0.10)
                        border.width: 1
                        Behavior on border.color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 120 } }

                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                            spacing: 6

                            Image {
                                width: 13; height: 13
                                source:     Theme.iconsPath + "search.svg"
                                sourceSize: Qt.size(13, 13)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization:      1.0
                                    colorizationColor: Theme.muted
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                implicitHeight:   18

                                Text {
                                    visible: !searchField.activeFocus && searchField.text === ""
                                    text:    I18n.t("emoji.search_placeholder")
                                    color:   Theme.muted
                                    font   { pixelSize: 12; family: Theme.fontFamily }
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                TextInput {
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                sharedContextMenu.open(parent)
                                            }
                                        }
                                    }
                                    id:    searchField
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text
                                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                    selectedTextColor: Theme.text
                                    selectByMouse: true
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    clip: true
                                    onTextChanged: searchText = text

                                    Keys.onEscapePressed: {
                                        if (text !== "") {
                                            text = ""
                                        } else {
                                            lockRemove.running = true
                                        }
                                    }
                                    Keys.onUpPressed: {
                                        emojiGrid.forceActiveFocus()
                                        emojiGrid.moveCurrentIndexUp()
                                    }
                                    Keys.onDownPressed: {
                                        emojiGrid.forceActiveFocus()
                                        emojiGrid.moveCurrentIndexDown()
                                    }
                                    Keys.onReturnPressed: {
                                        emojiGrid.forceActiveFocus()
                                        if (emojiGrid.currentIndex >= 0 && emojiGrid.currentIndex < emojiGrid.count) {
                                            copyEmoji(currentEmojis[emojiGrid.currentIndex])
                                            lockRemove.running = true
                                        }
                                    }

                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 3
                                            radius: 1.5
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                visible: searchText !== ""
                                width:   16; height: 16; radius: 8
                                color: clearHov.containsMouse
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                              Theme.text.hsvValue, 0.15)
                                    : "transparent"

                                HoverHandler { id: clearHov }

                                Text {
                                    font.family: Theme.fontFamily
                                    anchors.centerIn: parent
                                    text:  "✕"
                                    color: Theme.muted
                                    font.pixelSize: 10
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape:  Qt.PointingHandCursor
                                    onClicked:    { searchText = ""; searchField.text = "" }
                                }
                            }
                        }
                    }
                }

                // ── Barra de categorías ───────────────────────────────────
                Item {
                    Layout.fillWidth: true
                    implicitHeight:   38
                    clip:             true

                    // Pill deslizante para la categoría activa
                    Rectangle {
                        id: catPill
                        readonly property real btnWidth: Math.floor(
                            (catRow.width - catRow.spacing * (categories.length - 1))
                            / categories.length)
                        y:      2
                        x:      activeCategory * (btnWidth + catRow.spacing)
                        width:  btnWidth
                        height: 34
                        radius: 8
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation,
                                       Theme.accent.hsvValue, 0.22)
                        Behavior on x {
                            enabled: Theme.animationsEnabled
                             NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    }

                    Row {
                        id:      catRow
                        width:   parent.width
                        height:  parent.height
                        spacing: 3

                        Repeater {
                            model: categories

                            delegate: Rectangle {
                                required property var modelData
                                required property int index

                                readonly property bool isActive: activeCategory === index

                                width:  Math.floor(
                                            (catRow.width - catRow.spacing * (categories.length - 1))
                                            / categories.length)
                                height: 34
                                radius: 8

                                color: catHov.containsMouse
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                              Theme.text.hsvValue, 0.08)
                                    : "transparent"
                                Behavior on color {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 120 } }

                                HoverHandler { id: catHov }

                                Rectangle {
                                    visible: isActive
                                    anchors {
                                        bottom:           parent.bottom
                                        horizontalCenter: parent.horizontalCenter
                                        bottomMargin:     3
                                    }
                                    width: 14; height: 2; radius: 1
                                    color: Theme.accent
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width:  17; height: 17
                                    source:     Theme.iconsPath + modelData.icon
                                    sourceSize: Qt.size(17, 17)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization:      1.0
                                        colorizationColor: isActive ? Theme.accent : Theme.muted
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape:  Qt.PointingHandCursor
                                    onClicked: {
                                        activeCategory   = index
                                        searchText       = ""
                                        searchField.text = ""
                                        emojiGrid.currentIndex = 0
                                        emojiGrid.forceActiveFocus()
                                    }
                                }
                            }
                        }
                    }
                }

                // ── Cuadrícula de emojis ──────────────────────────────────
                Item {
                    Layout.fillWidth:  true
                    Layout.fillHeight: true
                    clip:              true

                    // Bloquea la rueda del mouse mientras el selector de variantes está abierto
                    WheelHandler {
                        enabled:          variantPopupEmoji !== ""
                        acceptedDevices:  PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => event.accepted = true
                    }

                GridView {
                    id:           emojiGrid
                    anchors.fill: parent
                    clip:         false
                    cellWidth:    44
                    cellHeight:   44
                    model:        currentEmojis
                    focus:        true
                    interactive:  variantPopupEmoji === ""   // bloquea flick/drag táctil

                    transform: Translate { id: gridTranslate; x: 0 }

                    NumberAnimation {
                        id:       gridAnim
                        target:   gridTranslate
                        property: "x"
                        from:     slideDir * winSize
                        to:       0
                        duration: 220
                        easing.type: Easing.OutCubic
                    }

                    // ScrollBar de QtQuick.Controls (fix del error original)
        ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        visible: !Theme.hideScrollbars
                        width:  4
                    }

                    // Estado vacío
                    Text {
                        visible:          emojiGrid.count === 0
                        anchors.centerIn: parent
                        text: activeCategory === 0 && searchText === ""
                            ? I18n.t("emoji.empty.no_recents")
                            : searchText !== ""
                              ? I18n.t("emoji.empty.no_results").replace("%1", searchText)
                              : ""
                        color:   Theme.muted
                        opacity: 0.7
                        font { pixelSize: 12; family: Theme.fontFamily }
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode:            Text.WordWrap
                        width:               parent.width - 32
                    }

                    // ── Navegación con teclado ────────────────────────────
                    Keys.onUpPressed:    moveCurrentIndexUp()
                    Keys.onDownPressed:  moveCurrentIndexDown()
                    Keys.onLeftPressed:  moveCurrentIndexLeft()
                    Keys.onRightPressed: moveCurrentIndexRight()
                    Keys.onReturnPressed: {
                        if (currentIndex >= 0 && currentIndex < count) {
                            copyEmoji(currentEmojis[currentIndex])
                            lockRemove.running = true
                        }
                    }
                    Keys.onEscapePressed: lockRemove.running = true

                    Keys.onTabPressed: {
                        activeCategory = (activeCategory + 1) % categories.length
                    }
                    Keys.onBacktabPressed: {
                        activeCategory = (activeCategory - 1 + categories.length) % categories.length
                    }

                    delegate: Rectangle {
                        required property string modelData
                        required property int     index

                        width:  emojiGrid.cellWidth
                        height: emojiGrid.cellHeight
                        radius: 8

                        color: emojiGrid.currentIndex === index
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation,
                                      Theme.accent.hsvValue, 0.28)
                            : cellHov.containsMouse
                              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                        Theme.text.hsvValue, 0.10)
                              : "transparent"
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 80 } }

                        HoverHandler { id: cellHov }

                        Text {
                            font.family: Theme.fontFamilyDisplay
                            anchors.centerIn: parent
                            text:             modelData
                            font.pixelSize:   22
                        }

                        Rectangle {
                            id:           copyFlash
                            anchors.fill: parent
                            radius:       8
                            color:        Theme.accent
                            opacity:      0
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            pressAndHoldInterval: 500
                            property bool longPressed: false

                            onPressed:      longPressed = false
                            onPressAndHold: {
                                longPressed = true
                                emojiGrid.currentIndex = index
                                if (skinToneSet[modelData]) {
                                    var pos = mapToItem(pickerCard, width / 2, 0)
                                    variantPopupEmoji = modelData
                                    variantPopupPos   = pos
                                }
                            }
                            onClicked: mouse => {
                                if (longPressed) return
                                if (variantPopupEmoji !== "") {
                                    variantPopupEmoji = ""
                                    return
                                }
                                emojiGrid.currentIndex = index
                                copyEmoji(modelData)
                                flashAnim.restart()
                                if (!(mouse.modifiers & Qt.ShiftModifier))
                                    lockRemove.running = true
                            }
                        }

                        SequentialAnimation {
                            id: flashAnim
                            NumberAnimation {
                                target:   copyFlash
                                property: "opacity"
                                to:       0.35
                                duration: 60
                            }
                            NumberAnimation {
                                target:   copyFlash
                                property: "opacity"
                                to:       0
                                duration: 180
                            }
                        }
                    }
                }
                } // cierre Item clip (grid)
            }

            } // cierre pickerContent

            // ── Dismiss: cierra popup al clickar fuera ────────────────────
            MouseArea {
                anchors.fill: parent
                visible:      variantPopupEmoji !== ""
                z:            99
                onClicked:    variantPopupEmoji = ""
            }

            // ── Popup de variantes de tono de piel ───────────────────────
            Rectangle {
                id:      variantPopup
                // Visible mientras la animación de cierre todavía corre
                visible: scaleVal > 0
                z:       100
                opacity: scaleVal

                // ── Propiedades de animación ──────────────────────────────
                property real   scaleVal:    0
                // Copia del emoji que se mantiene durante la animación de cierre,
                // evita que los Text queden en blanco antes de que acabe el fade.
                property string cachedEmoji: ""

                // Observa el emoji seleccionado para disparar abre/cierra
                property bool isOpen: variantPopupEmoji !== ""
                onIsOpenChanged: {
                    if (isOpen) {
                        cachedEmoji = variantPopupEmoji   // capturar antes de abrir
                        scaleVal = 0                      // reset antes de abrir
                        popupOpenAnim.restart()
                    } else {
                        popupCloseAnim.restart()
                    }
                }

                // Apertura: elástico desde el emoji
                NumberAnimation {
                    id: popupOpenAnim
                    target:   variantPopup
                    property: "scaleVal"
                    from: 0; to: 1
                    duration: 500
                    easing.type:      Easing.OutElastic
                    easing.overshoot: 1.05
                }

                // Cierre: contracción rápida con InBack
                NumberAnimation {
                    id: popupCloseAnim
                    target:   variantPopup
                    property: "scaleVal"
                    from: 1; to: 0
                    duration: 210
                    easing.type:      Easing.InBack
                    easing.overshoot: 1.8
                }

                // El popup crece desde el borde que toca al emoji
                // Si aparece SOBRE el emoji → origin en la parte inferior
                // Si aparece DEBAJO        → origin en la parte superior
                transform: Scale {
                    xScale: variantPopup.scaleVal
                    yScale: variantPopup.scaleVal
                    origin.x: variantPopup.width / 2
                    origin.y: (variantPopupPos.y - variantPopup.height - 8) < 4
                              ? 0                      // popup debajo → crece desde arriba
                              : variantPopup.height    // popup arriba → crece desde abajo
                }

                // ── Dimensiones ───────────────────────────────────────────
                readonly property real cellW: 40
                readonly property real pad:    6

                width:  (1 + skinToneModifiers.length) * cellW
                        + skinToneModifiers.length * 2 + pad * 2
                height: 52
                radius: 12

                x: Math.max(pad,
                       Math.min(variantPopupPos.x - width / 2,
                                pickerCard.width - width - pad))
                y: (variantPopupPos.y - height - 8) < 4
                       ? variantPopupPos.y + 44 + 4
                       : variantPopupPos.y - height - 8

                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.12), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                      Theme.text.hsvValue, 0.15)
                border.width: 1
                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled:          true
                    shadowColor:            "#B0000000"
                    shadowBlur:             0.6
                    shadowVerticalOffset:   8
                    shadowHorizontalOffset: 0
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 2

                    // ── Emoji base (sin modificador) ──────────────────────
                    Rectangle {
                        width: variantPopup.cellW; height: variantPopup.cellW
                        radius: 8
                        color: vbHov.containsMouse
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                      Theme.text.hsvValue, 0.10)
                            : "transparent"
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 80 } }
                        HoverHandler { id: vbHov }
                        Text {
                            font.family: Theme.fontFamilyDisplay
                            anchors.centerIn: parent
                            text:             variantPopup.cachedEmoji
                            font.pixelSize:   24
                        }
                        // Separador sutil
                        Rectangle {
                            anchors {
                                right: parent.right
                                top: parent.top; bottom: parent.bottom
                                topMargin: 8; bottomMargin: 8
                            }
                            width: 1
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                           Theme.text.hsvValue, 0.12)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape:  Qt.PointingHandCursor
                            onClicked: {
                                copyEmoji(variantPopupEmoji)
                                variantPopupEmoji = ""
                                lockRemove.running = true
                            }
                        }
                    }

                    // ── Variantes con modificador de tono ─────────────────
                    Repeater {
                        model: skinToneModifiers
                        delegate: Rectangle {
                            required property string modelData
                            required property int    index
                            width: variantPopup.cellW; height: variantPopup.cellW
                            radius: 8
                            color: vtHov.containsMouse
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                          Theme.text.hsvValue, 0.10)
                                : "transparent"
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 80 } }
                            HoverHandler { id: vtHov }
                            Text {
                                font.family: Theme.fontFamilyDisplay
                                anchors.centerIn: parent
                                // Aplicar modificador de tono
                                text:           applySkinTone(variantPopup.cachedEmoji, modelData)
                                font.pixelSize: 24
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: {
                                    copyEmoji(applySkinTone(variantPopupEmoji, modelData))
                                    variantPopupEmoji = ""
                                    lockRemove.running = true
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}

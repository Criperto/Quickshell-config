import CripertoShell 1.0
import QtQuick
import Quickshell
import Quickshell.Io
pragma Singleton

Singleton {
    id: root

    readonly property var schema: [{
        "key": "testBool",
        "type": "bool",
        "default": false,
        "label": "Prueba Booleana",
        "comment": "Un interruptor de verdadero/falso (Switch)"
    }, {
        "key": "testIntSlider",
        "type": "int",
        "min": 0,
        "max": 100,
        "default": 50,
        "label": "Prueba Entero (Deslizador)",
        "comment": "Control deslizante estándar"
    }, {
        "key": "testIntSpinBox",
        "type": "int",
        "min": 0,
        "max": 1000,
        "default": 500,
        "widget": "spinbox",
        "step": 50,
        "suffix": " px",
        "label": "Prueba de número entero",
        "comment": "Control numérico para valores enteros sin decimales y con sufijo de píxeles"
    }, {
        "key": "testRealSpinBox",
        "type": "real",
        "min": 0,
        "max": 10,
        "default": 5,
        "widget": "spinbox",
        "step": 0.25,
        "decimals": 2,
        "suffix": " s",
        "label": "Prueba de número real (decimales)",
        "comment": "Control numérico para valores flotantes (con hasta 2 decimales) y sufijo de segundos"
    }, {
        "key": "testEnum",
        "type": "enum",
        "default": "opcion2",
        "values": ["opcion1", "opcion2", "opcion3"],
        "labels": ["Opción 1", "Opción 2", "Opción 3"],
        "label": "Prueba Selección (Enum)",
        "comment": "Lista desplegable para seleccionar una única opción"
    }, {
        "key": "testString",
        "type": "string",
        "default": "Hola Mundo",
        "label": "Prueba Cadena (String)",
        "comment": "Caja de texto estándar para cadenas de caracteres"
    }, {
        "key": "testList",
        "type": "list",
        "default": ["item1", "item2"],
        "label": "Prueba Lista (List)",
        "comment": "Lista de elementos separados por comas"
    }, {
        "key": "testColor",
        "type": "color",
        "default": "#ff3377",
        "label": "Prueba Selector de Color",
        "comment": "Abre el popup selector de color con deslizadores HSV e input Hex"
    }, {
        "key": "testFile",
        "type": "file",
        "default": "~/Descargas/imagen.png",
        "filter": "Imágenes:*.png:*.jpg:*.jpeg:*.webp",
        "label": "Prueba Selector Archivo",
        "comment": "Permite escribir la ruta o buscar archivos con filtro de imagen"
    }, {
        "key": "testDir",
        "type": "directory",
        "default": "$XDG_VIDEOS_DIR",
        "label": "Prueba Selector Carpeta",
        "comment": "Permite escribir la ruta o buscar directorios usando atajos XDG"
    }, {
        "key": "testMultiDirs",
        "type": "directory",
        "multiple": true,
        "default": "$XDG_PICTURES_DIR:$XDG_VIDEOS_DIR",
        "label": "Prueba Múltiples Carpetas (:)",
        "comment": "Soporta varias rutas separadas por ':'. Si termina en ':' agrega la seleccionada al lado"
    }, {
        "key": "testMultiFiles",
        "type": "file",
        "multiple": true,
        "default": "",
        "filter": "Imágenes:*.png:*.jpg:*.jpeg:*.webp",
        "label": "Prueba Múltiples Archivos (:)",
        "comment": "Permite elegir varios archivos o añadir al final tras escribir ':'"
    }, {
        "key": "testEnumCombo",
        "type": "enum",
        "default": "opcion2",
        "widget": "combobox",
        "values": ["opcion1", "opcion2", "opcion3", "opcion4", "opcion5"],
        "labels": ["Opción Larga 1", "Opción Larga 2", "Opción Larga 3", "Opción Larga 4", "Opción Larga 5"],
        "label": "Prueba Desplegable (ComboBox)",
        "comment": "Menú desplegable para selección única de muchas opciones"
    }, {
        "key": "testRange",
        "type": "range",
        "min": 0,
        "max": 100,
        "default": [20, 80],
        "label": "Prueba Deslizador de Rango",
        "comment": "Deslizador doble para seleccionar límites inferiores y superiores"
    }, {
        "key": "testPassword",
        "type": "password",
        "default": "SuperSecretKey123",
        "label": "Prueba Campo Contraseña (Cifrado)",
        "comment": "Se almacena cifrado con SHA-256 CTR y machine-id en test.conf"
    }, {
        "key": "devModeActive",
        "type": "bool",
        "default": false,
        "internal": true
    }]
    property bool testBool: false
    property int testIntSlider: 50
    property int testIntSpinBox: 500
    property real testRealSpinBox: 5
    property string testEnum: "opcion2"
    property string testEnumCombo: "opcion2"
    property string testString: "Hola Mundo"
    property var testList: ["item1", "item2"]
    property string testColor: "#ff3377"
    property string testFile: "~/Descargas/imagen.png"
    property string testDir: "$XDG_VIDEOS_DIR"
    property string testMultiDirs: "$XDG_PICTURES_DIR:$XDG_VIDEOS_DIR"
    property string testMultiFiles: ""
    property var testRange: [20, 80]
    property string testPassword: "SuperSecretKey123"
    property bool devModeActive: false

    ConfigBinder {
        target: root
        configName: "test"
    }

}

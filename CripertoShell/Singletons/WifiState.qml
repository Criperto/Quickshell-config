pragma Singleton
import Quickshell
import QtQuick

Singleton {

    property int    signalLevel:  0
    property bool   isConnected:  false
    property string currentSsid:  ""
    property bool   wifiEnabled:  true
    property bool   wifiAvailable: false
    property var    wifiDevice:   null

    property bool   ethernetAvailable:  false
    property bool   ethernetConnected:  false
    property string ethernetState:      ""
    property string ethernetDevice:     ""
    property string ethernetConnection: ""
    property string ethernetUuid:       ""

    property bool   hasInternet:  false

    function signalToLevel(signal) {
        if (signal <= 0)  return 0
        if (signal <= 33) return 1
        if (signal <= 66) return 2
        return 3
    }
}

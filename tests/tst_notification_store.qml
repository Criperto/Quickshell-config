import QtQuick
import QtTest
import "../Singletons"

TestCase {
    name: "NotificationStoreTests"

    function test_clearAll_resets_count() {
        NotificationStore.clearAll()
        compare(NotificationStore.unreadCount, 0, "El contador de no leídas debe ser 0 tras clearAll")
    }

    function test_dnd_initial_state() {
        verify(typeof NotificationStore.doNotDisturb === "boolean", "DND debe ser un valor booleano")
    }
}

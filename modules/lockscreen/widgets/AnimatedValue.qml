import QtQuick
import ".."

Item {
    id: av

    property real target: 0
    // motion: { kind: "ease"|"spring", duration, type, bezierCurve, spring, damping, mass, epsilon, modulus }
    property var motion: ({ kind: "ease", duration: 150, type: Easing.InOutQuad, bezierCurve: [] })
    property bool animated: LockEnv.animationsAllowed

    readonly property bool isSpring: motion && motion.kind === "spring"
    property real easeVal: target
    property real springVal: target
    readonly property real value: isSpring ? springVal : easeVal

    readonly property bool running: isSpring ? animSpring.running : animEase.running

    Binding { target: av; property: "easeVal";   value: av.target }
    Binding { target: av; property: "springVal"; value: av.target }

    Behavior on easeVal {
        enabled: av.animated && !av.isSpring
        NumberAnimation {
            id: animEase
            duration: (av.motion && av.motion.duration !== undefined) ? av.motion.duration : 150
            easing.type: (av.motion && av.motion.type !== undefined) ? av.motion.type : Easing.InOutQuad
            easing.bezierCurve: (av.motion && av.motion.bezierCurve && av.motion.bezierCurve.length > 0) ? av.motion.bezierCurve : []
        }
    }

    Behavior on springVal {
        enabled: av.animated && av.isSpring
        SpringAnimation {
            id: animSpring
            spring: (av.motion && av.motion.spring !== undefined) ? av.motion.spring : 10.0
            damping: (av.motion && av.motion.damping !== undefined) ? av.motion.damping : 0.65
            mass: (av.motion && av.motion.mass !== undefined) ? av.motion.mass : 1.0
            epsilon: (av.motion && av.motion.epsilon !== undefined) ? av.motion.epsilon : 0.5
            modulus: (av.motion && av.motion.modulus !== undefined) ? av.motion.modulus : 0
        }
    }
}

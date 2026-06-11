pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Singleton {
    id: root

    function pick(all) {
        if (!all || all.length === 0) return null
        var A = [], B = [], C = []
        for (var i = 0; i < all.length; i++) {
            var p = all[i]
            var hasArt = !!(p.trackArtUrl || "")
            var hasShuffleLoop = p.shuffleSupported || p.loopSupported
            if (hasArt && hasShuffleLoop) A.push(p)
            else if (hasArt)              B.push(p)
            else                          C.push(p)
        }
        function preferred(pool) {
            for (var j = 0; j < pool.length; j++)
                if (pool[j].playbackState === MprisPlaybackState.Playing) return pool[j]
            return pool[0] || null
        }
        return preferred(A) || preferred(B) || preferred(C)
    }
}

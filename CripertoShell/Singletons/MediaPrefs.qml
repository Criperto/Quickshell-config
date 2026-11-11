pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Singleton {
    id: root

    // Verifica si un reproductor MPRIS es válido y tiene contenido real de medios
    function isValidPlayer(p) {
        if (!p) return false

        // Si está reproduciendo activamente, siempre es válido (ej. streams web sin título)
        if (p.playbackState === MprisPlaybackState.Playing) return true

        // Si no está reproduciendo, debe tener un título de pista no vacío
        var title = (p.trackTitle || "").trim()
        if (!title) return false

        // Si está detenido y ni siquiera puede reproducir, es una sesión fantasma/muerta (ej. Helium/Chromium idle)
        if (p.playbackState === MprisPlaybackState.Stopped && !p.canPlay && !p.canTogglePlaying) return false

        return true
    }

    // Filtra la lista de reproductores devolviendo solo los válidos
    function validPlayers(all) {
        if (!all || all.length === 0) return []
        var res = []
        for (var i = 0; i < all.length; i++) {
            if (isValidPlayer(all[i])) res.push(all[i])
        }
        return res
    }

    function pick(all) {
        if (!all || all.length === 0) return null
        var valid = validPlayers(all)
        if (valid.length === 0) return null
        if (valid.length === 1) return valid[0]

        // 1. Prioridad absoluta por estado: Playing > Paused > Stopped
        var playing = []
        var paused = []
        var stopped = []
        for (var i = 0; i < valid.length; i++) {
            var p = valid[i]
            if (p.playbackState === MprisPlaybackState.Playing) {
                playing.push(p)
            } else if (p.playbackState === MprisPlaybackState.Paused) {
                paused.push(p)
            } else {
                stopped.push(p)
            }
        }

        var candidatePool = playing.length > 0 ? playing : (paused.length > 0 ? paused : stopped)
        if (candidatePool.length === 1) return candidatePool[0]

        // 2. Dentro del grupo con el mismo estado de reproducción, rankear por riqueza y capacidades:
        //    - shuffleSupported / loopSupported (indica app de música dedicada: Spotify, Clementine, etc.)
        //    - trackArtUrl no vacío (tiene carátula)
        //    - trackArtist no vacío
        //    - canControl / canPlay
        var best = candidatePool[0]
        var bestScore = -1

        for (var j = 0; j < candidatePool.length; j++) {
            var cand = candidatePool[j]
            var score = 0
            if (cand.shuffleSupported || cand.loopSupported) score += 20
            if (cand.trackArtUrl && cand.trackArtUrl.trim() !== "") score += 10
            if (cand.trackArtist && cand.trackArtist.trim() !== "") score += 5
            if (cand.canControl) score += 2
            if (score > bestScore) {
                bestScore = score
                best = cand
            }
        }

        return best
    }
}

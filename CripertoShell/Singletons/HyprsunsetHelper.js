.pragma library

function _finiteInt(val, fallback) {
    var n = Number(val);
    return isFinite(n) ? Math.round(n) : fallback;
}

function parseSunsetConf(text) {
    var enabled = false;
    var scheduled = false;
    var temp = 6600;
    var gamma = 100;
    var startHour = 21, startMin = 0;
    var endHour = 7, endMin = 0;
    var nightTemp = 3500;
    var filterTemp = 3500;

    if (text) {
        var hoursCommentMatch = text.match(/# qs-hours:\s*(\d+):(\d+)\s+(\d+):(\d+)/);
        if (hoursCommentMatch) {
            startHour = parseInt(hoursCommentMatch[1], 10);
            startMin  = parseInt(hoursCommentMatch[2], 10);
            endHour   = parseInt(hoursCommentMatch[3], 10);
            endMin    = parseInt(hoursCommentMatch[4], 10);
        }

        var filterTempCommentMatch = text.match(/# qs-filter-temp:\s*(\d+)/);
        if (filterTempCommentMatch)
            filterTemp = parseInt(filterTempCommentMatch[1], 10);

        var profileRegex = /profile\s*\{([^}]+)\}/g;
        var match;
        var profiles = [];
        while ((match = profileRegex.exec(text)) !== null) {
            var body = match[1];
            var profile = {
                "time": "00:00",
                "identity": false,
                "temperature": undefined,
                "gamma": undefined
            };
            var timeMatch = body.match(/time\s*=\s*([0-9]+):([0-9]+)/);
            if (timeMatch) profile.time = timeMatch[1] + ":" + timeMatch[2];

            var identityMatch = body.match(/identity\s*=\s*(true|false)/);
            if (identityMatch) profile.identity = (identityMatch[1] === "true");

            var tempMatch = body.match(/temperature\s*=\s*([0-9]+)/);
            if (tempMatch) profile.temperature = parseInt(tempMatch[1], 10);

            var gammaMatch = body.match(/gamma\s*=\s*([0-9.]+)/);
            if (gammaMatch) {
                var gFloat = parseFloat(gammaMatch[1]);
                if (isFinite(gFloat))
                    profile.gamma = (gFloat <= 2) ? Math.round(gFloat * 100) : Math.round(gFloat);
            }
            profiles.push(profile);
        }

        if (profiles.length > 0) {
            var isScheduled = false;
            var nightProfile = null;
            var dayProfile = null;
            for (var i = 0; i < profiles.length; i++) {
                if (profiles[i].time !== "00:00") isScheduled = true;
                if (profiles[i].identity) dayProfile = profiles[i];
                else if (profiles[i].temperature !== undefined) nightProfile = profiles[i];
            }

            if (isScheduled && (nightProfile || dayProfile)) {
                scheduled = true;
                enabled = true;
                if (nightProfile) {
                    nightTemp = nightProfile.temperature;
                    if (nightProfile.gamma !== undefined) gamma = nightProfile.gamma;
                    if (!hoursCommentMatch) {
                        var timeParts = nightProfile.time.split(":");
                        if (timeParts.length === 2) {
                            startHour = parseInt(timeParts[0], 10);
                            startMin  = parseInt(timeParts[1], 10);
                        }
                    }
                }
                if (dayProfile) {
                    if (dayProfile.gamma !== undefined) gamma = dayProfile.gamma;
                    if (!hoursCommentMatch) {
                        var dayTimeParts = dayProfile.time.split(":");
                        if (dayTimeParts.length === 2) {
                            endHour = parseInt(dayTimeParts[0], 10);
                            endMin  = parseInt(dayTimeParts[1], 10);
                        }
                    }
                }
            } else if (profiles.length === 1) {
                var single = profiles[0];
                if (single.identity) {
                    enabled = false;
                } else {
                    enabled = true;
                    if (single.temperature !== undefined) {
                        filterTemp = single.temperature;
                        temp = 6600;
                    }
                }
                if (single.gamma !== undefined) gamma = single.gamma;
            }
        }
    }

    var safeTemp = Math.max(1000, Math.min(10000, _finiteInt(temp, 6600)));
    var safeNightTemp = Math.max(1000, Math.min(10000, _finiteInt(nightTemp, 3500)));
    var clampedGamma = Math.max(20, Math.min(100, _finiteInt(gamma, 100)));
    var clampedFilter = Math.max(1000, Math.min(_finiteInt(filterTemp, 3500), safeTemp === 6600 ? 10000 : safeTemp));
    var displayTemp = (enabled && !scheduled) ? clampedFilter : safeTemp;

    return {
        enabled: enabled,
        scheduled: scheduled,
        temp: safeTemp,
        gamma: clampedGamma,
        startHour: Math.max(0, Math.min(23, _finiteInt(startHour, 21))),
        startMin: Math.max(0, Math.min(59, _finiteInt(startMin, 0))),
        endHour: Math.max(0, Math.min(23, _finiteInt(endHour, 7))),
        endMin: Math.max(0, Math.min(59, _finiteInt(endMin, 0))),
        nightTemp: safeNightTemp,
        filterTemp: clampedFilter,
        displayTemp: displayTemp
    };
}

function buildSunsetConf(s) {
    var lines = ["# Generated by Quickshell Config (DisplaysManager). Edit with care."];
    var pad = function(val) {
        var str = String(_finiteInt(val, 0));
        return str.length < 2 ? "0" + str : str;
    };
    var startH = Math.max(0, Math.min(23, _finiteInt(s.startHour, 21)));
    var startM = Math.max(0, Math.min(59, _finiteInt(s.startMin, 0)));
    var endH = Math.max(0, Math.min(23, _finiteInt(s.endHour, 7)));
    var endM = Math.max(0, Math.min(59, _finiteInt(s.endMin, 0)));
    var temp = Math.max(1000, Math.min(10000, _finiteInt(s.temp, 6600)));
    var filterTemp = Math.max(1000, Math.min(10000, _finiteInt(s.filterTemp, 3500)));
    var nightTemp = Math.max(1000, Math.min(10000, _finiteInt(s.nightTemp, 3500)));
    var gamma = Math.max(20, Math.min(100, _finiteInt(s.gamma, 100)));

    lines.push("# qs-hours: " + pad(startH) + ":" + pad(startM) + " " + pad(endH) + ":" + pad(endM));
    lines.push("# qs-filter-temp: " + filterTemp);

    var gFloat = (gamma / 100).toFixed(2);
    if (!s.scheduled) {
        lines.push("profile {");
        lines.push("    time = 00:00");
        var activeTemp = s.enabled ? filterTemp : temp;
        if (activeTemp !== 6600) lines.push("    temperature = " + activeTemp);
        else lines.push("    identity = true");
        lines.push("    gamma = " + gFloat);
        lines.push("}");
    } else {
        var dayTime = pad(endH) + ":" + pad(endM);
        var nightTime = pad(startH) + ":" + pad(startM);
        lines.push("profile {");
        lines.push("    time = " + dayTime);
        if (temp !== 6600) lines.push("    temperature = " + temp);
        else lines.push("    identity = true");
        lines.push("    gamma = " + gFloat);
        lines.push("}");
        lines.push("profile {");
        lines.push("    time = " + nightTime);
        if (s.enabled && nightTemp !== 6600) lines.push("    temperature = " + nightTemp);
        else lines.push("    identity = true");
        lines.push("    gamma = " + gFloat);
        lines.push("}");
    }
    return lines.join("\n") + "\n";
}

function isInNightWindow(startHour, startMin, endHour, endMin, now) {
    var d = now || new Date();
    var currentMin = d.getHours() * 60 + d.getMinutes();
    var startMinTotal = _finiteInt(startHour, 21) * 60 + _finiteInt(startMin, 0);
    var endMinTotal = _finiteInt(endHour, 7) * 60 + _finiteInt(endMin, 0);
    if (startMinTotal > endMinTotal)
        return (currentMin >= startMinTotal || currentMin < endMinTotal);
    return (currentMin >= startMinTotal && currentMin < endMinTotal);
}

function buildLiveArgs(s, now) {
    var g = Math.max(20, Math.min(100, _finiteInt(s.gamma, 100)));
    var temp = Math.max(1000, Math.min(10000, _finiteInt(s.temp, 6600)));
    var filterTemp = Math.max(1000, Math.min(10000, _finiteInt(s.filterTemp, 3500)));
    var nightTemp = Math.max(1000, Math.min(10000, _finiteInt(s.nightTemp, 3500)));
    var targetTemp;
    if (!s.scheduled) {
        targetTemp = s.enabled ? filterTemp : temp;
    } else if (isInNightWindow(s.startHour, s.startMin, s.endHour, s.endMin, now)) {
        targetTemp = s.enabled ? nightTemp : 6600;
    } else {
        targetTemp = temp;
    }
    return [
        targetTemp !== 6600 ? ["temperature", String(targetTemp)] : ["identity"],
        ["gamma", String(g)]
    ];
}

function buildLiveCommands(s, now) {
    var argsList = buildLiveArgs(s, now);
    return argsList.map(function(parts) {
        return "hyprctl hyprsunset " + parts.join(" ");
    });
}

function computeTransitionTemp(fromTemp, toTemp, step, totalSteps) {
    var f = _finiteInt(fromTemp, 6600);
    var to = _finiteInt(toTemp, 3500);
    var denom = Math.max(1, _finiteInt(totalSteps, 1));
    var t = Math.max(0, Math.min(1, _finiteInt(step, 0) / denom));
    t = t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
    var v = Math.round((f + (to - f) * t) / 100) * 100;
    return Math.max(1000, Math.min(10000, v));
}

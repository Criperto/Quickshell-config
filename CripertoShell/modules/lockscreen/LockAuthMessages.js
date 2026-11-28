.pragma library

function resolveActionVerb(action, i18n) {
    var act = String(action || "");
    var hasT = Boolean(i18n && typeof i18n.t === "function");
    if (act === "shutdown") return hasT ? i18n.t("lockscreen.action_auth_verbs.shutdown", "shut down") : "shut down";
    if (act === "reboot")   return hasT ? i18n.t("lockscreen.action_auth_verbs.reboot", "reboot") : "reboot";
    if (act === "suspend")  return hasT ? i18n.t("lockscreen.action_auth_verbs.suspend", "suspend") : "suspend";
    if (act === "logout")   return hasT ? i18n.t("lockscreen.action_auth_verbs.logout", "log out") : "log out";
    return hasT ? i18n.t("lockscreen.action_auth_verbs.generic", "continue") : "continue";
}

function formatActionMessage(action, customTemplate, i18n) {
    var act = String(action || "");
    var tpl = (typeof customTemplate === "string") ? customTemplate.trim() : "";
    if (tpl !== "") {
        var verb = resolveActionVerb(act, i18n);
        return tpl.replace(/\{action\}|\{accion\}|%1|\*/g, verb);
    }
    var hasT = Boolean(i18n && typeof i18n.t === "function");
    if (act === "shutdown") return hasT ? i18n.t("lockscreen.action_auth_shutdown", "Unlock to shut down") : "Unlock to shut down";
    if (act === "reboot")   return hasT ? i18n.t("lockscreen.action_auth_reboot", "Unlock to reboot") : "Unlock to reboot";
    if (act === "suspend")  return hasT ? i18n.t("lockscreen.action_auth_suspend", "Unlock to suspend") : "Unlock to suspend";
    if (act === "logout")   return hasT ? i18n.t("lockscreen.action_auth_logout", "Unlock to log out") : "Unlock to log out";
    return hasT ? i18n.t("lockscreen.action_auth_generic", "Unlock to continue") : "Unlock to continue";
}

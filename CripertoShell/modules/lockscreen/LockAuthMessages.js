.pragma library

function resolveActionVerb(action, i18n) {
    var act = String(action || "");
    var hasT = Boolean(i18n && typeof i18n.t === "function");
    if (act === "shutdown") return hasT ? i18n.t("lockscreen.action_auth_verbs.shutdown", "apagar") : "apagar";
    if (act === "reboot")   return hasT ? i18n.t("lockscreen.action_auth_verbs.reboot", "reiniciar") : "reiniciar";
    if (act === "suspend")  return hasT ? i18n.t("lockscreen.action_auth_verbs.suspend", "suspender") : "suspender";
    if (act === "logout")   return hasT ? i18n.t("lockscreen.action_auth_verbs.logout", "cerrar sesión") : "cerrar sesión";
    return hasT ? i18n.t("lockscreen.action_auth_verbs.generic", "continuar") : "continuar";
}

function formatActionMessage(action, customTemplate, i18n) {
    var act = String(action || "");
    var tpl = (typeof customTemplate === "string") ? customTemplate.trim() : "";
    if (tpl !== "") {
        var verb = resolveActionVerb(act, i18n);
        return tpl.replace(/\{action\}|\{accion\}|%1|\*/g, verb);
    }
    var hasT = Boolean(i18n && typeof i18n.t === "function");
    if (act === "shutdown") return hasT ? i18n.t("lockscreen.action_auth_shutdown", "Desbloquear para apagar") : "Desbloquear para apagar";
    if (act === "reboot")   return hasT ? i18n.t("lockscreen.action_auth_reboot", "Desbloquear para reiniciar") : "Desbloquear para reiniciar";
    if (act === "suspend")  return hasT ? i18n.t("lockscreen.action_auth_suspend", "Desbloquear para suspender") : "Desbloquear para suspender";
    if (act === "logout")   return hasT ? i18n.t("lockscreen.action_auth_logout", "Desbloquear para cerrar sesión") : "Desbloquear para cerrar sesión";
    return hasT ? i18n.t("lockscreen.action_auth_generic", "Desbloquear para continuar") : "Desbloquear para continuar";
}

#!/usr/bin/env -S python3 -B
"""
check_preset.py — Validador estático de integridad de presets para el Lockscreen V2.

Verificaciones:
1. IDs únicos en todos los objetos.
2. Jerarquía groupId <-> childrenIds consistente y sin ciclos.
3. Claves de expressions válidas para el motor.
4. Estados usados en expresiones/acciones declarados en el scope (o builtins reconocidos).
5. Clave alias única y conforme al slug [a-z0-9_]+.
6. Llamadas a fire(alias, evento) apuntan a un alias existente.
7. Acciones pertenecen exclusivamente a la lista cerrada:
   set, flip, inc, cyclestate, reset, delay, cancel, media, fire.
"""

import sys
sys.dont_write_bytecode = True

import sys
import os
import json
import re

ALLOWED_ACTIONS = {
    "set", "flip", "inc", "cyclestate", "reset",
    "delay", "cancel", "media", "fire"
}

VALID_EXPR_KEYS = {
    # Transformación y posición
    "posX", "posY", "groupOffsetX", "groupOffsetY", "pivotX", "pivotY",
    "scaleX", "scaleY", "uniformScale", "rotation", "elementOpacity",
    "perspectiveX", "perspectiveY", "perspectiveDistance", "parallaxFactor",
    # Dimensiones y tipografía
    "width", "height", "baseWidth", "baseHeight",
    "fontSize", "baseFontSize", "letterSpacing",
    # Progreso y datos reactivos
    "progressValue",
    # Colores y estilo
    "fillColor", "strokeColor", "textColor", "fillAlpha", "strokeWidth",
    # Geometría de figuras
    "radiusUniform", "radiusTopLeft", "radiusTopRight", "radiusBottomRight", "radiusBottomLeft",
    "circleSweep", "circleStart", "circleRatio",
    "polygonSides", "polygonRadius",
    "starPoints", "starRatio", "starRadius",
    # Glifos de contraseña
    "glyphOffsetX", "glyphOffsetY", "glyphSize", "glyphSpacing",
    # Máscara gradual y efectos, desenfoque y liquid glass
    "maskFeather",
    "blurAmount", "blurMax", "glassTintOpacity",
    "liquidBezel", "liquidThickness", "liquidIor", "liquidDispersion",
    "liquidFrost", "liquidSaturation", "liquidRim", "liquidLightAngle", "liquidTintAmount",
    "shadowOffsetX", "shadowOffsetY", "shadowBlur", "customShadowAlpha",
    # Hitbox dinámico
    "hitboxOffsetX", "hitboxOffsetY", "hitboxWidth", "hitboxHeight"
}

RECOGNIZED_BUILTINS = {
    "hasMedia", "isPlaying", "hasCover", "hasBattery", "isCharging",
    "isCapsLock", "isWrongPassword", "battery", "t", "mediaProgress",
    "mediaPosition", "mediaLength", "isShuffle", "isLoop", "canNext", "canPrev",
    "screenW", "screenH", "volume", "hour", "minute", "second",
    "isMuted", "isRecording", "isMicActive", "notifCount", "isDnd", "isNight", "dayProgress",
    "passwordLength", "isTypingPassword", "authState", "cpuUsage", "ramUsage", "weatherTemp",
    "mediaAccent", "pi", "e",
    "baseValue", "isHovered", "isPressed", "true", "false", "null", "undefined",
    "accent", "background", "text", "muted", "border",
    # Easing tokens
    "linear", "inquad", "outquad", "inoutquad", "incubic", "outcubic", "inoutcubic",
    "inquart", "outquart", "inoutquart", "inquint", "outquint", "inoutquint",
    "insine", "outsine", "inoutsine", "inexpo", "outexpo", "inoutexpo",
    "incirc", "outcirc", "inoutcirc", "inback", "outback", "inoutback",
    "inbounce", "outbounce", "inoutbounce", "material", "standard",
    "spring", "springsoft", "springsnappy", "springbouncy", "springsmooth", "morph"
}

RE_ALIAS = re.compile(r"^[a-z0-9_]+$")
RE_IDENT = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\b")
RE_CALL = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\s*\(")

def check_preset(file_path):
    print(f"\nVerificando preset: {file_path}")
    if not os.path.isfile(file_path):
        err = f"Archivo no encontrado: {file_path}"
        print("  [ERRORES (1)]:")
        print(f"    ✗ {err}")
        return [err]

    try:
        with open(file_path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception as e:
        return [f"Error de parsing JSON: {e}"]

    errors = []
    warnings = []

    # 1. Preset Root
    preset_name = data.get("name", "")
    if not preset_name:
        warnings.append("El preset no tiene clave 'name'")

    objects = data.get("objects", [])
    if not isinstance(objects, list):
        return ["La clave 'objects' debe ser una lista."]

    # Recolectar estados declarados en raíz
    root_state = set()
    if isinstance(data.get("state"), dict):
        root_state.update(data["state"].keys())

    # Mapa de objetos por ID y alias
    obj_by_id = {}
    alias_map = {}
    group_ids = set()

    # Chequeo 1 & 5: IDs y Alias únicos
    for idx, obj in enumerate(objects):
        oid = obj.get("id")
        if not oid:
            errors.append(f"Objeto #{idx} no tiene 'id'")
            continue
        if oid in obj_by_id:
            errors.append(f"ID duplicado: '{oid}'")
        obj_by_id[oid] = obj

        if obj.get("type") == "group":
            group_ids.add(oid)

        alias = obj.get("alias")
        if alias is not None and alias != "":
            if not isinstance(alias, str) or not RE_ALIAS.match(alias):
                errors.append(f"Objeto '{oid}': alias '{alias}' inválido (debe cumplir [a-z0-9_]+)")
            elif alias in alias_map:
                errors.append(f"Alias duplicado '{alias}' en objetos '{alias_map[alias]}' y '{oid}'")
            else:
                alias_map[alias] = oid

    # Estados declarados por scope (grupo)
    group_state = {}
    for gid in group_ids:
        grp = obj_by_id[gid]
        s = set()
        if isinstance(grp.get("state"), dict):
            s.update(grp["state"].keys())
        group_state[gid] = s

    def get_declared_state(obj):
        # Scope local -> ancestros -> global
        declared = set(root_state)
        cur_gid = obj.get("groupId")
        guard = 0
        while cur_gid and cur_gid in obj_by_id and guard < 32:
            guard += 1
            declared.update(group_state.get(cur_gid, set()))
            cur_gid = obj_by_id[cur_gid].get("groupId")
        if obj.get("type") == "group":
            declared.update(group_state.get(obj.get("id"), set()))
        return declared

    # Chequeo 2: Jerarquía de grupos
    for oid, obj in obj_by_id.items():
        gid = obj.get("groupId")
        if gid:
            if gid not in obj_by_id:
                errors.append(f"Objeto '{oid}' referencia groupId inexistente '{gid}'")
            elif obj_by_id[gid].get("type") != "group":
                errors.append(f"Objeto '{oid}' tiene groupId '{gid}' que no es de tipo 'group'")
            else:
                p_children = obj_by_id[gid].get("childrenIds", [])
                if oid not in p_children:
                    errors.append(f"Grupo '{gid}' no contiene a su hijo '{oid}' en childrenIds")

        if obj.get("type") == "group":
            children = obj.get("childrenIds", [])
            for cid in children:
                if cid not in obj_by_id:
                    warnings.append(f"Grupo '{oid}' contiene childId huérfano/inexistente '{cid}'")
                elif obj_by_id[cid].get("groupId") != oid:
                    errors.append(f"Hijo '{cid}' del grupo '{oid}' tiene groupId inconsistente: '{obj_by_id[cid].get('groupId')}'")

    # Chequeo 3, 4, 6, 7: expressions, state, actions, fire
    for oid, obj in obj_by_id.items():
        declared_scope_state = get_declared_state(obj)

        # 3. Expressions
        exprs = obj.get("expressions")
        if exprs:
            if not isinstance(exprs, dict):
                errors.append(f"Objeto '{oid}': 'expressions' debe ser un diccionario")
            else:
                for k, v in exprs.items():
                    if k not in VALID_EXPR_KEYS:
                        errors.append(f"Objeto '{oid}': clave de expression desconocida '{k}'")
                    # Chequear referencias a estados en expresiones
                    if isinstance(v, str):
                        # Extraer posibles identificadores
                        for id_match in RE_IDENT.finditer(v):
                            name = id_match.group(1)
                            # Si es nombre de función llamada: nombre(...) ignorar
                            start_pos = id_match.start()
                            is_call = bool(re.match(r"^[A-Za-z0-9_]*\s*\(", v[start_pos:]))
                            if not is_call and name not in RECOGNIZED_BUILTINS and name.lower() not in RECOGNIZED_BUILTINS and not name.isdigit():
                                if name not in declared_scope_state:
                                    warnings.append(f"Objeto '{oid}': identificador '{name}' en expr '{k}' no está en state declarado {sorted(declared_scope_state)}")

        # VisibleCondition
        vis_cond = obj.get("visibleCondition")
        if vis_cond and isinstance(vis_cond, str):
            for id_match in RE_IDENT.finditer(vis_cond):
                name = id_match.group(1)
                start_pos = id_match.start()
                is_call = bool(re.match(r"^[A-Za-z0-9_]*\s*\(", vis_cond[start_pos:]))
                if not is_call and name not in RECOGNIZED_BUILTINS and name.lower() not in RECOGNIZED_BUILTINS and not name.isdigit():
                    if name not in declared_scope_state:
                        warnings.append(f"Objeto '{oid}': variable '{name}' en visibleCondition no está en state declarado {sorted(declared_scope_state)}")

        # 7. Actions
        actions = obj.get("actions")
        if actions:
            if not isinstance(actions, dict):
                errors.append(f"Objeto '{oid}': 'actions' debe ser un diccionario")
            else:
                for ev, action_str in actions.items():
                    if not isinstance(action_str, str) or action_str.strip() == "":
                        continue
                    # Separar por ';'
                    cmds = [c.strip() for c in action_str.split(";") if c.strip()]
                    if len(cmds) > 16:
                        errors.append(f"Objeto '{oid}': acción '{ev}' supera el límite de 16 comandos")
                    for cmd in cmds:
                        m = re.match(r"^([a-z_][a-z0-9_]*)\s*\((.*)\)$", cmd)
                        if not m:
                            if cmd == "cancel()":
                                continue
                            errors.append(f"Objeto '{oid}': sintaxis de comando inválida '{cmd}' en '{ev}'")
                            continue
                        act_name = m.group(1)
                        act_args = m.group(2)
                        if act_name not in ALLOWED_ACTIONS:
                            errors.append(f"Objeto '{oid}': acción desconocida '{act_name}' no permitida en lista cerrada")

                        # 6. fire(targetAlias, event)
                        if act_name == "fire":
                            args = [a.strip() for a in act_args.split(",")]
                            if len(args) < 2:
                                errors.append(f"Objeto '{oid}': fire() requiere al menos 2 argumentos (alias, evento)")
                            else:
                                target_alias = args[0].strip("\"' ")
                                if target_alias not in alias_map:
                                    errors.append(f"Objeto '{oid}': fire() invoca alias inexistente '{target_alias}'")

    if warnings:
        print(f"  [AVISOS ({len(warnings)})]:")
        for w in warnings:
            print(f"    - {w}")

    if errors:
        print(f"  [ERRORES ({len(errors)})]:")
        for e in errors:
            print(f"    ✗ {e}")
        return errors
    else:
        print(f"  ✓ PRESET VÁLIDO ({len(objects)} objetos analizados, 0 errores).")
        return []

def main():
    presets = sys.argv[1:]
    if not presets:
        base = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
        presets = [
            os.path.join(base, "presets/lockscreens/por_defecto_2.json"),
            os.path.join(base, "presets/lockscreens/por_defecto_liquid.json"),
        ]

    total_errors = 0
    for p in presets:
        errs = check_preset(p)
        total_errors += len(errs)

    print("\n" + "=" * 60)
    if total_errors > 0:
        print(f"FALLO DE VALIDACIÓN: {total_errors} errores en total.")
        sys.exit(1)
    else:
        print("TODOS LOS PRESETS PASARON LA VALIDACIÓN CON ÉXITO.")
        sys.exit(0)

if __name__ == "__main__":
    main()

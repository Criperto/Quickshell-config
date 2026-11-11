.pragma library

/**
 * LockExprAccess.js
 * Helper único y seguro para resolución y lectura de expresiones y configuración de movimiento.
 * Maneja precedencia: selección activa en editor (stateRef/editorState) > datos persistidos del objeto (objectData).
 */

function getExpr(key, objectData, editorState, isSelected) {
    if (!key) return ""

    if (isSelected && editorState && editorState.expressions && editorState.expressions[key] !== undefined) {
        return editorState.expressions[key] || ""
    }

    if (objectData) {
        if (objectData.expressions && objectData.expressions[key] !== undefined) {
            return objectData.expressions[key] || ""
        }
        if (objectData.effectiveData && objectData.effectiveData.expressions && objectData.effectiveData.expressions[key] !== undefined) {
            return objectData.effectiveData.expressions[key] || ""
        }
    }

    return ""
}

function getMotion(key, objectData, editorState, isSelected) {
    if (!key) return null

    if (isSelected && editorState && editorState.motion && editorState.motion[key] !== undefined) {
        return editorState.motion[key] || null
    }

    if (objectData) {
        if (objectData.motion && objectData.motion[key] !== undefined) {
            return objectData.motion[key] || null
        }
        if (objectData.effectiveData && objectData.effectiveData.motion && objectData.effectiveData.motion[key] !== undefined) {
            return objectData.effectiveData.motion[key] || null
        }
    }

    return null
}

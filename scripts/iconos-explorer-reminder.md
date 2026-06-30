# Recordatorio: Iconos Personalizados para el Explorador de Archivos

Este archivo sirve como recordatorio y contexto para la futura implementación de iconos específicos según la extensión o tipo de archivo en `file-explorer.sh`.

## Estado Actual
*   **Carpetas:** Muestran el icono `folder.svg`.
*   **Archivos (Genérico):** Muestran el icono `draft.svg`.

## Tareas Pendientes / Ideas Futuras
*   [ ] **Descargar / Crear Iconos Propios:**
    *   Iconos para **Imágenes** (`image.svg` o similar).
    *   Iconos para **Videos** (`video.svg` o similar).
    *   Iconos para **Música / Audio** (`music.svg` o similar).
    *   Iconos para **Código / Scripts** (`code.svg` o `bash.svg`).
    *   Iconos para **Documentos PDF** (`pdf.svg`).
*   [ ] **Actualizar el Filtro en `file-explorer.sh`:**
    *   Modificar el script de `awk` (o usar una función de procesamiento en Bash/Python) para extraer la extensión del archivo y asignar el icono correspondiente antes del delimitador `|||`.
    *   *Ejemplo de mapeo lógico:*
        ```awk
        if ($0 ~ /\.(jpg|png|webp|gif)$/) {
            print "image.svg|||" $0 "|||" $0
        } else if ($0 ~ /\.(mp4|mkv|webm)$/) {
            print "video.svg|||" $0 "|||" $0
        } else if ($0 ~ /\.(mp3|flac|wav)$/) {
            print "music.svg|||" $0 "|||" $0
        } else {
            print "draft.svg|||" $0 "|||" $0
        }
        ```

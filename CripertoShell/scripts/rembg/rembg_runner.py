#!/usr/bin/env -S python3 -B
"""
rembg_runner.py — Motor CLI de recorte de fondos para Quickshell.

Maneja inferencia de rembg, caché persistente con SHA-256, inversión de máscara
y auto-ejecución transparente en el venv aislado ~/.local/share/quickshell/rembg_venv/.
"""

import sys
sys.dont_write_bytecode = True

import os
import sys
import argparse
import hashlib
import json
import time
import traceback
import fcntl
import gc
from pathlib import Path

# Limitar hilos de CPU antes de cualquier import para no ahogar la máquina (Ryzen 3 3200G - 4 cores)
_cpu_count = os.cpu_count() or 4
_safe_threads = str(max(1, _cpu_count - 1))  # Deja al menos 1 core 100% libre para Hyprland / Quickshell
os.environ["OMP_NUM_THREADS"] = _safe_threads
os.environ["OPENBLAS_NUM_THREADS"] = _safe_threads
os.environ["MKL_NUM_THREADS"] = _safe_threads
os.environ["VECLIB_MAXIMUM_THREADS"] = _safe_threads
os.environ["NUMEXPR_NUM_THREADS"] = _safe_threads

XDG_DATA_HOME = os.environ.get("XDG_DATA_HOME", os.path.expanduser("~/.local/share"))
XDG_CACHE_HOME = os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache"))

VENV_DIR = Path(XDG_DATA_HOME) / "quickshell" / "rembg_venv"
VENV_PYTHON = VENV_DIR / "bin" / "python3"
MODELS_DIR = Path(XDG_CACHE_HOME) / "rembg_models"
CACHE_DIR = Path(XDG_CACHE_HOME) / "qs-wallpaper" / "masks"
LOG_FILE = Path(XDG_CACHE_HOME) / "qs-wallpaper" / "rembg.log"
GLOBAL_LOCK_FILE = Path(XDG_CACHE_HOME) / "qs-wallpaper" / ".inference.lock"

# Asegurar que rembg guarde los modelos en ~/.cache/rembg_models/
os.environ["U2NET_HOME"] = str(MODELS_DIR)


def log_msg(msg: str):
    """Escribe logs con timestamp y PID en ~/.cache/qs-wallpaper/rembg.log y stderr."""
    try:
        LOG_FILE.parent.mkdir(parents=True, exist_ok=True)
        ts = time.strftime("%Y-%m-%d %H:%M:%S")
        line = f"[{ts}] [{os.getpid()}] {msg}\n"
        with open(LOG_FILE, "a", encoding="utf-8") as f:
            f.write(line)
        sys.stderr.write(line)
        sys.stderr.flush()
    except Exception:
        pass


def ensure_venv_and_reexec():
    """Si no estamos en el venv y rembg no está disponible, re-ejecuta en el venv."""
    try:
        import rembg  # noqa: F401
        return
    except ImportError:
        pass

    # Si no existe el venv, ejecutar setup_rembg.sh
    if not VENV_PYTHON.exists():
        setup_script = Path(__file__).parent / "setup_rembg.sh"
        if setup_script.exists():
            import subprocess
            res = subprocess.run([str(setup_script)], capture_output=True, text=True)
            if res.returncode != 0:
                print(json.dumps({"status": "error", "message": f"Setup failed: {res.stderr}"}))
                sys.exit(1)

    # Re-ejecutar con el python del venv
    if VENV_PYTHON.exists() and sys.executable != str(VENV_PYTHON):
        os.execv(str(VENV_PYTHON), [str(VENV_PYTHON)] + sys.argv)


def clean_image_path(raw_path: str) -> str:
    """Limpia URLs 'file://', resuelve rutas absolutas y desreferencia punteros de texto."""
    p = raw_path.strip()
    if p.startswith("file://"):
        p = p[7:]
    abs_p = os.path.abspath(os.path.expanduser(p))

    # Si es un archivo de texto pequeño que contiene la ruta al wallpaper real (ej. ~/.cache/qs-wallpaper/current)
    if os.path.isfile(abs_p):
        try:
            with open(abs_p, "r", encoding="utf-8", errors="ignore") as f:
                first_line = f.readline().strip()
                if first_line.startswith("file://"):
                    first_line = first_line[7:]
                if first_line.startswith("/") and os.path.isfile(first_line):
                    return os.path.abspath(first_line)
        except Exception:
            pass

    return abs_p


def compute_mask_hash(image_path: str, model_name: str, invert: bool, choke: float = 1.5) -> str:
    """Calcula un hash SHA-256 único basado en ruta, mtime, tamaño de archivo, modelo, inversión y ajuste de borde."""
    try:
        st = os.stat(image_path)
        mtime = st.st_mtime
        size = st.st_size
    except OSError:
        mtime = 0
        size = 0
    key = f"{image_path}:{mtime}:{size}:{model_name}:{int(invert)}:{round(choke, 1)}"
    return hashlib.sha256(key.encode("utf-8")).hexdigest()


def process_mask(image_path: str, model_name: str, invert: bool, out_path: Path, force: bool = False, smooth_radius: float = -1.0, choke: float = 1.5):
    """Ejecuta rembg, calibra bordes para eliminar pixelación y exceso de tamaño (+2px), y guarda la máscara en disco."""
    t0 = time.time()
    log_msg(f"process_mask: START image={image_path} model={model_name} choke={choke} invert={invert} out={out_path}")

    from PIL import Image, ImageChops, ImageFilter
    import numpy as np
    from rembg import remove, new_session

    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    out_path.parent.mkdir(parents=True, exist_ok=True)

    # Iniciar sesión de inferencia rembg
    log_msg(f"process_mask: loading session for model '{model_name}'...")
    session = new_session(model_name)

    input_img = Image.open(image_path)
    log_msg(f"process_mask: image loaded, size={input_img.size}, mode={input_img.mode}")
    # Si la imagen no está en RGB/RGBA, convertir
    if input_img.mode not in ("RGB", "RGBA"):
        input_img = input_img.convert("RGB")

    # Obtener recorte RGBA
    log_msg(f"process_mask: running rembg inference remove()...")
    cutout = remove(input_img, session=session)
    log_msg(f"process_mask: rembg remove() completed")

    # Extraer canal alpha generado por el modelo
    alpha = cutout.split()[-1]

    # Invertir máscara si se solicitó
    if invert:
        alpha = ImageChops.invert(alpha)

    # 1. Choke morfológico (Erosión/Contracción) para eliminar el exceso de ~2px de la cola de probabilidad
    if choke >= 1.0:
        alpha = alpha.filter(ImageFilter.MinFilter(3))
        if choke >= 2.0:
            alpha = alpha.filter(ImageFilter.MinFilter(3))
    elif choke <= -1.0:
        alpha = alpha.filter(ImageFilter.MaxFilter(3))
        if choke <= -2.0:
            alpha = alpha.filter(ImageFilter.MaxFilter(3))

    # 2. Curva smoothstep de contraste: elimina ruido residual de baja probabilidad (< 28) y satura el interior (> 210)
    a_arr = np.array(alpha, dtype=np.float32)
    norm = np.clip((a_arr - 28.0) / (210.0 - 28.0), 0.0, 1.0)
    smooth = (norm * norm * (3.0 - 2.0 * norm) * 255.0).astype(np.uint8)
    alpha = Image.fromarray(smooth)

    # 3. Auto-determinar radio de suavizado anti-pixelación según la resolución nativa del modelo
    if smooth_radius < 0:
        # Modelos de 320x320 (u2net, silueta) requieren un radio más amplio (1.5px) para ocultar mesetas.
        # Para modelos nativos de 1024x1024 (isnet, birefnet), 0.8px produce bordes perfectamente anti-alias sin ensanchar.
        if "u2net" in model_name or "silueta" in model_name:
            smooth_radius = 1.5
        else:
            smooth_radius = 0.8

    # Aplicar suavizado anti-aliasing al canal alpha
    if smooth_radius > 0:
        alpha = alpha.filter(ImageFilter.GaussianBlur(radius=smooth_radius))

    # Recombinar con los colores RGB originales del wallpaper para evitar halos negros en los bordes
    orig_rgb = input_img.convert("RGB")
    final_img = orig_rgb.copy()
    final_img.putalpha(alpha)

    # Limitar dimensiones máximas a 3840px (4K) para no generar archivos innecesariamente masivos
    # ya que los modelos de IA (BiRefNet/ISNet) operan nativamente a 1024x1024
    max_dim = 3840
    if final_img.width > max_dim or final_img.height > max_dim:
        ratio = min(max_dim / final_img.width, max_dim / final_img.height)
        new_w = max(10, int(final_img.width * ratio))
        new_h = max(10, int(final_img.height * ratio))
        final_img = final_img.resize((new_w, new_h), Image.Resampling.LANCZOS)
        alpha = final_img.split()[-1]

    # Escritura atómica vía archivo temporal en formato WebP (o PNG si se solicitó explícitamente)
    is_png = out_path.suffix.lower() == ".png"
    tmp_out = out_path.with_suffix(".tmp.png" if is_png else ".tmp.webp")
    if is_png:
        final_img.save(tmp_out, format="PNG", optimize=False)
    else:
        final_img.save(tmp_out, format="WEBP", quality=92, method=4)
    tmp_out.replace(out_path)
    log_msg(f"process_mask: SUCCESS written to {out_path} (size={final_img.size})")

    # Generar y guardar cuadrícula de ocupación para consultas de oclusión en tiempo real
    try:
        grid_ints = generate_occupancy_grid(alpha)
        save_meta_grid(out_path.with_suffix(".meta.json"), grid_ints)
    except Exception as e:
        log_msg(f"process_mask: warning generating occupancy grid: {e}")
        print(f"[rembg_runner] Error generando occupancy grid: {e}", file=sys.stderr)

    # Liberación explícita de memoria pesada (IA / tensores)
    try:
        del session
        del input_img
        del cutout
        del alpha
        del final_img
        del orig_rgb
        gc.collect()
    except Exception:
        pass

    elapsed = round(time.time() - t0, 3)
    return elapsed


def generate_occupancy_grid(alpha_img, grid_w=128, grid_h=72):
    """Genera 288 enteros de 32 bits a partir del canal alpha para consultas ultra-rápidas en QML."""
    from PIL import Image
    import numpy as np
    thumb = alpha_img.resize((grid_w, grid_h), Image.Resampling.BILINEAR)
    arr = np.array(thumb) > 100
    grid_ints = []
    chunks_per_row = grid_w // 32
    for r in range(grid_h):
        for chunk_i in range(chunks_per_row):
            chunk = 0
            for b in range(32):
                c = chunk_i * 32 + b
                if arr[r, c]:
                    chunk |= (1 << b)
            grid_ints.append(int(chunk))
    return grid_ints


def save_meta_grid(meta_path: Path, grid_ints):
    """Guarda la cuadrícula de ocupación como archivo JSON atómico."""
    data = {
        "grid_w": 128,
        "grid_h": 72,
        "grid_ints": grid_ints
    }
    tmp_meta = meta_path.with_suffix(".tmp.json")
    with open(tmp_meta, "w", encoding="utf-8") as f:
        json.dump(data, f)
    tmp_meta.replace(meta_path)


def get_or_create_grid(out_file: Path):
    """Obtiene la cuadrícula de ocupación desde el archivo .meta.json o la genera desde el PNG."""
    meta_path = out_file.with_suffix(".meta.json")
    if meta_path.exists():
        try:
            with open(meta_path, "r", encoding="utf-8") as f:
                data = json.load(f)
                return data.get("grid_ints", [])
        except Exception:
            pass

    if out_file.exists():
        try:
            from PIL import Image
            with Image.open(out_file) as img:
                alpha = img.split()[-1]
                grid_ints = generate_occupancy_grid(alpha)
                save_meta_grid(meta_path, grid_ints)
                return grid_ints
        except Exception as e:
            print(f"[rembg_runner] Error extrayendo grid de {out_file}: {e}", file=sys.stderr)
            return []

    return []


def update_index_file(key: str, mask_path: str, grid_ints: list):
    """Persiste el mapeo y la cuadrícula en index.json para carga instantánea en 0ms en Quickshell."""
    index_file = CACHE_DIR / "index.json"
    data = {"cache": {}, "grids": {}}
    if index_file.exists():
        try:
            with open(index_file, "r", encoding="utf-8") as f:
                data = json.load(f)
        except Exception:
            pass
    if "cache" not in data:
        data["cache"] = {}
    if "grids" not in data:
        data["grids"] = {}
    data["cache"][key] = mask_path
    if grid_ints:
        data["grids"][mask_path] = grid_ints
    tmp = index_file.with_suffix(".tmp.json")
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
        tmp.replace(index_file)
    except Exception:
        pass


def main():
    parser = argparse.ArgumentParser(description="Quickshell Rembg Mask Runner")
    parser.add_argument("--image", required=True, help="Ruta de la imagen de wallpaper")
    parser.add_argument("--model", default="birefnet-general", help="Modelo de rembg (birefnet-general, isnet-anime, isnet-general-use, u2net)")
    parser.add_argument("--invert", action="store_true", help="Invertir máscara (fondo en primer plano en lugar de sujeto)")
    parser.add_argument("--choke", type=float, default=1.5, help="Contracción de borde en píxeles (default: 1.5px para eliminar exceso)")
    parser.add_argument("--smooth", type=float, default=-1.0, help="Radio de suavizado de bordes (-1 para auto-determinar por modelo)")
    parser.add_argument("--out", default=None, help="Ruta de salida personalizada")
    parser.add_argument("--hash-only", action="store_true", help="Solo calcula y devuelve la ruta esperada según el hash")
    parser.add_argument("--force", action="store_true", help="Forzar re-generación ignorando la caché")

    args = parser.parse_args()

    log_msg(f"CLI: img='{args.image}' model='{args.model}' choke={args.choke} invert={args.invert} hash_only={args.hash_only} force={args.force}")

    img_path = clean_image_path(args.image)
    if not os.path.isfile(img_path):
        log_msg(f"ERROR: file does not exist: '{img_path}' (from raw '{args.image}')")
        print(json.dumps({
            "status": "error",
            "message": f"El archivo de imagen no existe: {img_path}"
        }))
        sys.exit(1)

    mask_hash = compute_mask_hash(img_path, args.model, args.invert, args.choke)
    cache_key = f"{img_path}:{args.model}:{int(args.invert)}:{round(args.choke, 1)}"
    
    if args.out:
        out_file = Path(clean_image_path(args.out))
    else:
        out_file = CACHE_DIR / f"mask_{mask_hash}.webp"
        legacy_png = CACHE_DIR / f"mask_{mask_hash}.png"

        # Si no existe .webp pero existe el .png antiguo, convertirlo automáticamente a .webp de alta velocidad
        if not out_file.exists() and legacy_png.exists():
            try:
                from PIL import Image
                with Image.open(legacy_png) as lim:
                    if lim.width > 3840 or lim.height > 3840:
                        ratio = min(3840 / lim.width, 3840 / lim.height)
                        lim = lim.resize((int(lim.width * ratio), int(lim.height * ratio)), Image.Resampling.LANCZOS)
                    tmp_w = out_file.with_suffix(".tmp.webp")
                    lim.save(tmp_w, format="WEBP", quality=92, method=4)
                    tmp_w.replace(out_file)
            except Exception:
                out_file = legacy_png

    log_msg(f"CACHE_CHECK: hash={mask_hash} out_file={out_file} (exists={out_file.exists()}) force={args.force}")

    # ── Ruta rápida: solo hash + existencia en disco (< 15ms, sin imports pesados) ──
    if args.hash_only:
        grid_ints = []
        if out_file.exists():
            grid_ints = get_or_create_grid(out_file)
            update_index_file(cache_key, str(out_file), grid_ints)
        log_msg(f"HASH_ONLY_EXIT: exists={out_file.exists()} path={out_file}")
        print(json.dumps({
            "status": "success",
            "hash": mask_hash,
            "mask_path": str(out_file),
            "exists": out_file.exists(),
            "model": args.model,
            "inverted": args.invert,
            "choke": args.choke,
            "grid_ints": grid_ints
        }))
        return

    # Verificar si ya existe en caché (tampoco necesita imports pesados)
    if out_file.exists() and not args.force:
        grid_ints = get_or_create_grid(out_file)
        update_index_file(cache_key, str(out_file), grid_ints)
        log_msg(f"CACHE_HIT: returning existing mask {out_file}")
        print(json.dumps({
            "status": "success",
            "hash": mask_hash,
            "mask_path": str(out_file),
            "cached": True,
            "elapsed": 0.0,
            "model": args.model,
            "inverted": args.invert,
            "choke": args.choke,
            "grid_ints": grid_ints
        }))
        return

    # ── Solo aquí se necesita rembg/torch/onnxruntime (inferencia real) ──
    ensure_venv_and_reexec()

    m_fd = None
    g_fd = None
    try:
        # 1. Candado por máscara: evita que dos procesos procesen la misma imagen a la vez
        mask_lock_file = CACHE_DIR / f".lock_{mask_hash}"
        mask_lock_file.parent.mkdir(parents=True, exist_ok=True)
        m_fd = open(mask_lock_file, "w")
        log_msg(f"LOCK: waiting for mask lock {mask_hash}...")
        fcntl.flock(m_fd, fcntl.LOCK_EX)
        log_msg(f"LOCK: acquired mask lock {mask_hash}")

        # Comprobar si mientras esperábamos el candado otro proceso ya generó la máscara
        if out_file.exists() and not args.force:
            log_msg(f"LOCK_RESOLVED: mask already generated by another process -> {out_file}")
            grid_ints = get_or_create_grid(out_file)
            update_index_file(cache_key, str(out_file), grid_ints)
            print(json.dumps({
                "status": "success",
                "hash": mask_hash,
                "mask_path": str(out_file),
                "cached": True,
                "elapsed": 0.0,
                "model": args.model,
                "inverted": args.invert,
                "choke": args.choke,
                "grid_ints": grid_ints
            }))
            return

        # 2. Candado global: en CPUs de 4 cores nunca debe correr más de 1 inferencia pesada simultánea
        GLOBAL_LOCK_FILE.parent.mkdir(parents=True, exist_ok=True)
        g_fd = open(GLOBAL_LOCK_FILE, "w")
        log_msg("GLOBAL_LOCK: waiting for global inference lock...")
        fcntl.flock(g_fd, fcntl.LOCK_EX)
        log_msg("GLOBAL_LOCK: acquired global inference lock")

        log_msg(f"INFERENCE_START: running rembg model='{args.model}' for '{img_path}' (force={args.force})")
        elapsed = process_mask(img_path, args.model, args.invert, out_file, args.force, args.smooth, args.choke)
        grid_ints = get_or_create_grid(out_file)
        update_index_file(cache_key, str(out_file), grid_ints)
        log_msg(f"INFERENCE_SUCCESS: finished in {elapsed}s -> {out_file}")
        print(json.dumps({
            "status": "success",
            "hash": mask_hash,
            "mask_path": str(out_file),
            "cached": False,
            "elapsed": elapsed,
            "model": args.model,
            "inverted": args.invert,
            "choke": args.choke,
            "grid_ints": grid_ints
        }))
    except Exception as e:
        log_msg(f"EXCEPTION: {e}\n{traceback.format_exc()}")
        print(json.dumps({
            "status": "error",
            "message": str(e),
            "model": args.model,
            "image": img_path
        }))
        sys.exit(1)
    finally:
        if g_fd:
            try:
                fcntl.flock(g_fd, fcntl.LOCK_UN)
                g_fd.close()
            except Exception:
                pass
        if m_fd:
            try:
                fcntl.flock(m_fd, fcntl.LOCK_UN)
                m_fd.close()
            except Exception:
                pass


if __name__ == "__main__":
    main()


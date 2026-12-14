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
import threading
import signal
import subprocess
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


def detect_monitors(monitor_arg: str = "") -> tuple:
    """Detecta si hay más de una pantalla activa vía hyprctl monitors."""
    mon_list = []
    focused_mon = ""
    try:
        res = subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True, timeout=1)
        if res.returncode == 0:
            data = json.loads(res.stdout)
            if isinstance(data, list):
                for m in data:
                    name = m.get("name", "")
                    if name:
                        mon_list.append(name)
                        if m.get("focused"):
                            focused_mon = name
    except Exception:
        pass

    is_multi = len(mon_list) > 1
    mon_name = monitor_arg.strip() if monitor_arg else (focused_mon if is_multi else "")
    return is_multi, mon_name


def load_i18n_strings() -> dict:
    """Carga cadenas de traducción de wallpaper.json según el idioma configurado."""
    default_strings = {
        "generating_title": "Generating cutout mask",
        "generating_body": "Generating cutout mask for %1",
        "generating_body_monitor": "Generating cutout mask for %1 (Monitor %2)",
        "cancel_button": "Cancel",
        "success_title": "Cutout mask ready",
        "success_body": "Cutout mask for %1 generated successfully",
        "cancelled_title": "Cutout cancelled",
        "cancelled_body": "Cutout mask generation was cancelled",
        "failed_title": "Cutout mask failed",
        "failed_body": "An error occurred while generating the cutout mask"
    }

    lang = ""
    conf_path = Path(os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config"))) / "cripertoshell" / "i18n.conf"
    if conf_path.exists():
        try:
            with open(conf_path, "r", encoding="utf-8") as f:
                for line in f:
                    if line.strip().startswith("language"):
                        parts = line.strip().split("=")
                        if len(parts) >= 2:
                            lang = parts[1].strip()
                            break
        except Exception:
            pass
    if not lang:
        l_env = ""
        for var in ("LC_ALL", "LC_MESSAGES", "LANGUAGE", "LANG"):
            val = os.environ.get(var, "").strip().split(":")[0].split(".")[0].split("@")[0].replace("-", "_").lower()
            if val and val not in ("c", "posix"):
                l_env = val
                break
        if l_env in ("es_ar", "es_uy", "es_py", "es_bo", "es_cl", "es_419", "es_mx", "es_pe", "es_ec", "es_co", "es_ve"):
            lang = "es_ar"
        elif l_env.startswith("es"):
            lang = "es_es"
        elif l_env == "en_ca":
            lang = "en_ca"
        else:
            for code in ["en", "de", "fr", "ja", "ko", "pt", "ru", "th", "vi", "zh", "hi"]:
                if l_env == code or l_env.startswith(code + "_"):
                    lang = code
                    break
    if not lang:
        lang = "en"

    lang_dir = Path(__file__).resolve().parent.parent.parent / "languages"
    lang_file = lang_dir / lang / "wallpaper.json"
    if not lang_file.exists():
        lang_file = lang_dir / "en" / "wallpaper.json"

    if lang_file.exists():
        try:
            with open(lang_file, "r", encoding="utf-8") as f:
                data = json.load(f)
                if "mask" in data and isinstance(data["mask"], dict):
                    default_strings.update(data["mask"])
        except Exception as e:
            log_msg(f"load_i18n_strings error: {e}")

    return default_strings


def _progress_file_path() -> Path:
    """Devuelve la ruta del archivo atómico de progreso compartido entre procesos."""
    rt_dir = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if rt_dir and os.path.isdir(rt_dir):
        return Path(rt_dir) / "qs_rembg_progress.json"
    user_tag = os.environ.get("USER") or str(os.getuid())
    return Path(f"/dev/shm/qs_rembg_progress_{user_tag}.json")


class RembgNotificationHelper:
    """Gestiona la notificación de progreso D-Bus, estado de progreso compartido y cancelación."""

    def __init__(
        self,
        image_path: str,
        monitor: str = "",
        disabled: bool = False,
        model: str = "birefnet-general",
        invert: bool = False,
        choke: float = 1.5,
        progress_stderr: bool = False,
    ):
        self.disabled = disabled
        self.nid = 0
        self.is_cancelled = False
        self.bus = None
        self.notifs = None
        self.sub = None
        self.loop = None
        self.loop_thread = None
        self.ticker = None
        self.ticker_stop = None
        self.current_progress = 5
        self.image_path = image_path
        self.filename = os.path.basename(image_path)
        self.monitor = monitor.strip()
        self.model = model
        self.effective_model = model
        self.invert = bool(invert)
        self.choke = float(choke)
        self.progress_stderr = bool(progress_stderr)
        self.progress_file = _progress_file_path()
        self._state_lock = threading.RLock()

        try:
            self.i18n = load_i18n_strings()
        except Exception as e:
            log_msg(f"RembgNotificationHelper i18n load failed: {e}")
            self.i18n = {}
        try:
            self.is_multi, self.detected_mon = detect_monitors(self.monitor)
        except Exception:
            self.is_multi, self.detected_mon = False, self.monitor

        if self.disabled:
            return

        try:
            self._connect_dbus()
        except Exception as e:
            log_msg(f"RembgNotificationHelper init failed: {e}")
            self.disabled = True

    def set_effective_model(self, model_name: str):
        if model_name:
            self.effective_model = model_name

    def _emit_progress_state(
        self,
        status: str,
        percent: int,
        title: str,
        body: str,
        mask_path: str = "",
        error_msg: str = "",
    ):
        payload = {
            "status": status,
            "progress": max(0, min(100, int(percent))),
            "title": title,
            "body": body,
            "image": self.image_path,
            "filename": self.filename,
            "monitor": self.detected_mon or self.monitor,
            "model": self.model,
            "effective_model": self.effective_model,
            "invert": self.invert,
            "choke": round(self.choke, 1),
            "mask_path": mask_path,
            "error": error_msg,
            "pid": os.getpid(),
            "updated_at": round(time.time(), 3),
        }
        acquired = self._state_lock.acquire(timeout=0.3)
        try:
            encoded = json.dumps(payload, ensure_ascii=False)
            try:
                self.progress_file.parent.mkdir(parents=True, exist_ok=True)
                tmp_file = self.progress_file.with_name(
                    f".{self.progress_file.name}.{os.getpid()}.{threading.get_ident()}.tmp"
                )
                with open(tmp_file, "w", encoding="utf-8") as pf:
                    pf.write(encoded)
                os.replace(tmp_file, self.progress_file)
            except Exception as e:
                log_msg(f"RembgNotificationHelper: progress file write failed: {e}")

            if self.progress_stderr:
                try:
                    sys.stderr.write(f"QS_PROGRESS:{encoded}\n")
                    sys.stderr.flush()
                except Exception:
                    pass
        finally:
            if acquired:
                self._state_lock.release()

    def _connect_dbus(self):
        from pydbus import SessionBus
        from gi.repository import GLib

        self.bus = SessionBus()
        self.notifs = self.bus.get("org.freedesktop.Notifications", "/org/freedesktop/Notifications")

        self.loop = GLib.MainLoop()
        self.loop_thread = threading.Thread(target=self.loop.run, daemon=True)
        self.loop_thread.start()

        def on_action(action_nid, action_key):
            if action_nid == self.nid and action_key == "cancel":
                log_msg(f"RembgNotificationHelper: 'cancel' clicked for notif {self.nid}")
                self.is_cancelled = True
                # Disparar SIGTERM al proceso para abortar la ejecución inmediatamente
                os.kill(os.getpid(), signal.SIGTERM)

        self.sub = self.notifs.ActionInvoked.connect(on_action)

    def _get_generating_body(self) -> str:
        if self.is_multi and self.detected_mon:
            tmpl = self.i18n.get("generating_body_monitor", "Se está generando la máscara de recorte para %1 (Monitor %2)")
            return tmpl.replace("%1", self.filename).replace("%2", self.detected_mon)
        tmpl = self.i18n.get("generating_body", "Se está generando la máscara de recorte para %1")
        return tmpl.replace("%1", self.filename)

    def start(self):
        title = self.i18n.get("generating_title", "Generando máscara de recorte")
        body = self._get_generating_body()
        self.current_progress = 5
        self._emit_progress_state("generating", 5, title, body)

        if self.disabled or not self.notifs:
            return
        try:
            from gi.repository import GLib
            cancel_label = self.i18n.get("cancel_button", "Cancelar")

            self.nid = self.notifs.Notify(
                "Quickshell",
                0,
                "preferences-desktop-wallpaper",
                title,
                body,
                ["cancel", cancel_label],
                {"value": GLib.Variant("i", 5)},
                0  # Nunca expira automáticamente mientras se procesa
            )
            log_msg(f"RembgNotificationHelper: Notification started with ID {self.nid}")
        except Exception as e:
            log_msg(f"RembgNotificationHelper: start() error: {e}")

    def update_progress(self, percent: int):
        if self.is_cancelled:
            return
        self.current_progress = max(0, min(100, int(percent)))
        title = self.i18n.get("generating_title", "Generando máscara de recorte")
        body = self._get_generating_body()
        self._emit_progress_state("generating", self.current_progress, title, body)

        if self.disabled or not self.notifs or self.nid == 0:
            return
        try:
            from gi.repository import GLib
            cancel_label = self.i18n.get("cancel_button", "Cancelar")

            new_nid = self.notifs.Notify(
                "Quickshell",
                self.nid,
                "preferences-desktop-wallpaper",
                title,
                body,
                ["cancel", cancel_label],
                {"value": GLib.Variant("i", self.current_progress)},
                0
            )
            if new_nid:
                self.nid = new_nid
        except Exception as e:
            log_msg(f"RembgNotificationHelper: update_progress({percent}) error: {e}")

    def start_inference_ticker(self, start_val=25, end_val=75, step_interval=0.7):
        """Avanza la barra suavemente durante la inferencia ONNX que bloquea el hilo principal."""
        self.ticker_stop = threading.Event()

        def _tick():
            val = start_val
            while not self.ticker_stop.wait(step_interval):
                if val < end_val:
                    val += 2
                    self.update_progress(val)
                else:
                    break

        self.ticker = threading.Thread(target=_tick, daemon=True)
        self.ticker.start()

    def stop_inference_ticker(self):
        if self.ticker_stop:
            self.ticker_stop.set()
        if self.ticker and self.ticker.is_alive():
            self.ticker.join(timeout=0.5)

    def finish_success(self, mask_path: str = ""):
        self.stop_inference_ticker()
        title = self.i18n.get("success_title", "Máscara de recorte lista")
        body = self.i18n.get("success_body", "La máscara de recorte para %1 se generó con éxito").replace("%1", self.filename)
        self.current_progress = 100
        self._emit_progress_state("success", 100, title, body, mask_path=mask_path)

        if self.disabled or not self.notifs:
            self.cleanup()
            return
        try:
            from gi.repository import GLib
            new_nid = self.notifs.Notify(
                "Quickshell",
                self.nid,
                "preferences-desktop-wallpaper",
                title,
                body,
                [],
                {"value": GLib.Variant("i", 100)},
                2500  # Cierre automático tras 2.5s
            )
            if new_nid:
                self.nid = new_nid
            log_msg(f"RembgNotificationHelper: Finished SUCCESS for notif {self.nid}")
        except Exception as e:
            log_msg(f"RembgNotificationHelper: finish_success error: {e}")
        self.cleanup()

    def finish_cancelled(self):
        self.stop_inference_ticker()
        title = self.i18n.get("cancelled_title", "Recorte cancelado")
        body = self.i18n.get("cancelled_body", "Se canceló la generación de la máscara de recorte")
        self._emit_progress_state("cancelled", self.current_progress, title, body)

        if self.disabled or not self.notifs:
            self.cleanup()
            return
        try:
            self.notifs.Notify(
                "Quickshell",
                0,
                "dialog-information",
                title,
                body,
                [],
                {},
                2500
            )
            log_msg("RembgNotificationHelper: Finished CANCELLED")
        except Exception as e:
            log_msg(f"RembgNotificationHelper: finish_cancelled error: {e}")
        self.cleanup()

    def finish_failed(self, error_msg: str = ""):
        self.stop_inference_ticker()
        title = self.i18n.get("failed_title", "Fallo en máscara de recorte")
        body = self.i18n.get("failed_body", "Ocurrió un error al generar la máscara de recorte")
        self._emit_progress_state("failed", self.current_progress, title, body, error_msg=error_msg)

        if self.disabled or not self.notifs:
            self.cleanup()
            return
        try:
            new_nid = self.notifs.Notify(
                "Quickshell",
                self.nid,
                "dialog-error",
                title,
                body,
                [],
                {},
                4000
            )
            if new_nid:
                self.nid = new_nid
            log_msg(f"RembgNotificationHelper: Finished FAILED ({error_msg})")
        except Exception as e:
            log_msg(f"RembgNotificationHelper: finish_failed error: {e}")
        self.cleanup()

    def cleanup(self):
        try:
            if self.sub:
                self.sub.disconnect()
                self.sub = None
        except Exception:
            pass
        try:
            if self.loop:
                self.loop.quit()
                self.loop = None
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
        os.execv(str(VENV_PYTHON), [str(VENV_PYTHON), "-B"] + sys.argv)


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


def _read_meminfo_mib() -> tuple[int, int]:
    """Devuelve (mem_total_mib, mem_available_mib) leyendo /proc/meminfo."""
    total_kib = 0
    avail_kib = 0
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("MemTotal:"):
                    total_kib = int(line.split()[1])
                elif line.startswith("MemAvailable:"):
                    avail_kib = int(line.split()[1])
                if total_kib and avail_kib:
                    break
    except Exception:
        pass
    return total_kib // 1024, avail_kib // 1024


def _resolve_memory_safe_model(model_name: str) -> str:
    """Evita OOM en equipos/VMs con RAM justa degradando modelos pesados si es necesario."""
    total_mib, avail_mib = _read_meminfo_mib()
    if total_mib <= 0 and avail_mib <= 0:
        return model_name

    # birefnet-general supera 5-7 GiB pico en ONNXRuntime y dispara el OOM killer en sistemas de <= 8 GiB
    if model_name == "birefnet-general":
        if (0 < total_mib < 11500) or (0 < avail_mib < 4500):
            if 0 < avail_mib < 1800:
                log_msg(f"MEMORY_GUARD: RAM ajustada (total={total_mib} MiB, avail={avail_mib} MiB); usando u2netp en lugar de {model_name}")
                return "u2netp"
            log_msg(f"MEMORY_GUARD: RAM ajustada (total={total_mib} MiB, avail={avail_mib} MiB); usando isnet-general-use en lugar de {model_name}")
            return "isnet-general-use"

    if model_name in ("isnet-general-use", "isnet-anime") and 0 < avail_mib < 1200:
        log_msg(f"MEMORY_GUARD: RAM libre muy baja ({avail_mib} MiB); usando u2netp en lugar de {model_name}")
        return "u2netp"

    return model_name


def process_mask(image_path: str, model_name: str, invert: bool, out_path: Path, force: bool = False, smooth_radius: float = -1.0, choke: float = 1.5, notif_helper=None):
    """Ejecuta rembg, calibra bordes para eliminar pixelación y exceso de tamaño (+2px), y guarda la máscara en disco."""
    t0 = time.time()
    effective_model = _resolve_memory_safe_model(model_name)
    if notif_helper:
        notif_helper.set_effective_model(effective_model)
    log_msg(f"process_mask: START image={image_path} requested_model={model_name} effective_model={effective_model} choke={choke} invert={invert} out={out_path}")

    from PIL import Image, ImageChops, ImageFilter
    import numpy as np
    from rembg import remove, new_session

    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    out_path.parent.mkdir(parents=True, exist_ok=True)

    if notif_helper:
        notif_helper.update_progress(10)

    # Limitar arena de memoria y threads en ONNXRuntime para evitar picos OOM
    sess_opts = None
    try:
        import onnxruntime as ort
        sess_opts = ort.SessionOptions()
        sess_opts.enable_cpu_mem_arena = False
        sess_opts.enable_mem_pattern = False
        sess_opts.intra_op_num_threads = max(1, min(4, _cpu_count // 2 or 1))
        sess_opts.inter_op_num_threads = 1
    except Exception:
        sess_opts = None

    # Iniciar sesión de inferencia rembg
    log_msg(f"process_mask: loading session for model '{effective_model}'...")
    try:
        if sess_opts is not None:
            session = new_session(effective_model, sess_options=sess_opts)
        else:
            session = new_session(effective_model)
    except TypeError:
        session = new_session(effective_model)

    if notif_helper:
        notif_helper.update_progress(20)

    input_img = Image.open(image_path)
    log_msg(f"process_mask: image loaded, size={input_img.size}, mode={input_img.mode}")
    # Pre-limitar resolución de entrada a <= 3840px antes de inferencia para ahorrar RAM
    if input_img.width > 3840 or input_img.height > 3840:
        ratio = min(3840 / input_img.width, 3840 / input_img.height)
        input_img = input_img.resize((max(10, int(input_img.width * ratio)), max(10, int(input_img.height * ratio))), Image.Resampling.LANCZOS)
    # Si la imagen no está en RGB/RGBA, convertir
    if input_img.mode not in ("RGB", "RGBA"):
        input_img = input_img.convert("RGB")

    # Obtener recorte RGBA
    log_msg(f"process_mask: running rembg inference remove()...")
    if notif_helper:
        notif_helper.start_inference_ticker(start_val=25, end_val=75, step_interval=0.7)

    cutout = remove(input_img, session=session)

    if notif_helper:
        notif_helper.stop_inference_ticker()
        notif_helper.update_progress(78)

    log_msg(f"process_mask: rembg remove() completed")

    # Extraer canal alpha generado por el modelo
    alpha = cutout.split()[-1]

    # Invertir máscara si se solicitó
    if invert:
        alpha = ImageChops.invert(alpha)

    if notif_helper:
        notif_helper.update_progress(82)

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

    if notif_helper:
        notif_helper.update_progress(88)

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

    if notif_helper:
        notif_helper.update_progress(92)

    # Escritura atómica vía archivo temporal en formato WebP (o PNG si se solicitó explícitamente)
    is_png = out_path.suffix.lower() == ".png"
    tmp_out = out_path.with_suffix(".tmp.png" if is_png else ".tmp.webp")
    if is_png:
        final_img.save(tmp_out, format="PNG", optimize=False)
    else:
        final_img.save(tmp_out, format="WEBP", quality=92, method=4)
    tmp_out.replace(out_path)
    log_msg(f"process_mask: SUCCESS written to {out_path} (size={final_img.size})")

    if notif_helper:
        notif_helper.update_progress(96)

    # Generar y guardar cuadrícula de ocupación para consultas de oclusión en tiempo real
    try:
        grid_ints = generate_occupancy_grid(alpha)
        save_meta_grid(out_path.with_suffix(".meta.json"), grid_ints)
    except Exception as e:
        log_msg(f"process_mask: warning generating occupancy grid: {e}")
        print(f"[rembg_runner] Error generando occupancy grid: {e}", file=sys.stderr)

    if notif_helper:
        notif_helper.update_progress(99)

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
    parser.add_argument("--monitor", default="", help="Nombre del monitor destino para notificaciones y contexto")
    parser.add_argument("--no-notify", action="store_true", help="Desactiva notificaciones de escritorio")
    parser.add_argument("--progress-stderr", action="store_true", help="Emite líneas QS_PROGRESS:<json> en stderr")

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

        notif_helper = None
        try:
            notif_helper = RembgNotificationHelper(
                img_path,
                monitor=args.monitor,
                disabled=args.no_notify,
                model=args.model,
                invert=args.invert,
                choke=args.choke,
                progress_stderr=args.progress_stderr,
            )
            notif_helper.start()
        except Exception as e:
            log_msg(f"Could not start notif_helper: {e}")

        # Configurar manejador de señales para cancelación limpia
        def handle_signal(sig, frame):
            log_msg(f"Signal {sig} received in rembg_runner! Aborting...")
            if notif_helper:
                notif_helper.finish_cancelled()
            # Eliminar archivo temporal si existe
            try:
                tmp_w = out_file.with_suffix(".tmp.webp")
                if tmp_w.exists():
                    tmp_w.unlink()
                tmp_p = out_file.with_suffix(".tmp.png")
                if tmp_p.exists():
                    tmp_p.unlink()
            except Exception:
                pass
            # Limpiar pidfile si es de este proceso
            try:
                rt_dir = os.environ.get("XDG_RUNTIME_DIR")
                if rt_dir and os.path.isdir(rt_dir):
                    pid_f = Path(rt_dir) / "qs_rembg.pid"
                else:
                    user_tag = os.environ.get("USER") or str(os.getuid())
                    pid_f = Path(f"/dev/shm/qs_rembg_{user_tag}.pid")
                if pid_f.exists():
                    with open(pid_f, "r") as pf:
                        if pf.read().strip() == str(os.getpid()):
                            pid_f.unlink()
            except Exception:
                pass
            sys.exit(130)

        signal.signal(signal.SIGTERM, handle_signal)
        signal.signal(signal.SIGINT, handle_signal)

        log_msg(f"INFERENCE_START: running rembg model='{args.model}' for '{img_path}' (force={args.force})")
        elapsed = process_mask(img_path, args.model, args.invert, out_file, args.force, args.smooth, args.choke, notif_helper=notif_helper)
        grid_ints = get_or_create_grid(out_file)
        update_index_file(cache_key, str(out_file), grid_ints)
        if notif_helper:
            notif_helper.finish_success(str(out_file))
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
        if notif_helper:
            notif_helper.finish_failed(str(e))
        print(json.dumps({
            "status": "error",
            "message": str(e),
            "model": args.model,
            "image": img_path
        }))
        sys.exit(1)
    finally:
        if notif_helper:
            notif_helper.cleanup()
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


#!/usr/bin/env -S python3 -B
# -*- coding: utf-8 -*-

import sys
sys.dont_write_bytecode = True

import json
import os
import re
from pathlib import Path

# Color codes for terminal output
COLOR_RESET = "\033[0m"
COLOR_BOLD = "\033[1m"
COLOR_GREEN = "\033[32m"
COLOR_YELLOW = "\033[33m"
COLOR_RED = "\033[31m"
COLOR_BLUE = "\033[34m"
COLOR_CYAN = "\033[36m"

# Non-Latin script languages where plain English UI words must be translated unless
# they are strictly technical acronyms, product names, unit tags, or format patterns.
NON_LATIN_LANGS = {"ja", "ko", "zh", "ru", "hi", "th"}

# Universal technical terms, brands, acronyms, hardware labels, or pure formats
# that are legitimately identical to English across all languages.
ALLOW_TECH_EXACT = {
    "Wi-Fi", "WiFi", "WiFi Direct (P2P)", "Wi-Fi Direct (P2P)", "Bluetooth",
    "Hyprland", "Hyprland Wiki", "Quickshell", "QS", "Dotfiles",
    "DPMS", "IPv4", "IPv6", "IP / DNS", "MTU", "VPN", "WireGuard", "Ethernet",
    "RAM", "CPU", "GPU", "BIOS", "UEFI", "SSD", "HDD", "NVMe", "DMI", "PCI",
    "USB", "VRR", "HDR", "HDR (EDID)", "EDID", "sRGB", "Adobe", "Wide",
    "Gamma", "OSD", "LRCLIB", "MP4", "MKV", "GIF", "PNG", "SVG", "JSON",
    "AUR (yay)", "AUR (paru)", "Pacman", "Flatpak", "Fastfetch", "Btop", "Cava",
    "ZRAM", "Slot", "Squircle", "Dual Kawase", "Dual Kawase (Standard)",
    "Vibrancy", "Blur", "Liquid Glass", "Acrylic", "Aurora Borealis", "Frost",
    "CPU %", "RAM %", "24h (hh:mm)", "12h AM/PM", "47.2°C", "qs-reload",
    "Studio [fx] ·", "Ok", "OK", "Auto", "Zoom", "Wayland", "XWayland",
    "Bitdepth", "Fullscreen", "Gaming", "Normal", "Global", "Pin", "PIN",
    "Preset", "Game Overlay", "Dock", "Overline", "Lockscreen",
    "Normal", "90°", "180°", "270°", "15 min", "30 min", "km/h", "m/s", "mph",
    "default_preset", "login_name", "HomeNetwork · 72 Mbps", "CripertoShell",
    "8-bit", "10-bit (HDR)", "MIC ON", "REC", "STAPM %1W · Slow %2W · Fast %3W",
    "Ctrl", "Alt", "Shift", "Super", "Tab", "Enter", "Esc", "Del", "Space",
    "Audio", "General", "Shaders", "FPS", "Hz", "nits", "px", "ms", "dB",
    "1920x1080", "0x0", "0.00", "0.5x", "1.0x", "2.0x", "100%",
    "yande.re", "Konachan", "Safebooru", "Danbooru", "Wallhaven",
    "Caps Lock", "Kitchen Sink", "Tomas", "Swap", "BT Off",
    "Vertical (hh/mm)",
}

# Cognates / legitimate identical words shared among Latin-script languages
# (only applied when lang not in NON_LATIN_LANGS).
ALLOW_LATIN_COGNATES = {
    "General", "Normal", "Global", "Simple", "Horizontal", "Vertical", "Total",
    "CAPTION UPPERCASE · LETTER SPACING 1.5",
    "Ex: isPlaying ? accent : muted",
    "Ex: sin(time * 2) * 10",
    "Visible", "Status", "Position", "Mode", "Menu", "Submenu", "Layout",
    "Cursor", "Zoom", "Zoom (%)", "Saturation", "Contrast", "Scale", "Focus",
    "Text", "Name", "Version", "Architecture", "Documentation", "Discussions",
    "Applications", "Notifications", "Animations", "Modules", "Interface",
    "Vibration", "Saturation", "Parallax", "Distribution", "Standard", "Control",
    "Format", "Preview", "Preview — {name}", "Codecs", "Adapter", "Region",
    "Celsius (°C)", "Fahrenheit (°F)", "15 minutes", "1 hour", "2 hours",
    "Documents", "Downloads", "Videos", "Public", "Latitude", "Longitude",
    "Monochrome", "Neutral", "Vibrant", "Gateway", "Direction", "Min", "min",
    "Volume", "Sockets", "Type", "Exit Code", "Timeout (8s)", "Error: {msg}",
    "Layout '{code}'", "Images:*.png:*.jpg:*.jpeg:*.webp:*.bmp:*.gif",
    "Multi-Monitor", "Auto DND", "Pseudotile (Dwindle)", "Auto HDR",
    "Ambient (macOS)", "System (Qt / GTK)", "Dual Kawase (Standard)",
    "Administrateur", "Administrator", "Microphone", "Apps", "Videos",
    "System", "Via EDID", "Normal (Tonal Spot)", "10-bit (HDR)", "8-bit",
    "Secure Boot", "VRR (Adaptive Sync)", "Workspaces", "Gaps (px)",
    "Default", "Custom", "Auto-hide", "Active", "Inactive", "Error",
    "Anime / Illustration (ISNet HD)", "Notifications (notifCount)",
}

# Files intentionally left with English identifiers/keywords (e.g. CLDR emoji names)
SKIP_UNTRANSLATED_FILES = {"emoji.json"}


def print_banner():
    print(f"{COLOR_BOLD}{COLOR_CYAN}==================================================")
    print("      QUICKSHELL TRANSLATION VALIDATOR            ")
    print(f"=================================================={COLOR_RESET}\n")


def get_all_keys_and_vals(data, prefix=""):
    """Recursively extracts all dot-separated key paths and values from a JSON structure."""
    items = {}
    if isinstance(data, dict):
        for k, v in data.items():
            full_key = f"{prefix}.{k}" if prefix else k
            items.update(get_all_keys_and_vals(v, full_key))
    elif isinstance(data, list):
        for idx, item in enumerate(data):
            full_key = f"{prefix}[{idx}]"
            items.update(get_all_keys_and_vals(item, full_key))
    else:
        items[prefix] = data
    return items


def load_language_translations(lang_dir):
    """Loads all JSON files in the language directory and flattens their keys, plus raw trees."""
    translations = {}
    trees = {}
    errors = []

    if not os.path.isdir(lang_dir):
        return translations, trees, [f"Directory {lang_dir} does not exist"]

    for filename in sorted(os.listdir(lang_dir)):
        if filename.endswith(".json"):
            filepath = os.path.join(lang_dir, filename)
            file_prefix = filename[:-5]
            try:
                with open(filepath, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    trees[file_prefix] = data
                    translations.update(get_all_keys_and_vals(data, file_prefix))
            except json.JSONDecodeError as jde:
                errors.append(f"{filename}: Syntax Error (JSON) -> {jde}")
            except Exception as e:
                errors.append(f"{filename}: Error reading file -> {e}")

    return translations, trees, errors


def lookup_tree(trees, dotted_key):
    cur = trees
    for part in dotted_key.split("."):
        if isinstance(cur, dict) and part in cur:
            cur = cur[part]
        else:
            return None
    return cur


def scan_code_references(shell_root, en_trees):
    """Verify every literal I18n.t / I18n.tArr / qs_t reference in source code resolves cleanly in EN."""
    issues = []
    # Match literal string keys that do not end with a dot (prefix concatenation like layouts. + code)
    qml_re = re.compile(r'\bI18n\.(tArr|t)\(\s*"([^"]+)"')
    sh_re = re.compile(r'\bqs_t\s+"([^"]+)"')

    for ext in ("*.qml", "*.js", "*.sh"):
        for path in sorted(shell_root.rglob(ext)):
            rel = path.relative_to(shell_root)
            # Skip build artifacts / virtualenvs / node_modules
            if any(p in rel.parts for p in ("target", ".git", "rembg_venv", "bin", "languages")):
                continue
            try:
                lines = path.read_text(encoding="utf-8").splitlines()
            except Exception:
                continue
            for idx, line in enumerate(lines, 1):
                for m in qml_re.finditer(line):
                    fn, key = m.group(1), m.group(2)
                    if key.endswith(".") or "{" in key:
                        continue
                    val = lookup_tree(en_trees, key)
                    if val is None:
                        issues.append(f"{rel}:{idx}: missing EN key '{key}' in I18n.{fn}()")
                    elif fn == "t" and not isinstance(val, str):
                        issues.append(f"{rel}:{idx}: I18n.t('{key}') targets {type(val).__name__}, expected string")
                    elif fn == "tArr" and not isinstance(val, list):
                        issues.append(f"{rel}:{idx}: I18n.tArr('{key}') targets {type(val).__name__}, expected array")

                if path.suffix == ".sh":
                    for m in sh_re.finditer(line):
                        key = m.group(1)
                        if key.endswith(".") or "$" in key:
                            continue
                        val = lookup_tree(en_trees, key)
                        if val is None:
                            issues.append(f"{rel}:{idx}: missing EN key '{key}' in qs_t")
                        elif not isinstance(val, str):
                            issues.append(f"{rel}:{idx}: qs_t '{key}' targets {type(val).__name__}, expected string")
    return issues


def is_suspicious_untranslated(en_val, lang_val, lang_code, key_path):
    """Detect untranslated strings copied verbatim from English."""
    file_prefix = key_path.split(".", 1)[0] + ".json"
    if file_prefix in SKIP_UNTRANSLATED_FILES:
        return False
    if not isinstance(en_val, str) or not isinstance(lang_val, str):
        return False
    if lang_val != en_val:
        return False

    s = en_val.strip()
    if len(s) <= 2:
        return False
    # Ignore pure numbers, symbols, placeholders, units, shortcuts
    if re.match(r'^[\d\s\W%°+\-*/.,:;()\[\]{}|!?@#&_=<>~]+$', s):
        return False
    if s in ALLOW_TECH_EXACT:
        return False
    # Ignore strings that look like key/shortcut combos or technical examples like "24px", "100 ms", "0.5x"
    if re.match(r'^[\d.]+\s*(px|ms|fps|hz|nits|mb|gb|kb|%|°|x|s|m|h)$', s, re.IGNORECASE):
        return False
    if re.match(r'^[A-Z0-9_+/\- ]{1,12}$', s):
        return False

    if lang_code not in NON_LATIN_LANGS and s in ALLOW_LATIN_COGNATES:
        return False

    # Multi-word English UI phrases (e.g. "Active window opacity", "SDR Brightness in HDR")
    # or single non-allowlisted English words in non-Latin languages.
    words = re.findall(r'[A-Za-z]{2,}', s)
    if not words:
        return False
    if lang_code in NON_LATIN_LANGS:
        return True
    # For Latin languages, flag multi-word English phrases unless cognated
    return len(words) >= 2


def main():
    print_banner()

    languages_dir = os.path.dirname(os.path.abspath(__file__))
    shell_root = Path(languages_dir).parent
    en_dir = os.path.join(languages_dir, "en")
    meta_file = os.path.join(languages_dir, "meta.json")

    if not os.path.isdir(en_dir):
        print(f"{COLOR_RED}[FATAL]{COLOR_RESET} Base English directory ('en/') not found at {en_dir}.")
        sys.exit(1)

    print(f"{COLOR_BLUE}[INFO]{COLOR_RESET} Loading English reference keys as master template...")
    en_keys, en_trees, en_errors = load_language_translations(en_dir)

    if en_errors:
        print(f"{COLOR_RED}[ERROR]{COLOR_RESET} English translation files contain errors:")
        for err in en_errors:
            print(f"  - {err}")
        sys.exit(1)

    total_en_keys = len(en_keys)
    print(f"{COLOR_GREEN}[SUCCESS]{COLOR_RESET} Loaded reference template. Total strings: {COLOR_BOLD}{total_en_keys}{COLOR_RESET}\n")

    # Scan QML/JS/SH code references against EN catalog
    code_issues = scan_code_references(shell_root, en_trees)
    failed = False
    if code_issues:
        print(f"{COLOR_RED}[ERROR]{COLOR_RESET} Invalid i18n references in source code ({len(code_issues)}):")
        for issue in code_issues:
            print(f"  - {issue}")
        print()
        failed = True
    else:
        print(f"{COLOR_GREEN}[OK]{COLOR_RESET} All static QML/SH i18n references resolve cleanly in EN.\n")

    languages = {}
    if os.path.exists(meta_file):
        try:
            with open(meta_file, "r", encoding="utf-8") as f:
                meta_data = json.load(f)
                for lang in meta_data.get("languages", []):
                    code = lang.get("code")
                    name = lang.get("name")
                    if code:
                        languages[code] = name
        except Exception as e:
            print(f"{COLOR_YELLOW}[WARNING]{COLOR_RESET} Could not parse meta.json ({e}). Auto-discovering directories instead.")

    if not languages:
        for item in os.listdir(languages_dir):
            item_path = os.path.join(languages_dir, item)
            if os.path.isdir(item_path) and len(item) >= 2 and not item.startswith("_") and item != "en":
                languages[item] = item.upper()

    for code, name in sorted(languages.items()):
        if code == "en":
            continue

        print(f"{COLOR_BOLD}{COLOR_CYAN}--------------------------------------------------")
        print(f" Checking: {name} ({code})")
        print(f"--------------------------------------------------{COLOR_RESET}")

        lang_dir = os.path.join(languages_dir, code)
        lang_keys, _, lang_errors = load_language_translations(lang_dir)

        if lang_errors:
            print(f"  {COLOR_RED}✗ Syntax errors detected in translation files:{COLOR_RESET}")
            for err in lang_errors:
                print(f"    - {err}")
            failed = True
            continue

        missing_keys = [(k, v) for k, v in en_keys.items() if k not in lang_keys]
        extra_keys = [k for k in lang_keys.keys() if k not in en_keys]

        untranslated = []
        if not code.startswith("en"):
            for k, en_v in en_keys.items():
                if k in lang_keys and is_suspicious_untranslated(en_v, lang_keys[k], code, k):
                    untranslated.append((k, en_v))

        if not missing_keys and not extra_keys and not untranslated:
            print(f"  {COLOR_GREEN}✓ Complete and fully translated! (All {total_en_keys} keys present){COLOR_RESET}")
        else:
            if missing_keys:
                print(f"  {COLOR_RED}✗ Missing translations ({len(missing_keys)} keys):{COLOR_RESET}")
                files_missing = {}
                for key, val in missing_keys:
                    parts = key.split(".", 1)
                    filename = parts[0] + ".json"
                    key_path = parts[1] if len(parts) > 1 else key
                    files_missing.setdefault(filename, []).append((key_path, val))

                for filename, keys in sorted(files_missing.items()):
                    print(f"    {COLOR_BOLD}{filename}:{COLOR_RESET}")
                    for key_path, val in keys:
                        val_str = str(val)
                        if len(val_str) > 50:
                            val_str = val_str[:47] + "..."
                        print(f"      - {COLOR_YELLOW}{key_path}{COLOR_RESET} (EN: '{val_str}')")
                failed = True

            if untranslated:
                print(f"  {COLOR_RED}✗ Untranslated strings identical to English ({len(untranslated)} keys):{COLOR_RESET}")
                for key, val in untranslated[:25]:
                    val_str = str(val)
                    if len(val_str) > 50:
                        val_str = val_str[:47] + "..."
                    print(f"      - {COLOR_YELLOW}{key}{COLOR_RESET} (still '{val_str}')")
                if len(untranslated) > 25:
                    print(f"      ... and {len(untranslated) - 25} more")
                failed = True

            if extra_keys:
                print(f"  {COLOR_YELLOW}! Extra keys not present in English reference ({len(extra_keys)} keys):{COLOR_RESET}")
                for key in sorted(extra_keys):
                    print(f"      - {key}")

        print()

    print(f"{COLOR_BOLD}{COLOR_CYAN}=================================================={COLOR_RESET}")
    if failed:
        print(f"{COLOR_RED}{COLOR_BOLD}   VALIDATION FAILED: Some languages have issues!  {COLOR_RESET}")
        sys.exit(1)
    else:
        print(f"{COLOR_GREEN}{COLOR_BOLD}   VALIDATION SUCCESSFUL: All languages are 100% OK! {COLOR_RESET}")
        sys.exit(0)


if __name__ == "__main__":
    main()

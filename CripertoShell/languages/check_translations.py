#!/usr/bin/env -S python3 -B
# -*- coding: utf-8 -*-

import sys
sys.dont_write_bytecode = True

import os
import json
import sys

# Color codes for terminal output
COLOR_RESET = "\033[0m"
COLOR_BOLD = "\033[1m"
COLOR_GREEN = "\033[32m"
COLOR_YELLOW = "\033[33m"
COLOR_RED = "\033[31m"
COLOR_BLUE = "\033[34m"
COLOR_CYAN = "\033[36m"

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
    """Loads all JSON files in the language directory and flattens their keys."""
    translations = {}
    errors = []
    
    if not os.path.isdir(lang_dir):
        return translations, [f"Directory {lang_dir} does not exist"]

    for filename in sorted(os.listdir(lang_dir)):
        if filename.endswith(".json"):
            filepath = os.path.join(lang_dir, filename)
            file_prefix = filename[:-5]
            try:
                with open(filepath, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    translations.update(get_all_keys_and_vals(data, file_prefix))
            except json.JSONDecodeError as jde:
                errors.append(f"{filename}: Syntax Error (JSON) -> {jde}")
            except Exception as e:
                errors.append(f"{filename}: Error reading file -> {e}")
                
    return translations, errors

def main():
    print_banner()
    
    # Locate base languages directory
    languages_dir = os.path.dirname(os.path.abspath(__file__))
    en_dir = os.path.join(languages_dir, "en")
    meta_file = os.path.join(languages_dir, "meta.json")
    
    # 1. Load baseline (English)
    if not os.path.isdir(en_dir):
        print(f"{COLOR_RED}[FATAL]{COLOR_RESET} Base English directory ('en/') not found at {en_dir}.")
        sys.exit(1)
        
    print(f"{COLOR_BLUE}[INFO]{COLOR_RESET} Loading English reference keys as master template...")
    en_keys, en_errors = load_language_translations(en_dir)
    
    if en_errors:
        print(f"{COLOR_RED}[ERROR]{COLOR_RESET} English translation files contain errors:")
        for err in en_errors:
            print(f"  - {err}")
        sys.exit(1)
        
    total_en_keys = len(en_keys)
    print(f"{COLOR_GREEN}[SUCCESS]{COLOR_RESET} Loaded reference template. Total strings: {COLOR_BOLD}{total_en_keys}{COLOR_RESET}\n")

    # 2. Get active languages list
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

    # Auto-discover directories if meta.json failed or was empty
    if not languages:
        for item in os.listdir(languages_dir):
            item_path = os.path.join(languages_dir, item)
            if os.path.isdir(item_path) and len(item) >= 2 and not item.startswith("_") and item != "en":
                languages[item] = item.upper()
                

    # 3. Perform comparison for each language
    failed = False
    
    for code, name in sorted(languages.items()):
        if code == "en":
            continue
            
        print(f"{COLOR_BOLD}{COLOR_CYAN}--------------------------------------------------")
        print(f" Checking: {name} ({code})")
        print(f"--------------------------------------------------{COLOR_RESET}")
        
        lang_dir = os.path.join(languages_dir, code)
        lang_keys, lang_errors = load_language_translations(lang_dir)
        
        if lang_errors:
            print(f"  {COLOR_RED}✗ Syntax errors detected in translation files:{COLOR_RESET}")
            for err in lang_errors:
                print(f"    - {err}")
            failed = True
            continue
            
        missing_keys = []
        for en_key, en_val in en_keys.items():
            if en_key not in lang_keys:
                missing_keys.append((en_key, en_val))
                
        extra_keys = []
        for lang_key in lang_keys.keys():
            if lang_key not in en_keys:
                extra_keys.append(lang_key)
                
        # Report results
        if not missing_keys and not extra_keys:
            print(f"  {COLOR_GREEN}✓ Complete and fully translated! (All {total_en_keys} keys present){COLOR_RESET}")
        else:
            if missing_keys:
                print(f"  {COLOR_RED}✗ Missing translations ({len(missing_keys)} keys):{COLOR_RESET}")
                # Group by file
                files_missing = {}
                for key, val in missing_keys:
                    parts = key.split(".", 1)
                    filename = parts[0] + ".json"
                    key_path = parts[1] if len(parts) > 1 else key
                    if filename not in files_missing:
                        files_missing[filename] = []
                    files_missing[filename].append((key_path, val))
                    
                for filename, keys in sorted(files_missing.items()):
                    print(f"    {COLOR_BOLD}{filename}:{COLOR_RESET}")
                    for key_path, val in keys:
                        # Truncate value if it's very long
                        val_str = str(val)
                        if len(val_str) > 50:
                            val_str = val_str[:47] + "..."
                        print(f"      - {COLOR_YELLOW}{key_path}{COLOR_RESET} (EN: '{val_str}')")
                failed = True
                
            if extra_keys:
                print(f"  {COLOR_YELLOW}! Extra keys not present in English reference ({len(extra_keys)} keys):{COLOR_RESET}")
                for key in sorted(extra_keys):
                    print(f"      - {key}")
                # Having extra keys isn't a fatal syntax error, but let's notify the user
                
        print() # empty line
        
    print(f"{COLOR_BOLD}{COLOR_CYAN}=================================================={COLOR_RESET}")
    if failed:
        print(f"{COLOR_RED}{COLOR_BOLD}   VALIDATION FAILED: Some languages have issues!  {COLOR_RESET}")
        sys.exit(1)
    else:
        print(f"{COLOR_GREEN}{COLOR_BOLD}   VALIDATION SUCCESSFUL: All languages are 100% OK! {COLOR_RESET}")
        sys.exit(0)

if __name__ == "__main__":
    main()

#!/usr/bin/env -S python3 -B
import sys
sys.dont_write_bytecode = True

import sys
import subprocess
import os

def run_test():
    print("=== TEST: Formas de Contraseña Personalizadas con Grupos y Subgrupos ===")
    qml_path = os.path.expanduser("~/.config/quickshell/test/password/qml/test_password_custom_shapes.qml")
    
    cmd = ["timeout", "6", "quickshell", "-p", qml_path]
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    combined = res.stdout + "\n" + res.stderr
    print("OUTPUT:\n", combined)

    if "ALL_PASSWORD_CUSTOM_SHAPES_TESTS_PASSED" in combined:
        print("PASS: Todos los tests unitarios de formas de contraseña y subgrupos pasaron exitosamente!")
        return True
    else:
        print("FAIL: Fallaron los tests unitarios.")
        return False

if __name__ == "__main__":
    if not run_test():
        sys.exit(1)
    sys.exit(0)

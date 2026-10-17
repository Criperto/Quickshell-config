#!/usr/bin/env -S python3 -B
import sys
sys.dont_write_bytecode = True

import sys
import subprocess
import os

def run_password_tests():
    print("=== TEST: Password Input y Submit (Unicidad + Reactividad + Integración) ===")
    qml_path = "/home/tomas/.config/quickshell/test/password/qml/test_password_widgets.qml"
    
    cmd = ["timeout", "5", "quickshell", "-p", qml_path]
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    combined = res.stdout + "\n" + res.stderr
    print("OUTPUT:\n", combined)

    if "ALL_PASSWORD_WIDGET_TESTS_PASSED" in combined:
        print("PASS: Todos los tests de Password Input y Submit pasaron exitosamente!")
        return True
    else:
        print("FAIL: Falló la suite de tests de Password Widgets")
        return False

if __name__ == "__main__":
    if not run_password_tests():
        sys.exit(1)
    sys.exit(0)

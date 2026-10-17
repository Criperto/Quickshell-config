#!/usr/bin/env -S python3 -B
import sys
sys.dont_write_bytecode = True

import subprocess
import sys
import time

def run_test():
    print("=== TEST 2: Multi-Pantalla en Zoom-Out (World Viewport) ===")
    cmd = [
        "quickshell",
        "-p",
        "/home/tomas/.config/quickshell/test/multimonitor/qml/test_multiscreen_world_camera.qml"
    ]
    
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    
    passed = False
    output_lines = []
    
    start_time = time.time()
    while time.time() - start_time < 10:
        line = proc.stdout.readline()
        if not line and proc.poll() is not None:
            break
        if line:
            output_lines.append(line)
            print(line, end="")
            if "ALL_MULTISCREEN_WORLD_CAMERA_TESTS_PASSED" in line:
                passed = True
                proc.terminate()
                break
    
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            proc.kill()
            
    if passed:
        print("\nPASS: Todos los tests de multi-pantalla en zoom-out pasaron!")
        sys.exit(0)
    else:
        print("\nFAIL: Fallaron los tests de multi-pantalla en zoom-out.")
        sys.exit(1)

if __name__ == "__main__":
    run_test()

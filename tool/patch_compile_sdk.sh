#!/usr/bin/env bash
# Forces all plugin modules to compile against Android API 36. Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import os, re

KTS = '''// idea_atlas: some plugins still compile against old Android APIs; force 36.
subprojects {
    afterEvaluate {
        if (name != "app") {
            val ext = extensions.findByName("android")
            val setter = ext?.javaClass?.methods?.firstOrNull {
                it.name == "setCompileSdk" && it.parameterCount == 1
            }
            setter?.invoke(ext, 36)
        }
    }
}

'''

GROOVY = '''// idea_atlas: some plugins still compile against old Android APIs; force 36.
subprojects {
    afterEvaluate { p ->
        if (p.name != "app") {
            def ext = p.extensions.findByName("android")
            if (ext != null) { ext.compileSdkVersion 36 }
        }
    }
}

'''

for path, block in (("android/build.gradle.kts", KTS), ("android/build.gradle", GROOVY)):
    if not os.path.exists(path):
        continue
    src = open(path).read()
    if "idea_atlas: some plugins" in src:
        print("already patched:", path)
        break
    # Must be registered BEFORE the template's evaluationDependsOn(":app") block.
    m = re.search(r"^allprojects", src, re.M)
    pos = m.start() if m else 0
    open(path, "w").write(src[:pos] + block + src[pos:])
    print("patched:", path)
    break
else:
    raise SystemExit("ERROR: no android/build.gradle(.kts) found. Run tool/setup.sh first.")
PY
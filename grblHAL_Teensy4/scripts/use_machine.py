"""
PlatformIO pre-build script: builds for the machine in machines/<name>.ini.

Which one: GRBLHAL_MACHINE, which build.ps1 sets, else the one build.ps1 built last. Every source file and
library gets the machine.h that ../scripts/machine.py makes from it.
"""

Import("env")

import hashlib
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(env.subst("$PROJECT_DIR"), "..", "scripts"))
import machine

name = os.environ.get("GRBLHAL_MACHINE") or machine.selected()
out = os.path.join(env.subst("$BUILD_DIR"), "machine").replace("\\", "/")
try:
    m = machine.generate(name, out)
except machine.Problem as e:
    sys.exit(str(e))
if m.env != env.subst("$PIOENV"):
    sys.exit("The %s machine has a %s. Build it with build.ps1, or with  pio run -e %s" % (name, m.env, m.env))

# A header included from the command line is not one SCons watches: the hash is what makes a changed option
# compile everything again.
digest = hashlib.sha256(m.header().encode()).hexdigest()[:16]
env.Append(BUILD_FLAGS=['-include "%s/machine.h"' % out, "-DMACHINE_HASH=0x%sULL" % digest])
print("machine: %s (machines/%s.ini)" % (name, name))

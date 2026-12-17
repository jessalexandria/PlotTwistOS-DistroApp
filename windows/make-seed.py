# Make the cloud-init seed ISO on Windows: a cidata volume holding the
# same user-data the Mac guest uses, plus meta-data. Output next to the
# disk in build/. Needs pycdlib (build-windows.ps1 installs it).
import os
import pycdlib

HERE = os.path.dirname(os.path.abspath(__file__))
USER_DATA = os.path.join(HERE, "..", "guest", "user-data")
OUT = os.path.join(HERE, "build", "plot-twist-seed.iso")
META_DATA = "instance-id: plot-twist-1\nlocal-hostname: plot-twist\n"

iso = pycdlib.PyCdlib()
iso.new(vol_ident="cidata", joliet=3)
iso.add_fp(__import__("io").BytesIO(open(USER_DATA, "rb").read()),
           len(open(USER_DATA, "rb").read()),
           iso_path="/USERDAT.;1", joliet_path="/user-data")
iso.add_fp(__import__("io").BytesIO(META_DATA.encode()),
           len(META_DATA.encode()),
           iso_path="/METADAT.;1", joliet_path="/meta-data")
iso.write(OUT)
iso.close()
print("done:", OUT)

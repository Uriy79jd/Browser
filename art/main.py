import sys, os, importlib, random
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
import lib
a = sys.argv[sys.argv.index('--') + 1:]; name, W, H, S = a[0], int(a[1]), int(a[2]), float(a[3])
random.seed(7); np.random.seed(7)
f = None
for m in sorted(x[:-3] for x in os.listdir(os.path.dirname(os.path.abspath(__file__))) if x.startswith('s_')):
    f = f or getattr(importlib.import_module(m), name, None)
lib.WIDE = W > H; s = lib.reset(); opts = f(W >= 1000) or {}
lib.shoot('out/' + name + ('-wide' if W > H else '-full' if W >= 1000 else ''), W, H, max(8, int(opts.pop('spp', 128) * S)), **opts)

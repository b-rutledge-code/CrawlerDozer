"""CR4358 / D4H LGP single-grouser shoe dimensions (metres).

Letter map from Berco CR4358 / excavator.expert / Track-Unit catalogs;
chain pitch from CTS handbook. Shared by build_shoe_ref.py and build_dozer.py.
"""
import math

# Letter map (catalog mm → m)
PLATE_LEN = 0.1996          # U — profile length along belt
GROUSER_H = 0.050           # X — grouser height above plate
PLATE_T = 0.012             # Z — plate thickness
GROUSER_W = 0.035           # H — grouser bar thickness along belt
EDGE_ANGLE_DEG = 13.0       # I° — lead/trail plate edge chamfer
SHOE = 0.76                 # LGP pad width
CHAIN_PITCH = 0.1715        # link pitch (shoe spacing target)

BELT_T = PLATE_T + GROUSER_H  # outer tips on OUTER oval
SHOE_STEP = 0.0015            # seam clear only
EDGE_RUN = PLATE_T * math.tan(math.radians(EDGE_ANGLE_DEG))

# Bolt pattern (reference shoe guides only; mm→m)
BOLT_A = 0.1438
BOLT_B = 0.1038
BOLT_C = 0.057
BOLT_D = 0.017
BOLT_E = 0.037

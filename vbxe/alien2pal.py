"""alien2pal.py - overlay palette 1 entries of the alien's attack animation (alien2.py, pilot.s).

Never shown together with the walking pilot (PIL_PAL 160 + codes 1..31 = 161..191), so those are reused; the rest are
the cockpit-v4 leftovers (135..151) and the old alien-less holes (47..63, 82..95) plus 248..251.
genhr.py asserts that none of them is written by anything else (PAL1_WRITTEN)."""
SMASH = list(range(161, 192)) + list(range(135, 143))          # 39: 32 colours, 6 eye ramp, the star
KILL = list(range(143, 152)) + list(range(47, 64)) + list(range(82, 94))   # 38: 32 colours, 6 eye ramp
CRACK, CRACK_SH, SHARD, SHARD_DK, FLASH = 94, 95, 248, 249, 250   # glass layer (shared)
ALL = SMASH + KILL + [CRACK, CRACK_SH, SHARD, SHARD_DK, FLASH]
assert len(set(ALL)) == len(ALL) == 82 and len(SMASH) == 39 and len(KILL) == 38

-- The rods' and the reels' measures (m), for rig.lua. Written by tools/assets/build.py from shapes.py and reels.py: change
-- those, not this.
return {
  -- the blank's three segments' lengths; the guides: the piece they're on, how far along it, how far
  -- under its middle the ring is
  RODS = {
    starter = { segs = { 0.62, 0.6, 0.55 }, guides = { { 3, 0.0951, 0.0342 }, { 5, 0.028, 0.0252 }, { 6, 0.116, 0.0214 }, { 7, 0.165, 0.0173 }, { 8, 0.1577, 0.0146 }, { 9, 0.1393, 0.0118 } } },
    carbon = { segs = { 0.72, 0.7, 0.66 }, guides = { { 3, 0.1104, 0.0339 }, { 5, 0.0327, 0.0249 }, { 6, 0.1353, 0.0211 }, { 7, 0.198, 0.017 }, { 8, 0.1892, 0.0142 }, { 9, 0.1672, 0.0115 } } },
    cat = { segs = { 0.66, 0.64, 0.6 }, guides = { { 3, 0.1012, 0.0365 }, { 5, 0.0299, 0.0273 }, { 6, 0.1237, 0.0231 }, { 7, 0.18, 0.0188 }, { 8, 0.172, 0.0158 }, { 9, 0.152, 0.0129 } } },
    deepsea = { segs = { 0.55, 0.52, 0.48 }, guides = { { 3, 0.0843, 0.0378 }, { 5, 0.0243, 0.0285 }, { 6, 0.1005, 0.0244 }, { 7, 0.144, 0.02 }, { 8, 0.1376, 0.0168 }, { 9, 0.1216, 0.0137 } } },
    titan = { segs = { 0.46, 0.44, 0.42 }, guides = { { 3, 0.0705, 0.0399 }, { 5, 0.0205, 0.0306 }, { 6, 0.0851, 0.0264 }, { 7, 0.126, 0.0218 }, { 8, 0.1204, 0.0185 }, { 9, 0.1064, 0.0154 } } },
  },
  -- centre: what the rotor and the spool turn round; axle: the handle's; arm, knob: its knob from there; side: which way out;
  -- line: where the line leaves (spin: off the rotor's axis, ahead of the centre; drum: a point)
  REELS = {
    penny = { kind = 'spin', gear = 4.2, side = -1, centre = { 0, 0.0396, -0.0636 }, axle = { -0.0384, 0.0252, -0.0636 }, arm = 0.054, knob = 0.0168,
      line = { 0.033, 0.036 } },
    swift = { kind = 'spin', gear = 5.8, side = -1, centre = { 0, 0.0414, -0.0671 }, axle = { -0.041, 0.0261, -0.0671 }, arm = 0.0576, knob = 0.0179,
      line = { 0.0352, 0.0346 } },
    ox = { kind = 'spin', gear = 4, side = -1, centre = { 0, 0.0477, -0.0788 }, axle = { -0.0496, 0.029, -0.0788 }, arm = 0.0697, knob = 0.0217,
      line = { 0.0426, 0.0567 } },
    brass = { kind = 'drum', gear = 3, side = 1, centre = { 0, 0.016, -0.0553 }, axle = { 0.042, 0.0123, -0.0516 }, arm = 0.058, knob = 0.021,
      line = { 0, 0.058, -0.0708 } },
    titan = { kind = 'drum', gear = 2.6, side = 1, centre = { 0, 0.016, -0.0653 }, axle = { 0.051, 0.0113, -0.0606 }, arm = 0.07, knob = 0.021,
      line = { 0, 0.068, -0.085 } },
  },
}

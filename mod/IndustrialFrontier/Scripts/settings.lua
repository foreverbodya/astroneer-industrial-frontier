return {
  quality=1,   -- 0 off, 1 up to 8 spans / 8 loads, 2 up to 16 spans / 24 loads
  range=20,    -- metres
  priced=true, -- 10 m per spool, legacy lines use extension modules
  walkways=true, -- physical decks and tangential player motion
  rules={}, -- optional per-output rules for IF_Logic, see LOGISTICS.md
  maxRacks=128,
  structures=true,
  production=true,
  profile="test01", -- use a unique profile per world (letters, digits, underscore)
  cranes=true,
  trade=true,
  verbose=false
}

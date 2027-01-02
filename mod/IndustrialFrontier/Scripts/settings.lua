return {
  quality=1,   -- 0 off, 1 up to 8 spans / 8 loads, 2 up to 16 spans / 24 loads
  range=20,    -- metres
  priced=true, -- legacy lamp lines only. Each new span needs a physical conveyor.
  walkways=true, -- physical decks and tangential player motion
  beltPower=1, -- U/s for each outgoing conveyor
  splitterPower=2, -- U/s per connected splitter
  rules={}, -- optional advanced limits in addition to cartridge filters
  maxRacks=128,
  structures=true,
  production=true,
  profile="test01", -- use a unique profile per world (letters, digits, underscore)
  cranes=true,
  trade=true,
  verbose=false
}

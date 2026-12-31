-- Test bench only: the glass and day or night at a key.
hl.bind("SUPER + 1", hl.dsp.exec_cmd("glos-set glass clear"))
hl.bind("SUPER + 2", hl.dsp.exec_cmd("glos-set glass blue"))
hl.bind("SUPER + 3", hl.dsp.exec_cmd("glos-set glass black"))
hl.bind("SUPER + D", hl.dsp.exec_cmd("glos-set night false"))
hl.bind("SUPER + N", hl.dsp.exec_cmd("glos-set night true"))

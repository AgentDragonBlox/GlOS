-- Test bench only: the glass and day or night at a key.
hl.bind("SUPER + ALT + 1", hl.dsp.exec_cmd("glos-set glass clear"))
hl.bind("SUPER + ALT + 2", hl.dsp.exec_cmd("glos-set glass blue"))
hl.bind("SUPER + ALT + 3", hl.dsp.exec_cmd("glos-set glass black"))
hl.bind("SUPER + ALT + D", hl.dsp.exec_cmd("glos-set night false"))
hl.bind("SUPER + ALT + N", hl.dsp.exec_cmd("glos-set night true"))

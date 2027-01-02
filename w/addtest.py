p = 'tests/fate/filter-video.mak'
s = open(p).read()
a = 'fate-filter-framepack-columns-yuv420p16le: CMD = framecrc -lavfi "$(LEFT)[a];$(RIGHT)[b];[a][b]framepack=columns,scale" -pix_fmt yuv420p16le\n'
assert s.count(a) == 1
s = s.replace(a, a + '''
# reverse returns its frames only after EOF, so one input has ended
# while its last view still waits for the other one
FATE_FILTER-$(call FILTERFRAMECRC, TESTSRC2 SCALE FORMAT SPLIT REVERSE FRAMEPACK) += fate-filter-framepack-eof-left fate-filter-framepack-eof-right
fate-filter-framepack-eof-left:  CMD = framecrc -lavfi "$(call FATE_TSRC2,yuv420p,,1),split[l][b];[b]reverse[r];[l][r]framepack=sbs"
fate-filter-framepack-eof-right: CMD = framecrc -lavfi "$(call FATE_TSRC2,yuv420p,,1),split[a][r];[a]reverse[l];[l][r]framepack=sbs"
''')
open(p, 'w', newline='\n').write(s)

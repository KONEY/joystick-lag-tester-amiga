VASM  ?= vasmm68k_mot
BUILD := build

all: $(BUILD)/joylagtest.zip

# The Windows shortcut to the repo that goes in the release zip
LINK := KONEY-joystick-lag-tester-amiga- GITHUB.url

$(BUILD)/joylagtest.exe: src/joylagtest.s src/gradient.s | $(BUILD)
	$(VASM) -Fhunkexe -kick1hunks -nosym -m68000 -Isrc -quiet -o $@ $<

$(BUILD)/type: src/type.s | $(BUILD)
	$(VASM) -Fhunkexe -kick1hunks -nosym -m68000 -quiet -o $@ $<

$(BUILD)/pause: src/pause.s | $(BUILD)
	$(VASM) -Fhunkexe -kick1hunks -nosym -m68000 -quiet -o $@ $<

$(BUILD)/startup-sequence: Makefile | $(BUILD)
	printf 'Type README.md\nPause\njoylagtest.exe\n' > $@

$(BUILD)/joylagtest.adf: $(BUILD)/joylagtest.exe $(BUILD)/type $(BUILD)/pause $(BUILD)/startup-sequence README.md tools/mkadf.py
	python3 tools/mkadf.py $@ --label JOYLAGTEST $(BUILD)/joylagtest.exe:joylagtest.exe $(BUILD)/type:c/Type $(BUILD)/pause:c/Pause $(BUILD)/startup-sequence:s/startup-sequence README.md:README.md
	python3 tools/mkadf.py --check $@

# The release download: ADF, exe, README, the screenshot and the link to the
# repo
$(BUILD)/joylagtest.zip: $(BUILD)/joylagtest.adf $(BUILD)/joylagtest.exe README.md joylagtest_002.png $(subst $(eval) ,\ ,$(LINK))
	rm -f $@
	python3 -m zipfile -c $@ $(BUILD)/joylagtest.adf $(BUILD)/joylagtest.exe README.md joylagtest_002.png "$(LINK)"

$(BUILD):
	mkdir -p $@

clean:
	rm -rf $(BUILD)

.PHONY: all clean

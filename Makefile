VASM  ?= vasmm68k_mot
BUILD := build

all: $(BUILD)/joylagtest.adf

$(BUILD)/joylagtest.exe: src/joylagtest.s src/gradient.s | $(BUILD)
	$(VASM) -Fhunkexe -kick1hunks -nosym -m68000 -Isrc -quiet -o $@ $<

$(BUILD)/startup-sequence: | $(BUILD)
	printf 'joylagtest.exe\n' > $@

$(BUILD)/joylagtest.adf: $(BUILD)/joylagtest.exe $(BUILD)/startup-sequence README.md tools/mkadf.py
	python3 tools/mkadf.py $@ --label JOYLAGTEST $(BUILD)/joylagtest.exe:joylagtest.exe $(BUILD)/startup-sequence:s/startup-sequence README.md:README.md
	python3 tools/mkadf.py --check $@

$(BUILD):
	mkdir -p $@

clean:
	rm -rf $(BUILD)

.PHONY: all clean

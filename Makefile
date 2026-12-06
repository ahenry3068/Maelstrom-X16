# Maelstrom for the Commander X16
#
#   make assets   regenerate the data in bin/ and src/assets.p8 from orig/ (needs Python 3 + Pillow)
#   make          compile bin/maelstrom.prg
#   make run      compile and start the emulator in bin/
#
# PROG8C can be a prog8c script on your PATH or "java -jar /path/to/prog8c-<version>-all.jar".

PROG8C ?= prog8c
X16EMU ?= x16emu
PYTHON ?= python3

all: bin/maelstrom.prg

assets:
	$(PYTHON) tools/convert_assets.py

src/assets.p8:
	$(PYTHON) tools/convert_assets.py

bin/maelstrom.prg: src/*.p8
	$(PROG8C) -target cx16 -srcdirs src -out bin src/maelstrom.p8

run: bin/maelstrom.prg
	cd bin && $(X16EMU) -ram 1024 -prg maelstrom.prg -run

.PHONY: all assets run

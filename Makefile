# Dead Dance Trash WHDLoad install
#
#   make          build the slave
#   make debug    build a slave that shows its progress in COLOR00
#   make icons    rebuild the Workbench icons (needs ImageMagick)
#
# "DeadDanceTrash" is the installed drawer (with Disk.1), "DeadDanceTrash
# Install" the install package (Installer script, slave, icons, ReadMe).
#   make disk     copy the original ADF to Disk.1
#
# vasm (Motorola syntax) from http://sun.hasenbraten.de/vasm/

VASM    ?= vasmm68k_mot
VFLAGS   = -quiet -Fhunkexe -kick1hunks -nosym -no-opt -m68000 -I src/include
SLAVE    = DeadDanceTrash/DeadDanceTrash.slave
PKG      = DeadDanceTrash Install
ADF      = ../Northstar - Dead Dance Trash.adf

all: $(SLAVE)

$(SLAVE): src/DeadDanceTrash.s src/include/whdload.i
	$(VASM) $(VFLAGS) -o $@ $<
	cp $@ "$(PKG)/"
	cp DeadDanceTrash/ReadMe "$(PKG)/"
	mkdir -p "$(PKG)/src"
	cp src/DeadDanceTrash.s "$(PKG)/src/"

debug: src/DeadDanceTrash.s
	$(VASM) $(VFLAGS) -DDEBUG -o $(SLAVE) $<

icons:
	python3 src/mkicons.py DeadDanceTrash "$(PKG)"

disk:
	cp "$(ADF)" DeadDanceTrash/Disk.1
	chmod 644 DeadDanceTrash/Disk.1

.PHONY: all debug icons disk

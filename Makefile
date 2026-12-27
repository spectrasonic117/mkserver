# ╭─────╮  Houston:
# │ ◠ ◡ ◠  Script to create a Paper server with the last build 🚀
# ╰─────╯

PREFIX ?= /usr/local
OPTDIR ?= /opt

BIN = mkserver
BINDIR = $(PREFIX)/bin
DATDIR = $(OPTDIR)/$(BIN)

# all: build install

# sudo make install
install:
	mkdir -p $(DATDIR)/server_config

	cp ./$(BIN) $(BINDIR)/$(BIN)
	cp ./$(BIN).sh $(DATDIR)/$(BIN).sh
	install -m 755 server_config/adminpaneltui $(DATDIR)/server_config/adminpaneltui

	chmod +x $(BINDIR)/$(BIN)
	chmod +x $(DATDIR)/$(BIN).sh

	echo "Done"

# sudo make uninstall
uninstall:
	rm $(BINDIR)/$(BIN)
	rm -rf $(DATDIR)

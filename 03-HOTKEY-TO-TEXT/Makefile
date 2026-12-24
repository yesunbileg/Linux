CXX ?= g++
CPPFLAGS += $(shell pkg-config --cflags hyprland lua5.4)
CXXFLAGS += -std=c++23 -O2 -Wall -Wextra -fPIC -fno-gnu-unique

.PHONY: all check clean
all: build/caps-text.so
build/caps-text.so: src/caps_plugin.cpp src/caps_state.hpp src/caps_keymap_state.hpp /usr/include/hyprland/src/version.h
	mkdir -p build
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -MMD -MP -MF build/caps-text.d -MT $@ -shared $< -o $@.tmp
	mv -f $@.tmp $@
check: build/test-caps-state build/test-caps-keymap
	./build/test-caps-state
	./build/test-caps-keymap
build/test-caps-keymap: tests/test_caps_keymap.cpp src/caps_keymap_state.hpp
	mkdir -p build
	$(CXX) -std=c++23 -O2 -Wall -Wextra -Werror -Isrc $< $(shell pkg-config --cflags --libs xkbcommon) -o $@
build/test-caps-state: tests/test_caps_state.cpp src/caps_state.hpp
	mkdir -p build
	$(CXX) -std=c++23 -O2 -Wall -Wextra $< -o $@
build/caps-input: tests/caps_input.c
	mkdir -p build
	$(CC) -O2 -Wall -Wextra $< -o $@
clean:
	rm -f build/caps-text.so build/test-caps-state build/test-caps-keymap build/clipboard-transaction build/ext-data-control-client.h build/ext-data-control-protocol.c build/ext-data-control-protocol.o

-include build/caps-text.d

# ext-data-control is optional on older compositor/toolchain installations.
WAYLAND_PROTOCOLS_DIR := $(shell pkg-config --variable=pkgdatadir wayland-protocols)
DATA_CONTROL_XML := $(WAYLAND_PROTOCOLS_DIR)/staging/ext-data-control/ext-data-control-v1.xml
ifneq ($(wildcard $(DATA_CONTROL_XML)),)
all: build/clipboard-transaction
endif
build/ext-data-control-client.h: $(DATA_CONTROL_XML)
	mkdir -p build
	wayland-scanner client-header $< $@
build/ext-data-control-protocol.c: $(DATA_CONTROL_XML)
	mkdir -p build
	wayland-scanner private-code $< $@
build/ext-data-control-protocol.o: build/ext-data-control-protocol.c
	$(CC) -std=c11 -O2 -Wall -Wextra -Werror $(shell pkg-config --cflags wayland-client) -c $< -o $@
build/clipboard-transaction: src/clipboard_transaction.cpp build/ext-data-control-client.h build/ext-data-control-protocol.o
	$(CXX) -std=c++23 -O2 -Wall -Wextra -Werror -Ibuild $(shell pkg-config --cflags wayland-client) $< build/ext-data-control-protocol.o $(shell pkg-config --libs wayland-client libcrypto) -o $@.tmp
	mv -f $@.tmp $@

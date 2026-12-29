# Built on the target machine against its installed Hyprland headers.
CXX ?= g++
CXXFLAGS += -std=c++23 -O2 -Wall -Wextra -fPIC -fno-gnu-unique
LUA ?= lua5.5
OUT := $(HOME)/.local/lib/yesko/caps-text.so

all: $(OUT)
$(OUT): caps_plugin.cpp caps_state.hpp caps_keymap_state.hpp
	mkdir -p $(dir $@)
	$(CXX) $$(pkg-config --cflags hyprland $(LUA)) $(CXXFLAGS) -shared $< -o $@.tmp
	mv -f $@.tmp $@

check: tests/test_caps_state.cpp caps_state.hpp
	$(CXX) -std=c++23 -Wall -Wextra $< -o test-caps-state && ./test-caps-state; rm -f test-caps-state

CXX ?= g++
CPPFLAGS += $(shell pkg-config --cflags hyprland lua5.4)
CXXFLAGS += -std=c++23 -O2 -Wall -Wextra -fPIC -fno-gnu-unique

.PHONY: all check clean
all: build/caps-text.so
build/caps-text.so: src/caps_plugin.cpp src/caps_state.hpp /usr/include/hyprland/src/version.h
	mkdir -p build
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -MMD -MP -MF build/caps-text.d -MT $@ -shared $< -o $@.tmp
	mv -f $@.tmp $@
check: build/test-caps-state
	./build/test-caps-state
build/test-caps-state: tests/test_caps_state.cpp src/caps_state.hpp
	mkdir -p build
	$(CXX) -std=c++23 -O2 -Wall -Wextra $< -o $@
build/caps-input: tests/caps_input.c
	mkdir -p build
	$(CC) -O2 -Wall -Wextra $< -o $@
clean:
	rm -f build/caps-text.so build/test-caps-state

-include build/caps-text.d

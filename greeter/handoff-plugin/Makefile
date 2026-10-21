CXX = g++
PACKAGES = hyprland pixman-1 libdrm pangocairo libinput libudev wayland-server xkbcommon
CPPFLAGS += $(shell pkg-config --cflags $(PACKAGES))
CXXFLAGS ?= -O2
CXXFLAGS += -std=c++2b -fPIC --no-gnu-unique -Wall -Wextra -Wno-unused-parameter
LDLIBS += $(shell pkg-config --libs pixman-1 libdrm pangocairo libinput libudev wayland-server xkbcommon)

.PHONY: all clean
all: gaia-handoff.so

gaia-handoff.so: main.cpp
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -shared $(LDFLAGS) main.cpp -o $@ $(LDLIBS)

clean:
	rm -f gaia-handoff.so

CXX = g++
PACKAGES = hyprland pixman-1 libdrm pangocairo libinput libudev wayland-server xkbcommon
CPPFLAGS += $(shell pkg-config --cflags $(PACKAGES))
CXXFLAGS ?= -O2
CXXFLAGS += -std=c++2b -fPIC --no-gnu-unique -Wall -Wextra -Wno-unused-parameter
LDLIBS += $(shell pkg-config --libs pixman-1 libdrm pangocairo libinput libudev wayland-server xkbcommon)

.PHONY: all clean check
all: qscamera.so

qscamera.so: main.cpp Camera.hpp
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -shared $(LDFLAGS) main.cpp -o $@ $(LDLIBS)

tests/camera-test: tests/camera-test.cpp Camera.hpp
	$(CXX) -std=c++2b -O2 -Wall -Wextra $< -o $@

check: tests/camera-test
	./tests/camera-test

clean:
	rm -f qscamera.so tests/camera-test

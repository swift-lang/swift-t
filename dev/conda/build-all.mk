# BUILD-ALL.MK
# Build swift-t packages for every ready Python version in pythons.txt.
# pythons.txt is written by gen-build.zsh; run that first.
# Each version runs build-1.zsh once, which builds swift-t and swift-t-r.
#
#   make -f build-all.mk -j5 -k        all ready versions
#   make -f build-all.mk -k pkgs-312   one version
#
# Normally run through build-all.zsh, which sets -j and shows timing.

SHELL := /bin/zsh

DEV     := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
TOP     := $(abspath $(DEV)/../../..)
PYTHONS := $(TOP)/pythons.txt

ifeq ($(wildcard $(PYTHONS)),)
$(error $(PYTHONS) not found: run ./gen-build.zsh first)
endif

# Every Python version listed in pythons.txt.  build-1.zsh installs any
# that are missing, so a version does not need to be "ready" here.
READY   := $(shell awk '$$1 ~ /^[0-9]+$$/ { print $$1 }' $(PYTHONS))
TARGETS := $(foreach v,$(READY),pkgs-$(v))

.PHONY: all $(TARGETS)

all: $(TARGETS)

# 311 and 315 share the 311 clone's osx-arm64/ directory, so 315 waits for 311
ifneq ($(filter 311,$(READY))$(filter 315,$(READY)),311315)
else
pkgs-315: pkgs-311
endif

# build-1.zsh skips packages that already exist in pkgs/
$(TARGETS): pkgs-%:
	$(DEV)/build-1.zsh $*

# TEST-ALL.MK
# Test the swift-t packages for every Python version in pythons.txt.
# pythons.txt is written by gen-build.zsh; run that first.
# Each version runs test-1.zsh once, which tests swift-t and swift-t-r.
#
#   make -f test-all.mk -j5 -k        all versions
#   make -f test-all.mk -k pkgs-312   one version
#
# Normally run through test-all.zsh.

SHELL := /bin/zsh

DEV     := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
TOP     := $(abspath $(DEV)/../../..)
PYTHONS := $(TOP)/pythons.txt

ifeq ($(wildcard $(PYTHONS)),)
$(error $(PYTHONS) not found: run ./gen-build.zsh first)
endif

# Every Python version listed in pythons.txt
READY   := $(shell awk '$$1 ~ /^[0-9]+$$/ { print $$1 }' $(PYTHONS))
TARGETS := $(foreach v,$(READY),pkgs-$(v))

.PHONY: all $(TARGETS)

all: $(TARGETS)

$(TARGETS): pkgs-%:
	$(DEV)/test-1.zsh $*

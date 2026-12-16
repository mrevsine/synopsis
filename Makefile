SHELL := /bin/sh

CXX ?= c++
CPPFLAGS ?=
CXXFLAGS ?= -O2
LDFLAGS ?=
LDLIBS ?= -lz

SOURCE_DIR := $(CURDIR)/code
DEDUP_SOURCE := $(SOURCE_DIR)/dedup6.cpp
DEDUP_BINARY := $(SOURCE_DIR)/dedup6
DEFAULT_PREFIX := $(HOME)/.local
PREFIX ?= $(DEFAULT_PREFIX)
BEDTOOLS_INSTALL_MODE ?= $(if $(CONDA_PREFIX),conda,system)
BIN_DIR := $(PREFIX)/bin
RUNTIME_DIR := $(PREFIX)/lib/synopsis
RUNTIME_SCRIPTS := \
	$(SOURCE_DIR)/synopsis.sh \
	$(SOURCE_DIR)/shuffle_method.sh \
	$(SOURCE_DIR)/shuffle_awk.sh \
	$(SOURCE_DIR)/get_samples.sh \
	$(SOURCE_DIR)/partition_samples.sh \
	$(SOURCE_DIR)/aggregate_and_track_samples.sh \
	$(SOURCE_DIR)/shuffle.py
SYNOPSIS_BINARY := $(BIN_DIR)/synopsis
USER_SHELL := $(shell printf '%s' "$$SHELL")

ifeq ($(notdir $(USER_SHELL)),zsh)
SHELL_PROFILE := $(HOME)/.zshrc
else ifeq ($(notdir $(USER_SHELL)),bash)
SHELL_PROFILE := $(HOME)/.bash_profile
else
SHELL_PROFILE := $(HOME)/.profile
endif

.DEFAULT_GOAL := all

.PHONY: all bedtools clean help install path FORCE

all: bedtools $(DEDUP_BINARY) $(SYNOPSIS_BINARY) $(RUNTIME_DIR) path

bedtools:
	@set -e; \
	if [ "$(BEDTOOLS_INSTALL_MODE)" = conda ]; then \
		if ! command -v bedtools >/dev/null 2>&1; then \
			if [ -z "$${CONDA_PREFIX:-}" ] || ! command -v conda >/dev/null 2>&1; then \
				printf 'Error: bedtools is missing and no active Conda environment is available.\n' >&2; \
				exit 1; \
			fi; \
			conda install -y --prefix "$$CONDA_PREFIX" -c conda-forge -c bioconda bedtools; \
		fi; \
	elif [ "$(BEDTOOLS_INSTALL_MODE)" != system ]; then \
		printf 'Error: BEDTOOLS_INSTALL_MODE must be system or conda.\n' >&2; \
		exit 1; \
	elif command -v bedtools >/dev/null 2>&1; then \
		printf 'Using bedtools at %s\n' "$$(command -v bedtools)"; \
	else \
		case "$$(uname -s)" in \
			Darwin) \
				if ! command -v brew >/dev/null 2>&1; then \
					printf 'Error: install Homebrew before installing bedtools automatically.\n' >&2; \
					exit 1; \
				fi; \
				brew install bedtools ;; \
			Linux) \
				if ! command -v apt-get >/dev/null 2>&1; then \
					printf 'Error: automatic bedtools installation on Linux requires apt-get.\n' >&2; \
					exit 1; \
				fi; \
				if [ "$$(id -u)" -eq 0 ]; then \
					apt-get update && apt-get install -y bedtools; \
				else \
					if ! command -v sudo >/dev/null 2>&1; then \
						printf 'Error: sudo is required to install bedtools with apt-get.\n' >&2; \
						exit 1; \
					fi; \
					sudo -A apt-get update && sudo -A apt-get install -y bedtools; \
				fi ;; \
			*) \
				printf 'Error: automatic bedtools installation is unsupported on this operating system.\n' >&2; \
				exit 1 ;; \
		esac; \
	fi
	@if ! command -v bedtools >/dev/null 2>&1; then \
		printf 'Error: bedtools is still unavailable after installation.\n' >&2; \
		exit 1; \
	fi
	@bedtools --version

$(DEDUP_BINARY): $(DEDUP_SOURCE)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -o "$@" "$<" $(LDFLAGS) $(LDLIBS)
	@chmod +x "$@"
	@printf 'Built dedup6 at %s\n' "$@"

$(SYNOPSIS_BINARY): FORCE
	@mkdir -p "$(BIN_DIR)"
	@rm -f "$@"
	@printf '%s\n' \
		'#!/bin/sh' \
		'launcher_dir=$$(CDPATH= cd -- "$$(dirname -- "$$0")" && pwd)' \
		'if command -v zsh >/dev/null 2>&1; then' \
		'    exec zsh "$$launcher_dir/../lib/synopsis/synopsis.sh" "$$@"' \
		'fi' \
		'exec bash "$$launcher_dir/../lib/synopsis/synopsis.sh" "$$@"' > "$@"
	@chmod +x "$@"
	@printf 'Installed synopsis at %s\n' "$@"

$(RUNTIME_DIR): FORCE $(DEDUP_BINARY) $(RUNTIME_SCRIPTS)
	@mkdir -p "$@"
	@cp $(RUNTIME_SCRIPTS) "$@/"
	@cp "$(DEDUP_BINARY)" "$@/dedup6"
	@chmod +x $(addprefix $(RUNTIME_DIR)/,$(notdir $(RUNTIME_SCRIPTS))) "$@/dedup6"

install: all $(RUNTIME_DIR)

path:
	@mkdir -p "$(dir $(SHELL_PROFILE))"
	@if ! grep -Fq '# Added by synopsis Makefile' "$(SHELL_PROFILE)" 2>/dev/null; then \
		printf '\n%s\n%s\n' \
			'# Added by synopsis Makefile' \
			'case ":$$PATH:" in *":$(BIN_DIR):"*) ;; *) export PATH="$(BIN_DIR):$$PATH" ;; esac' \
			>> "$(SHELL_PROFILE)"; \
		printf 'Added %s to PATH in %s\n' "$(BIN_DIR)" "$(SHELL_PROFILE)"; \
	fi

FORCE:

clean:
	@rm -f "$(SYNOPSIS_BINARY)" "$(DEDUP_BINARY)"

help:
	@printf '%s\n' \
		'Usage:' \
		'  make                       Build dedup6 and install synopsis' \
		'  make PREFIX=/usr/local     Install to a specific prefix' \
		'  make install PREFIX=/usr/local' \
		'  make path                  Add the install bin directory to your shell PATH' \
		'  make clean                 Remove the installed executable'
